import crypto from 'crypto';
import { Request, Response, NextFunction } from 'express';
import jwt from 'jsonwebtoken';
import { prisma, requestContext } from '@workspace/db';

export interface AuthenticatedUser {
    id: string;
    companyId?: string;
    email?: string;
    role?: string;
    name?: string;
}

export interface AuthenticatedRequest extends Request {
    user?: AuthenticatedUser;
    companyId?: string;
    file?: any;
    files?: any;
}

const verifiedSsoCache = new Map<string, { payload: any; expiresAtMs: number }>();

export function clearAuthTokenCache(): void {
    verifiedSsoCache.clear();
}

function getJwtSecret(): string {
    const secret = process.env.JWT_SECRET || process.env.JWT_ACCESS_SECRET;
    if (secret && secret.trim().length > 0) return secret;
    if (process.env.NODE_ENV === 'production') {
        throw new Error('JWT_SECRET must be configured in production.');
    }
    return '180_social_studio_jwt_secret_dev';
}

async function verify180CoreSsoToken(token: string): Promise<any | null> {
    const unverified = jwt.decode(token) as any;
    if (unverified?.exp && typeof unverified.exp === 'number' && unverified.exp * 1000 <= Date.now()) {
        const expiredErr: any = new Error('Token expired');
        expiredErr.name = 'TokenExpiredError';
        throw expiredErr;
    }

    const identitySecret = process.env.IDENTITY_JWT_SECRET || process.env.IDENTITY_JWT_PUBLIC_KEY;
    if (identitySecret && identitySecret.trim().length > 0) {
        try {
            return jwt.verify(token, identitySecret) as any;
        } catch (err: any) {
            if (err?.name === 'TokenExpiredError') throw err;
        }
    }

    const tokenHash = crypto.createHash('sha256').update(token).digest('hex');
    const cached = verifiedSsoCache.get(tokenHash);
    if (cached && cached.expiresAtMs > Date.now()) {
        return cached.payload;
    }
    verifiedSsoCache.delete(tokenHash);

    const identityServer = (process.env.IDENTITY_SERVER_URL || 'https://api.180core.cloud').replace(/\/+$/, '');
    const endpoints = [
        `${identityServer}/api/oauth/userinfo`,
        `${identityServer}/api/v1/auth/userinfo`,
    ];

    for (const url of endpoints) {
        try {
            const controller = new AbortController();
            const timer = setTimeout(() => controller.abort(), 4000);
            const res = await fetch(url, {
                headers: { Authorization: `Bearer ${token}` },
                signal: controller.signal,
            }).finally(() => clearTimeout(timer));

            if (res.ok) {
                const body: any = await res.json();
                const profile = body?.user || body;
                const uid = profile?.id || profile?.userId || profile?.sub;
                const uemail = profile?.email;
                if (uid || uemail) {
                    const normalized = {
                        ...profile,
                        id: uid || uemail,
                        email: uemail,
                        companyId: profile.companyId || profile.tenantId || profile.cid || unverified?.companyId,
                        role: profile.role || unverified?.role || 'creator',
                        name: profile.name || profile.displayName || unverified?.name,
                    };
                    const jwtExpMs = unverified?.exp ? Number(unverified.exp) * 1000 : Date.now() + 5 * 60 * 1000;
                    const ttlUntil = Math.min(jwtExpMs, Date.now() + 5 * 60 * 1000);
                    if (verifiedSsoCache.size > 5000) verifiedSsoCache.clear();
                    verifiedSsoCache.set(tokenHash, { payload: normalized, expiresAtMs: ttlUntil });
                    return normalized;
                }
            }
        } catch {
            // Try next userinfo endpoint
        }
    }

    return null;
}

/**
 * Verifies the JWT Bearer token and attaches user identity to req.user.
 * Supports locally signed JWTs and authoritatively verified 180 Core SSO tokens.
 */
