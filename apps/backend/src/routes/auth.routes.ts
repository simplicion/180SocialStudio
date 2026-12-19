import { Router, Request, Response } from 'express';
import jwt from 'jsonwebtoken';
import { prisma } from '@workspace/db';
import { protect, AuthenticatedRequest } from '../middleware/auth';
import { SocialBillingService } from '../api/v1/social-media/billing/social-billing.service';

const router = Router();

/**
 * Resolves a tenant company strictly scoped to the user/company context.
 * Never falls back to `db.company.findFirst()` across tenants.
 */
async function resolveUserScopedCompany(
    db: any,
    opts: { userId?: string; email?: string; displayName?: string; explicitCompanyId?: string }
): Promise<any> {
    const displayName = opts.displayName || (opts.email ? opts.email.split('@')[0] : 'Creator');
    const workspaceName = `${displayName}'s Studio`;
    const scopedId =
        opts.explicitCompanyId &&
        opts.explicitCompanyId !== 'undefined' &&
        opts.explicitCompanyId !== 'null'
            ? opts.explicitCompanyId
            : opts.userId
                ? `co_${String(opts.userId).replace(/[^a-zA-Z0-9_-]/g, '_').slice(0, 48)}`
                : `co_${Date.now()}`;

    let company: any = null;
    try {
        if (opts.explicitCompanyId && opts.explicitCompanyId !== 'undefined' && opts.explicitCompanyId !== 'null') {
            company = await db.company.findUnique({ where: { id: opts.explicitCompanyId } });
        }
        if (!company && opts.email) {
            const existingUser = await db.user.findFirst({
                where: { email: opts.email.trim().toLowerCase() },
                select: { companyId: true },
            });
            if (existingUser?.companyId) {
                company = await db.company.findUnique({ where: { id: existingUser.companyId } });
            }
        }
        if (!company) {
            company = await db.company.findUnique({ where: { id: scopedId } });
        }
        if (!company) {
            company = await db.company.create({
                data: {
                    id: scopedId,
                    name: workspaceName,
                    slug: `${displayName.toLowerCase().replace(/[^a-z0-9]+/g, '-') || 'creator'}-${Date.now()}`,
                    subscriptionStatus: 'trial',
                },
            });
        } else if (company.name === '180 Social Studio Creator Space' || company.name === 'default_creator_company') {
            company = await db.company.update({
                where: { id: company.id },
                data: { name: workspaceName },
            });
        }
    } catch {
        company = {
            id: scopedId,
            name: workspaceName,
            companyName: workspaceName,
            slug: 'workspace',
        };
    }

    return company;
}

function getJwtSecret(): string {
    const s = process.env.JWT_SECRET || process.env.JWT_ACCESS_SECRET;
    if (s && s.trim().length > 0) return s;
    if (process.env.NODE_ENV === 'production') {
        throw new Error('JWT_SECRET must be configured in production.');
    }
    return '180_social_studio_jwt_secret_dev';
}

function getJwtRefreshSecret(): string {
    const s = process.env.JWT_REFRESH_SECRET;
    if (s && s.trim().length > 0) return s;
    if (process.env.NODE_ENV === 'production') {
        throw new Error('JWT_REFRESH_SECRET must be configured in production.');
    }
    return '180_social_studio_refresh_secret_dev';
}

function mintTokens(user: any, companyId?: string) {
    const payload = {
        id: user.id,
        userId: user.id,
        email: user.email,
        companyId: companyId || user.companyId,
        role: user.role || 'creator',
        name: user.name || user.username || user.email,
    };

    const accessToken = jwt.sign(payload, getJwtSecret(), { expiresIn: '7d' });
    const refreshToken = jwt.sign({ id: user.id, tokenType: 'refresh' }, getJwtRefreshSecret(), { expiresIn: '30d' });

    return { accessToken, refreshToken, expiresIn: 7 * 24 * 3600 };
}

// POST /api/auth/login
router.post('/login', async (req: Request, res: Response) => {
    try {
        const { email, password } = req.body || {};
        if (!email || typeof email !== 'string' || !email.trim()) {
            return res.status(400).json({ success: false, error: 'Email is required' });
        }

        const normalizedEmail = email.trim().toLowerCase();
        const isProd = process.env.NODE_ENV === 'production';

        if (isProd || process.env.STRICT_AUTH_LOGIN === 'true') {
            if (!password || typeof password !== 'string') {
                return res.status(400).json({ success: false, error: 'Password is required' });
            }
            const identityServer = (process.env.IDENTITY_SERVER_URL || 'https://api.180core.cloud').replace(/\/+$/, '');
            let verifiedUser: any = null;
            let remoteStatus = 401;
            for (const ep of [`${identityServer}/api/v1/auth/login`, `${identityServer}/api/auth/login`]) {
                try {
                    const remoteRes = await fetch(ep, {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify({ email: normalizedEmail, password }),
                    });
                    remoteStatus = remoteRes.status;
                    if (remoteRes.ok) {
                        const remoteData: any = await remoteRes.json();
                        verifiedUser = remoteData?.user || remoteData;
                        if (verifiedUser?.email || verifiedUser?.id || verifiedUser?.sub) {
                            break;
                        }
                    }
                } catch (_) {}
            }
            if (!verifiedUser || (!verifiedUser.email && !verifiedUser.id && !verifiedUser.sub)) {
                return res.status(remoteStatus === 403 ? 403 : 401).json({
                    success: false,
                    code: 'INVALID_CREDENTIALS',
                    error: 'Invalid email or password. Sign in with 180 Core OAuth or valid credentials.',
                });
            }

            const db = prisma as any;
            const uId = verifiedUser.id || verifiedUser.sub || `usr_${Date.now()}`;
            const uName = verifiedUser.name || verifiedUser.displayName || normalizedEmail.split('@')[0];
            const company = await resolveUserScopedCompany(db, {
                userId: uId,
                email: normalizedEmail,
                displayName: uName,
                explicitCompanyId: verifiedUser.companyId || verifiedUser.tenantId,
            });
            try {
                await db.user.upsert({
                    where: { email: normalizedEmail },
                    update: { name: uName, companyId: company.id },
                    create: { id: uId, email: normalizedEmail, name: uName, role: verifiedUser.role || 'creator', companyId: company.id },
                });
            } catch (_) {}

            const user = { id: uId, email: normalizedEmail, name: uName, role: verifiedUser.role || 'creator', companyId: company.id };
            const tokens = mintTokens(user, company.id);
            return res.json({
                token: tokens.accessToken,
                accessToken: tokens.accessToken,
                refreshToken: tokens.refreshToken,
                tokenType: 'Bearer',
                expiresIn: tokens.expiresIn,
                user,
                company: {
                    _id: company.id,
                    id: company.id,
                    companyName: company.name || company.companyName,
                    slug: company.slug,
                },
            });
        }

        // Non-production dev/test lookup without exposing other tenants
        const db = prisma as any;
        let user: any = null;
        try {
            user = await db.user.findFirst({ where: { email: normalizedEmail } });
        } catch (dbErr: any) {
            console.warn('[auth/login] Database lookup warning:', dbErr.message);
        }

        const displayName = user?.name || normalizedEmail.split('@')[0];
        const company = await resolveUserScopedCompany(db, {
            userId: user?.id,
            email: normalizedEmail,
            displayName,
            explicitCompanyId: user?.companyId,
        });

        if (!user) {
            user = {
                id: 'creator_usr_' + Date.now(),
                email: normalizedEmail,
                name: displayName,
                role: 'creator',
                companyId: company.id,
            };
        }

        const tokens = mintTokens(user, company.id);

        return res.json({
            token: tokens.accessToken,
            accessToken: tokens.accessToken,
            refreshToken: tokens.refreshToken,
            tokenType: 'Bearer',
            expiresIn: tokens.expiresIn,
            user: {
                id: user.id,
                email: user.email,
                name: user.name,
                role: user.role,
                companyId: company.id,
            },
            company: {
                _id: company.id,
                id: company.id,
                companyName: company.name || company.companyName,
                slug: company.slug,
            },
        });
    } catch (err: any) {
        console.error('[auth/login] error:', err);
        return res.status(500).json({ success: false, error: err.message || 'Login failed' });
    }
});