export async function protect(req: AuthenticatedRequest, res: Response, next: NextFunction) {
    try {
        let token: string | undefined;
        const authHeader = req.headers.authorization;
        if (authHeader && authHeader.startsWith('Bearer ')) {
            token = authHeader.substring(7);
        } else if (req.query.token) {
            token = req.query.token as string;
        }

        if (!token) {
            return res.status(401).json({ success: false, error: 'Authentication required. Please log in.' });
        }

        const secret = getJwtSecret();
        let decoded: any;
        try {
            decoded = jwt.verify(token, secret) as any;
        } catch (verifyErr: any) {
            if (verifyErr.name === 'TokenExpiredError') {
                return res.status(401).json({ success: false, error: 'Session expired. Please refresh your token.', code: 'TOKEN_EXPIRED' });
            }
            const verifiedSso = await verify180CoreSsoToken(token);
            if (!verifiedSso) {
                return res.status(401).json({ success: false, error: 'Invalid or expired token.' });
            }
            decoded = verifiedSso;
        }

        const userId = decoded.id || decoded.userId || decoded.sub || 'creator_user';
        const userEmail = decoded.email;

        // Resolve companyId with strict priority:
        // 1. Direct verified claims in token (companyId, tenantId, cid)
        let resolvedCompanyId: string | undefined = decoded.companyId || decoded.tenantId || decoded.cid;

        // 2. Database lookup for user's assigned company BEFORE trusting any client header
        if (!resolvedCompanyId) {
            try {
                const db = prisma as any;
                let dbUser: any = null;
                if (userId || userEmail) {
                    dbUser = await db.user.findFirst({
                        where: {
                            OR: [
                                ...(userId ? [{ id: userId }] : []),
                                ...(userEmail ? [{ email: String(userEmail).toLowerCase() }] : []),
                            ],
                        },
                        select: { id: true, companyId: true },
                    });
                }

                if (dbUser?.companyId) {
                    resolvedCompanyId = dbUser.companyId;
                } else {
                    const headerCid = (req.headers['x-company-id'] || req.headers['x-workspace-id']) as string | undefined;
                    if (headerCid && typeof headerCid === 'string' && headerCid.trim().length > 0 && !dbUser) {
                        const hdrCo = await db.company.findUnique({ where: { id: headerCid.trim() }, select: { id: true } }).catch(() => null);
                        if (hdrCo?.id) {
                            resolvedCompanyId = hdrCo.id;
                        }
                    }

                    if (!resolvedCompanyId) {
                        const existingCompany = await db.company.findFirst({ select: { id: true } });
                        if (existingCompany?.id) {
                            resolvedCompanyId = existingCompany.id;
                        } else {
                            const defaultCo = await db.company.upsert({
                                where: { id: 'default_creator_company' },
                                update: {},
                                create: {
                                    id: 'default_creator_company',
                                    name: userEmail ? `${userEmail.split('@')[0]}'s Studio` : 'My Studio',
                                    slug: 'studio',
                                },
                            });
                            resolvedCompanyId = defaultCo.id;
                        }
                    }

                    if (dbUser && !dbUser.companyId && resolvedCompanyId) {
                        try {
                            await db.user.update({
                                where: { id: dbUser.id },
                                data: { companyId: resolvedCompanyId },
                            });
                        } catch (_) {}
                    }
                }
            } catch (dbErr) {
                console.warn('[auth.protect] Company resolution DB fallback warning:', dbErr);
                resolvedCompanyId = 'default_creator_company';
            }
        }

        if (!resolvedCompanyId) {
            resolvedCompanyId = 'default_creator_company';
        }

        const resolvedName = decoded.name || decoded.displayName || (userEmail ? userEmail.split('@')[0] : 'User');

        req.user = {
            id: userId,
            companyId: resolvedCompanyId,
            email: userEmail,
            role: decoded.role || 'creator',
            name: resolvedName,
        };

        (req as any).companyId = resolvedCompanyId;

        if (requestContext && typeof requestContext.run === 'function') {
            return requestContext.run({ companyId: resolvedCompanyId, userId }, () => next());
        }

        next();
    } catch (err: any) {
        if (err.name === 'TokenExpiredError') {
            return res.status(401).json({ success: false, error: 'Session expired. Please refresh your token.', code: 'TOKEN_EXPIRED' });
        }
        return res.status(401).json({ success: false, error: 'Invalid or expired token.' });
    }
}

export function requireRole(...roles: string[]) {
    return (req: any, res: Response, next: NextFunction) => {
        if (!req.user) {
            return res.status(401).json({ error: 'Authentication required' });
        }
        const userRoles = req.user.roles || [req.user.role || 'creator'];
        const hasPermission = userRoles.includes('admin') || userRoles.includes('ceo') || roles.some((role: string) => userRoles.includes(role));

        if (!hasPermission) {
            return res.status(403).json({
                error: `Access denied. Required role(s): ${roles.join(', ')}. Your roles: ${userRoles.join(', ')}`,
            });
        }
        next();
    };
}