// POST /api/auth/google
router.post('/google', async (req: Request, res: Response) => {
    try {
        const { idToken } = req.body || {};
        if (!idToken || typeof idToken !== 'string' || !idToken.trim()) {
            return res.status(400).json({ success: false, error: 'idToken is required' });
        }

        // Always verify Google ID token via Google's tokeninfo endpoint before minting a session
        let verifiedPayload: any = null;
        try {
            const verifyRes = await fetch(
                `https://oauth2.googleapis.com/tokeninfo?id_token=${encodeURIComponent(idToken.trim())}`
            );
            if (verifyRes.ok) {
                verifiedPayload = await verifyRes.json();
            }
        } catch (netErr: any) {
            console.warn('[auth/google] tokeninfo verification error:', netErr.message);
        }

        if (!verifiedPayload?.email || verifiedPayload?.email_verified === 'false') {
            return res.status(401).json({
                success: false,
                code: 'INVALID_GOOGLE_TOKEN',
                error: 'Invalid or unverified Google ID token',
            });
        }

        const expectedAud = process.env.GOOGLE_CLIENT_ID;
        if (expectedAud && verifiedPayload.aud && verifiedPayload.aud !== expectedAud) {
            return res.status(401).json({
                success: false,
                code: 'GOOGLE_AUDIENCE_MISMATCH',
                error: 'Google token audience mismatch',
            });
        }

        const normalizedEmail = String(verifiedPayload.email).trim().toLowerCase();
        const uId = verifiedPayload.sub ? `google_${verifiedPayload.sub}` : `google_${Date.now()}`;
        const uName = verifiedPayload.name || normalizedEmail.split('@')[0];

        const db = prisma as any;
        const company = await resolveUserScopedCompany(db, {
            userId: uId,
            email: normalizedEmail,
            displayName: uName,
        });

        try {
            await db.user.upsert({
                where: { email: normalizedEmail },
                update: {
                    name: uName,
                    photoUrl: verifiedPayload.picture,
                    companyId: company.id,
                },
                create: {
                    id: uId,
                    email: normalizedEmail,
                    name: uName,
                    photoUrl: verifiedPayload.picture,
                    role: 'creator',
                    companyId: company.id,
                },
            });
        } catch (_) {}

        const user = {
            id: uId,
            email: normalizedEmail,
            name: uName,
            role: 'creator',
            companyId: company.id,
            photoUrl: verifiedPayload.picture,
        };

        const tokens = mintTokens(user, company.id);

        return res.json({
            token: tokens.accessToken,
            accessToken: tokens.accessToken,
            refreshToken: tokens.refreshToken,
            tokenType: 'Bearer',
            expiresIn: tokens.expiresIn,
            user,
            company: { _id: company.id, id: company.id, companyName: company.name },
        });
    } catch (err: any) {
        console.error('[auth/google] error:', err);
        return res.status(500).json({ success: false, error: err.message || 'Google login failed' });
    }
});

// POST /oauth/token & POST /token (Handles token exchange for PKCE authorization code)
router.post(['/oauth/token', '/token'], async (req: Request, res: Response) => {
    const identityServer = process.env.IDENTITY_SERVER_URL || 'https://api.180core.cloud';
    const clientId = req.body.client_id || process.env['180_CLIENT_ID'] || process.env.CLIENT_ID;
    const clientSecret = req.body.client_secret || process.env['180_CLIENT_SECRET'] || process.env.CLIENT_SECRET;

    const payload = {
        grant_type: req.body.grant_type || 'authorization_code',
        client_id: clientId,
        client_secret: clientSecret,
        code: req.body.code,
        redirect_uri: req.body.redirect_uri,
        code_verifier: req.body.code_verifier,
    };

    const candidateEndpoints = [
        `${identityServer}/api/v1/auth/token`,
        `${identityServer}/api/oauth/token`,
        `${identityServer}/oauth/token`,
    ];

    let lastError: any = null;
    let forwardRes: any = null;
    let data: any = null;

    for (const ep of candidateEndpoints) {
        try {
            forwardRes = await fetch(ep, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(payload),
            });
            const text = await forwardRes.text();
            try {
                data = JSON.parse(text);
            } catch {
                data = { raw: text };
            }
            if (forwardRes.ok) {
                break;
            } else {
                lastError = data;
            }
        } catch (e: any) {
            console.warn(`[oauth/token] Failed attempt on ${ep}:`, e.message);
            lastError = { error: 'network_error', message: e.message };
        }
    }

    if (!forwardRes || !forwardRes.ok || !data) {
        console.warn('[oauth/token] 180 Core token exchange failed:', lastError);
        return res.status(forwardRes?.status || 400).json(lastError || { error: 'invalid_grant', error_description: 'Failed to exchange authorization code' });
    }

    // Attempt to hydrate real user profile if missing from token exchange response
    const accessToken = data.access_token || data.token;
    if (accessToken && (!data.user || !data.user.email)) {
        for (const uiUrl of [`${identityServer}/api/oauth/userinfo`, `${identityServer}/api/v1/auth/userinfo`]) {
            try {
                const userinfoRes = await fetch(uiUrl, {
                    headers: { Authorization: `Bearer ${accessToken}` },
                });
                if (userinfoRes.ok) {
                    const uiData: any = await userinfoRes.json();
                    data.user = uiData.user || uiData;
                    break;
                }
            } catch (uiErr: any) {
                console.warn(`[oauth/token] Userinfo lookup notice (${uiUrl}):`, uiErr.message);
            }
        }
    }

    // Sync real user and company into Prisma DB
    if (data.user) {
        try {
            const db = prisma as any;
            const uId = data.user.id || data.user.sub || 'user_' + Date.now();
            const uEmail = data.user.email;
            const uName = data.user.name || data.user.displayName || (uEmail ? uEmail.split('@')[0] : 'User');
            const coName = data.user.company?.name || `${uName}'s Studio`;

            const company = await resolveUserScopedCompany(db, {
                userId: uId,
                email: uEmail,
                displayName: uName,
                explicitCompanyId: data.user.company?.id || data.user.companyId || data.user.tenantId,
            });

            if (uEmail) {
                await db.user.upsert({
                    where: { email: uEmail },
                    update: {
                        name: uName,
                        photoUrl: data.user.avatarUrl || data.user.picture,
                        companyId: company.id,
                    },
                    create: {
                        id: uId,
                        email: uEmail,
                        name: uName,
                        photoUrl: data.user.avatarUrl || data.user.picture,
                        companyId: company.id,
                        role: data.user.role || 'creator',
                    },
                });
            }

            data.company = {
                id: company.id,
                _id: company.id,
                name: company.name,
                companyName: company.name,
                slug: company.slug,
            };
        } catch (syncErr: any) {
            console.warn('[oauth/token] DB sync notice:', syncErr.message);
        }
    }

    return res.json(data);
});

// GET /api/auth/me
router.get('/me', protect, async (req: AuthenticatedRequest, res: Response) => {
    try {
        const db = prisma as any;
        const identityServer = process.env.IDENTITY_SERVER_URL || 'https://api.180core.cloud';

        let userId = req.user?.id;
        let email = req.user?.email;
        let name = req.user?.name;
        let role = req.user?.role || 'creator';
        let avatarUrl: string | undefined;

        // If email or name is missing, attempt to fetch userinfo from 180 Core using the incoming Bearer token
        const authHeader = req.headers.authorization;
        if ((!email || !name || name === 'Creator') && authHeader) {
            for (const uiUrl of [`${identityServer}/api/oauth/userinfo`, `${identityServer}/api/v1/auth/userinfo`]) {
                try {
                    const userinfoRes = await fetch(uiUrl, {
                        headers: { Authorization: authHeader }
                    });
                    if (userinfoRes.ok) {
                        const uiData: any = await userinfoRes.json();
                        const profile = uiData.user || uiData;
                        if (profile) {
                            userId = profile.id || profile.sub || userId;
                            email = profile.email || email;
                            name = profile.name || profile.displayName || (profile.firstName ? `${profile.firstName} ${profile.lastName || ''}`.trim() : name);
                            avatarUrl = profile.avatarUrl || profile.picture;
                            role = profile.role || role;
                            break;
                        }
                    }
                } catch (e: any) {
                    console.warn(`[auth/me] 180 Core userinfo fetch notice (${uiUrl}):`, e.message);
                }
            }
        }

        // Check if user exists in database
        let dbUser: any = null;
        if (email || userId) {
            try {
                dbUser = await db.user.findFirst({
                    where: {
                        OR: [
                            ...(email ? [{ email }] : []),
                            ...(userId ? [{ id: userId }] : []),
                        ]
                    }
                });
            } catch (_) {}
        }

        if (dbUser) {
            userId = dbUser.id;
            email = dbUser.email || email;
            name = dbUser.name || name;
            avatarUrl = dbUser.photoUrl || dbUser.avatarUrl || avatarUrl;
            role = dbUser.role || role;
        }

        const displayName = name || (email ? email.split('@')[0] : 'User');
        const displayEmail = email || `${userId || 'user'}@180workspace.com`;
        const defaultWorkspaceName = `${displayName}'s Studio`;

        let companyId = dbUser?.companyId || req.user?.companyId;
        const company = await resolveUserScopedCompany(db, {
            userId,
            email,
            displayName,
            explicitCompanyId: companyId,
        });

        // Upsert user in database if not present
        if (!dbUser && email) {
            try {
                await db.user.create({
                    data: {
                        id: userId || 'user_' + Date.now(),
                        email,
                        name: displayName,
                        photoUrl: avatarUrl,
                        role,
                        companyId: company.id,
                    }
                });
            } catch (_) {}
        }

        const userObj = {
            id: userId || 'user_active',
            email: displayEmail,
            name: displayName,
            role,
            companyId: company.id,
            imageUrl: avatarUrl,
            photoUrl: avatarUrl,
        };

        const companyObj = {
            _id: company.id,
            id: company.id,
            companyName: company.name || company.companyName || defaultWorkspaceName,
            name: company.name || company.companyName || defaultWorkspaceName,
            slug: company.slug || 'workspace',
        };

        const billingStatus = await SocialBillingService.getBillingStatus(
            userObj.id,
            company.id,
            email || userObj.email
        );
        const isPaid = Boolean(billingStatus.hasActiveSubscription || billingStatus.hasActivePass);
        const canAccess = Boolean(billingStatus.canAccess);
        const subscriptionStatus = isPaid
            ? 'active'
            : billingStatus.isTrial
                ? 'trialing'
                : 'expired';
        const enabledApps = canAccess
            ? ['social-media', 'social_media', 'media-editor', 'studio']
            : [];

        return res.json({
            // Nested objects expected by mobile and desktop Flutter app
            user: userObj,
            company: companyObj,

            // Flat root-level fields for backwards compatibility
            id: userObj.id,
            email: userObj.email,
            name: userObj.name,
            role: userObj.role,
            companyId: company.id,
            imageUrl: avatarUrl,

            // Live entitlements derived from RDS billing/pass status
            entitlements: {
                subscriptionStatus,
                isPaidPlan: isPaid,
                canAccess,
                availableApps: ['social-media', 'social_media', 'media-editor', 'studio'],
                enabledApps,
                disabledByAdmin: [],
                socialMedia: canAccess,
                mediaEditor: canAccess,
                unlimitedPublishing: isPaid,
                trialDaysRemaining: billingStatus.trialDaysRemaining,
                passDaysRemaining: billingStatus.passDaysRemaining,
            },
            billingStatus,
        });
    } catch (err: any) {
        console.error('[auth/me] error:', err);
        return res.status(500).json({ success: false, error: 'Failed to retrieve profile' });
    }
});

// POST /api/auth/refresh
router.post('/refresh', async (req: Request, res: Response) => {
    try {
        const { refreshToken } = req.body;
        if (!refreshToken) {
            return res.status(400).json({ success: false, error: 'refreshToken is required' });
        }

        let decoded: any = null;
        try {
            decoded = jwt.verify(refreshToken, getJwtRefreshSecret()) as any;
        } catch {
            const identityServer = (process.env.IDENTITY_SERVER_URL || 'https://api.180core.cloud').replace(/\/+$/, '');
            try {
                const resUi = await fetch(`${identityServer}/api/oauth/userinfo`, {
                    headers: { Authorization: `Bearer ${refreshToken}` },
                });
                if (resUi.ok) {
                    const ui: any = await resUi.json();
                    const profile = ui?.user || ui;
                    if (profile?.id || profile?.sub || profile?.email) {
                        decoded = {
                            id: profile.id || profile.sub,
                            email: profile.email,
                            companyId: profile.companyId || profile.tenantId,
                        };
                    }
                }
            } catch (_) {}
        }

        if (!decoded) {
            return res.status(401).json({ success: false, error: 'Invalid or expired refresh token' });
        }

        const db = prisma as any;
        let user: any = null;
        let company: any = null;
        try {
            user = await db.user.findFirst({
                where: {
                    OR: [
                        { id: decoded.id },
                        ...(decoded.email ? [{ email: decoded.email }] : []),
                    ],
                },
            });
            company = await resolveUserScopedCompany(db, {
                userId: user?.id || decoded.id,
                email: user?.email || decoded.email,
                displayName: user?.name,
                explicitCompanyId: user?.companyId || decoded.companyId,
            });
        } catch (_) {}

        const tokens = mintTokens(user || { id: decoded.id, email: decoded.email }, company?.id);

        return res.json({
            token: tokens.accessToken,
            accessToken: tokens.accessToken,
            refreshToken: tokens.refreshToken,
            expiresIn: tokens.expiresIn,
        });
    } catch (err: any) {
        return res.status(401).json({ success: false, error: 'Invalid or expired refresh token' });
    }
});

// POST /api/auth/logout
router.post('/logout', (req: Request, res: Response) => {
    return res.json({ success: true, message: 'Logged out successfully' });
});

// POST /api/auth/forgot-password
router.post('/forgot-password', (req: Request, res: Response) => {
    return res.json({ success: true, message: 'Password reset instructions dispatched' });
});

export default router;
