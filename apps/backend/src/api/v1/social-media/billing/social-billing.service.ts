import crypto from 'crypto';
import { prisma } from '@workspace/db';

export interface SocialBillingStatus {
    canAccess: boolean;
    isTrial: boolean;
    trialDaysRemaining: number;
    trialEndDate: string | null;
    hasActiveSubscription: boolean;
    hasActivePass: boolean;
    passDaysRemaining: number;
    hoursRemaining: number;
    subscriptionEndDate: string | null;
    planName: string | null;
    dailyRate: number;
    monthlyRate: number;
    lockReason?: string;
    message?: string;
    passDetails?: {
        type: 'monthly' | 'recharge';
        days: number;
        startsAt: string;
        expiresAt: string;
        hoursRemaining: number;
    } | null;
}

export class SocialBillingService {
    /**
     * Resolves the company entity associated with a given companyId, userId, or email.
     */
    private static async resolveCompany(companyId?: string, userId?: string, userEmail?: string): Promise<any> {
        const db = prisma as any;
        let company: any = null;

        if (companyId && companyId !== 'undefined' && companyId !== 'null') {
            try {
                company = await db.company.findUnique({ where: { id: companyId } });
            } catch (_) {}
        }

        if (!company && (userId || userEmail)) {
            try {
                const orClauses = [
                    ...(userId ? [{ id: userId }] : []),
                    ...(userEmail ? [{ email: userEmail.toLowerCase() }] : []),
                    ...(userId && userId.includes('@') ? [{ email: userId.toLowerCase() }] : []),
                ];
                const user = orClauses.length
                    ? await db.user.findFirst({ where: { OR: orClauses }, select: { id: true, companyId: true } })
                    : null;
                if (user?.companyId) {
                    company = await db.company.findUnique({ where: { id: user.companyId } });
                }
            } catch (_) {}
        }

        // Never fall back to db.company.findFirst() across tenants when identity is supplied
        if (!company && !companyId && !userId && !userEmail) {
            try {
                company = await db.company.findFirst();
            } catch (_) {}
        }

        if (!company) {
            try {
                const scopedId =
                    companyId && companyId !== 'undefined' && companyId !== 'null'
                        ? companyId
                        : userId
                            ? `co_${String(userId).replace(/[^a-zA-Z0-9_-]/g, '_').slice(0, 48)}`
                            : 'default_creator_company';
                company = await db.company.create({
                    data: {
                        id: scopedId,
                        name: userEmail ? `${userEmail.split('@')[0]}'s Studio` : 'My Workspace',
                        slug: `studio-${Date.now()}`,
                        subscriptionStatus: 'trial',
                    },
                });
            } catch (_) {
                const fallbackId =
                    companyId && companyId !== 'undefined' && companyId !== 'null'
                        ? companyId
                        : userId
                            ? `co_${String(userId).replace(/[^a-zA-Z0-9_-]/g, '_').slice(0, 48)}`
                            : 'default_creator_company';
                company = { id: fallbackId, name: 'My Workspace', metadata: {} };
            }
        }

        return company;
    }

    private static isRemoteSessionPaid(data: any): boolean {
        if (!data || typeof data !== 'object') return false;
        if (data.isPaid === true) return true;
        const state = String(data.status || data.paymentStatus || '').toLowerCase();
        return ['paid', 'completed', 'succeeded', 'active', 'captured'].includes(state);
    }

    /**
     * Checks creator access in real-time.
     * Enforces strict subscription or 24-hour daily pass expiration:
     * Only users with an active monthly subscription or active daily pass can access.
     */
    static async checkAccess(userId: string, companyId?: string, userEmail?: string): Promise<SocialBillingStatus> {
        return this.getBillingStatus(userId, companyId, userEmail);
    }

    /**
     * Retrieves current creator entitlement status with millisecond-exact 24-hour calculation.
     * Automatically reconciles recent unactivated 180 Pay sessions from 180 Core so users who
     * finished payment unlock immediately upon opening or refreshing the app.
     */
    static async getBillingStatus(userId: string, companyId?: string, userEmail?: string): Promise<SocialBillingStatus> {
        let company = await this.resolveCompany(companyId, userId, userEmail);
        let metadata = (typeof company?.metadata === 'object' && company?.metadata) ? company.metadata : {};
        let pass = metadata.creatorPass;
        const now = Date.now();

        // Auto-reconcile up to 3 recent unactivated checkout sessions if no active pass is recorded yet
        const hasActiveStoredPass = Boolean(pass?.expiresAt && new Date(pass.expiresAt).getTime() > now);
        const pendingSessions: Array<any> = Array.isArray(metadata.pendingCheckoutSessions)
            ? metadata.pendingCheckoutSessions
            : [];
        if (!hasActiveStoredPass && pendingSessions.length > 0) {
            const cutoff = now - 24 * 60 * 60 * 1000;
            const recentPending = pendingSessions
                .filter((s) => s?.sessionId && (!s.createdAt || new Date(s.createdAt).getTime() > cutoff))
                .slice(-3)
                .reverse();
            for (const pending of recentPending) {
                try {
                    const verified = await this.verifyCheckoutSession(
                        pending.sessionId,
                        pending.userId || userId,
                        company?.id || companyId,
                        userEmail
                    );
                    if (verified.settled) {
                        company = await this.resolveCompany(company?.id || companyId, userId, userEmail);
                        metadata = (typeof company?.metadata === 'object' && company?.metadata) ? company.metadata : {};
                        pass = metadata.creatorPass;
                        break;
                    }
                } catch (_) {}
            }
        }

        // Check if there is an active creator pass / monthly subscription
        if (pass && pass.expiresAt) {
            const expiresAtMs = new Date(pass.expiresAt).getTime();

            if (expiresAtMs > now) {
                // PASS IS CURRENTLY ACTIVE!
                const msRemaining = expiresAtMs - now;
                // Exact calculation: 24 hours per day (86,400,000 ms)
                const hoursRemaining = Math.max(0, Math.floor(msRemaining / (1000 * 60 * 60)));
                const passDaysRemaining = Math.max(1, Math.ceil(msRemaining / (1000 * 60 * 60 * 24)));
                const isMonthly = pass.type === 'monthly';

                return {
                    canAccess: true,
                    isTrial: false,
                    trialDaysRemaining: 0,
                    trialEndDate: null,
                    hasActiveSubscription: isMonthly,
                    hasActivePass: !isMonthly,
                    passDaysRemaining: passDaysRemaining,
                    hoursRemaining: hoursRemaining,
                    subscriptionEndDate: new Date(expiresAtMs).toISOString(),
                    planName: isMonthly ? 'Monthly Creator Subscription ($20/mo)' : `Recharge Pass (${passDaysRemaining}d remaining)`,
                    dailyRate: 0.71,
                    monthlyRate: 20.0,
                    message: `Active ${isMonthly ? 'monthly subscription' : 'pass'}: ${hoursRemaining} hours remaining.`,
                    passDetails: {
                        type: pass.type,
                        days: pass.days || passDaysRemaining,
                        startsAt: pass.startsAt || new Date().toISOString(),
                        expiresAt: new Date(expiresAtMs).toISOString(),
                        hoursRemaining: hoursRemaining,
                    },
                };
            }
        }

        // Pass has expired or never existed -> Access LOCKED
        const expiredDateStr = pass?.expiresAt ? new Date(pass.expiresAt).toISOString() : null;
        return {
            canAccess: false,
            isTrial: false,
            trialDaysRemaining: 0,
            trialEndDate: null,
            hasActiveSubscription: false,
            hasActivePass: false,
            passDaysRemaining: 0,
            hoursRemaining: 0,
            subscriptionEndDate: expiredDateStr,
            planName: null,
            dailyRate: 0.71,
            monthlyRate: 20.0,
            lockReason: 'subscriptionExpired',
            message: 'Your creator pass or subscription has ended. Slide to recharge or subscribe to unlock access.',
            passDetails: null,
        };
    }

    /**
     * Activates or extends a creator pass with exact 24-hour daily calculation.
     * Stacks onto existing time if already active so the creator never loses paid hours.
     * When `sessionId` is provided, activation is strictly idempotent per session.
     */
    static async activatePass(
        userId: string,
        companyId: string | undefined,
        options: { type: 'monthly' | 'recharge'; days?: number; amount?: number; sessionId?: string; userEmail?: string }
    ) {
        const db = prisma as any;
        const company = await this.resolveCompany(companyId, userId, options.userEmail);
        const now = Date.now();

        const currentMeta = (typeof company?.metadata === 'object' && company?.metadata) ? company.metadata : {};
        const existingPass = currentMeta.creatorPass;
        const activatedSessionIds: string[] = Array.isArray(existingPass?.activatedSessionIds)
            ? existingPass.activatedSessionIds
            : [];

        if (options.sessionId && activatedSessionIds.includes(options.sessionId)) {
            return existingPass;
        }

        const requestedDays = Math.max(1, options.days || 1);
        const isMonthly = options.type === 'monthly' || requestedDays >= 28;
        const type: 'monthly' | 'recharge' = isMonthly ? 'monthly' : 'recharge';
        const days = isMonthly ? 30 : requestedDays;

        // Exact 24-hour daily calculation:
        // 1 day = 24 * 60 * 60 * 1000 = 86,400,000 ms
        const durationMs = days * 24 * 60 * 60 * 1000;

        let startsAt = new Date(now);
        let expiresAt: Date;

        // If existing pass is still active, seamlessly stack the new hours onto existing expiry
        if (existingPass?.expiresAt && new Date(existingPass.expiresAt).getTime() > now) {
            const existingExpiryMs = new Date(existingPass.expiresAt).getTime();
            expiresAt = new Date(existingExpiryMs + durationMs);
            startsAt = new Date(existingPass.startsAt || now);
        } else {
            expiresAt = new Date(now + durationMs);
        }

        const calculatedAmount = isMonthly
            ? 20.0
            : Math.round(days * (20.0 / 28.0) * 100) / 100.0;

        const nextSessionIds = options.sessionId
            ? [...activatedSessionIds, options.sessionId].slice(-50)
            : activatedSessionIds;

        const newPassData = {
            type,
            days,
            startsAt: startsAt.toISOString(),
            expiresAt: expiresAt.toISOString(),
            amount: options.amount || calculatedAmount,
            currency: 'USD',
            status: 'ACTIVE',
            activatedAt: new Date().toISOString(),
            activatedBy: userId,
            activatedSessionIds: nextSessionIds,
        };

        const remainingPending = Array.isArray(currentMeta.pendingCheckoutSessions)
            ? currentMeta.pendingCheckoutSessions.filter((s: any) => !options.sessionId || s?.sessionId !== options.sessionId)
            : [];

        const updatedMetadata = {
            ...currentMeta,
            creatorPass: newPassData,
            pendingCheckoutSessions: remainingPending,
        };

        try {
            await db.company.update({
                where: { id: company.id },
                data: {
                    metadata: updatedMetadata,
                    subscriptionStatus: 'active',
                },
            });
        } catch (dbErr) {
            console.error('[SocialBillingService] Failed to update company metadata:', dbErr);
        }

        return newPassData;
    }

    /**
     * Creates a 180 Pay checkout session via 180 Core (`POST /api/v1/checkout/sessions`)
     * using configured `180_CLIENT_ID` and `180_CLIENT_SECRET`, with resilient local
     * modal fallback for offline/dev testing. Days >= 28 automatically convert to the $20/mo plan.
     */
    static async createCheckout(
        userId: string,
        companyId: string | undefined,
        userEmail: string | undefined,
        options: { type: 'monthly' | 'recharge'; days?: number; returnUrl?: string }
    ) {
        const db = prisma as any;
        const company = await this.resolveCompany(companyId, userId, userEmail);
        const resolvedCompanyId = company?.id || companyId;

        const rawDays = options.days ? Math.max(1, options.days) : 30;
        const isMonthly = options.type === 'monthly' || rawDays >= 28;
        const type: 'monthly' | 'recharge' = isMonthly ? 'monthly' : 'recharge';
        const days = isMonthly ? 30 : rawDays;
        const amount = isMonthly
            ? 20.0
            : Math.round(days * (20.0 / 28.0) * 100) / 100.0;

        const identityServer = (process.env.IDENTITY_SERVER_URL || 'https://api.180core.cloud').replace(/\/+$/, '');
        const payPortalUrl = (process.env.ONE_EIGHTY_PAY_URL || 'https://pay.vaishora.com').replace(/\/+$/, '');
        const clientId = process.env['180_CLIENT_ID'] || process.env.ONE_EIGHTY_CLIENT_ID;
        const clientSecret = process.env['180_CLIENT_SECRET'] || process.env.ONE_EIGHTY_CLIENT_SECRET;
        const returnUrl = options.returnUrl || '180social://oauth-callback';
        const title = isMonthly ? '180 Social Studio Creator Monthly' : `Creator Custom Pass (${days} Days)`;

        if (clientId && clientSecret) {
            try {
                const remoteRes = await fetch(`${identityServer}/api/v1/checkout/sessions`, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({
                        client_id: clientId,
                        client_secret: clientSecret,
                        mode: isMonthly ? 'subscription' : 'payment',
                        planId: isMonthly ? 'plan_pro_monthly' : 'daily_pass',
                        billingInterval: isMonthly ? 'MONTHLY' : 'ONE_TIME',
                        amount,
                        currency: 'USD',
                        title,
                        customerEmail: userEmail,
                        returnUrl,
                        metadata: { userId, companyId: resolvedCompanyId, userEmail, type, days },
                    }),
                });

                if (remoteRes.ok) {
                    const remoteData: any = await remoteRes.json();
                    const remoteSessionId = remoteData.sessionId || remoteData.id;
                    if (remoteSessionId) {
                        // Persist pending session on the company so opening/refreshing the app auto-reconciles it
                        try {
                            const curMeta = (typeof company?.metadata === 'object' && company?.metadata) ? company.metadata : {};
                            const pending = Array.isArray(curMeta.pendingCheckoutSessions)
                                ? curMeta.pendingCheckoutSessions
                                : [];
                            const nextPending = [
                                ...pending.filter((s: any) => s?.sessionId !== remoteSessionId),
                                {
                                    sessionId: remoteSessionId,
                                    userId,
                                    companyId: resolvedCompanyId,
                                    type,
                                    days,
                                    amount,
                                    createdAt: new Date().toISOString(),
                                },
                            ].slice(-10);
                            if (company?.id) {
                                await db.company.update({
                                    where: { id: company.id },
                                    data: { metadata: { ...curMeta, pendingCheckoutSessions: nextPending } },
                                });
                            }
                        } catch (_) {}

                        const params = new URLSearchParams({
                            amount: String(amount),
                            currency: 'USD',
                            title,
                            client_id: clientId,
                            returnUrl,
                            ux_mode: 'bottom_sheet',
                            app: 'pay',
                        });
                        const checkoutUrl =
                            remoteData.checkoutUrl ||
                            remoteData.url ||
                            `${payPortalUrl}/checkout/${encodeURIComponent(remoteSessionId)}?${params.toString()}`;

                        return {
                            checkoutUrl,
                            sessionId: remoteSessionId,
                            status: remoteData.status || 'pending',
                            provider: '180_pay',
                            amount,
                            currency: 'USD',
                            type,
                            days,
                        };
                    }
                } else {
                    const errBody = await remoteRes.text().catch(() => '');
                    console.warn(`[SocialBillingService] 180 Pay session creation returned ${remoteRes.status}: ${errBody}`);
                }
            } catch (err: any) {
                console.warn('[SocialBillingService] 180 Pay session creation failed:', err.message);
                if (process.env.NODE_ENV === 'production' || process.env.STRICT_BILLING_CHECKOUT === 'true') {
                    throw Object.assign(
                        new Error(`180 Pay checkout is temporarily unavailable: ${err.message || 'upstream error'}`),
                        { statusCode: 502, code: 'CHECKOUT_UNAVAILABLE' }
                    );
                }
            }
        }

        if (process.env.NODE_ENV === 'production' || process.env.STRICT_BILLING_CHECKOUT === 'true') {
            throw Object.assign(
                new Error('180 Pay checkout is not configured or unavailable on the server.'),
                { statusCode: 502, code: 'CHECKOUT_UNAVAILABLE' }
            );
        }

        const sessionId = `sub_${Date.now()}_${Math.random().toString(36).substring(2, 9)}`;

        // Activate pass only in non-production simulated/dev fallback when 180 Pay is unavailable
        const activatedPass = await this.activatePass(userId, resolvedCompanyId, {
            type,
            days,
            amount,
            sessionId,
            userEmail,
        });

        const baseUrl = process.env.API_BASE_URL || 'https://api.180workspace.com';
        const checkoutUrl = `${baseUrl}/api/v1/social-media/billing/pay-modal?session_id=${sessionId}&type=${type}&days=${days}&amount=${amount}&returnUrl=${encodeURIComponent(returnUrl)}`;

        return {
            checkoutUrl,
            sessionId,
            status: 'completed',
            provider: 'local_fallback',
            amount,
            currency: 'USD',
            type,
            days,
            pass: activatedPass,
        };
    }

    /**
     * Polls 180 Core checkout session settlement status and activates pass once settled.
     */
    static async verifyCheckoutSession(sessionId: string, userId: string, companyId?: string, userEmail?: string) {
        const identityServer = (process.env.IDENTITY_SERVER_URL || 'https://api.180core.cloud').replace(/\/+$/, '');
        const statusRes = await fetch(`${identityServer}/api/v1/checkout/sessions/${encodeURIComponent(sessionId)}/status`, {
            method: 'GET',
            headers: { 'Accept': 'application/json' },
        });
        if (!statusRes.ok) {
            throw new Error(`180 Pay session status check failed (HTTP ${statusRes.status})`);
        }
        const data: any = await statusRes.json();
        const state = String(data.status || data.paymentStatus || '').toLowerCase();
        const isSettled = this.isRemoteSessionPaid(data);

        let pass: any = null;
        if (isSettled) {
            const meta = data.metadata || {};
            // Recover stored pending session details in case 180 Core status endpoint omits metadata
            let storedPending: any = null;
            try {
                const company = await this.resolveCompany(meta.companyId || companyId, meta.userId || userId, meta.userEmail || userEmail);
                const curMeta = (typeof company?.metadata === 'object' && company?.metadata) ? company.metadata : {};
                if (Array.isArray(curMeta.pendingCheckoutSessions)) {
                    storedPending = curMeta.pendingCheckoutSessions.find((s: any) => s?.sessionId === sessionId);
                }
            } catch (_) {}

            const resolvedType = (meta.type || storedPending?.type) === 'recharge' ? 'recharge' : 'monthly';
            const resolvedDays = meta.days
                ? parseInt(String(meta.days), 10)
                : (storedPending?.days ? parseInt(String(storedPending.days), 10) : undefined);

            pass = await this.activatePass(
                meta.userId || storedPending?.userId || userId,
                meta.companyId || storedPending?.companyId || companyId,
                {
                    type: resolvedType,
                    days: resolvedDays,
                    amount: data.amount ? Number(data.amount) : storedPending?.amount,
                    sessionId,
                    userEmail: meta.userEmail || userEmail,
                }
            );
        }

        return { sessionId, status: state || 'pending', settled: isSettled, pass };
    }

    /**
     * Verifies X-180-Signature HMAC SHA-256 webhook signature and activates creator pass.
     */
    static async handleWebhook(rawOrParsedBody: any, headers?: Record<string, any>): Promise<any> {
        const secret =
            process.env['180_WEBHOOK_SECRET'] ||
            process.env.ONE_EIGHTY_WEBHOOK_SECRET ||
            process.env['180_CLIENT_SECRET'] ||
            process.env.ONE_EIGHTY_CLIENT_SECRET;

        const signatureHeader =
            headers?.['x-180-signature'] || headers?.['X-180-Signature'];
        const rawBuffer = Buffer.isBuffer(rawOrParsedBody)
            ? rawOrParsedBody
            : Buffer.from(
                  typeof rawOrParsedBody === 'string'
                      ? rawOrParsedBody
                      : JSON.stringify(rawOrParsedBody || {})
              );

        if (secret && signatureHeader) {
            const sig = String(signatureHeader).trim().replace(/^sha256=/i, '');
            const digest = crypto.createHmac('sha256', secret).update(rawBuffer).digest('hex');
            const sigBuf = Buffer.from(sig, 'utf8');
            const digBuf = Buffer.from(digest, 'utf8');
            if (sigBuf.length !== digBuf.length || !crypto.timingSafeEqual(sigBuf, digBuf)) {
                const err: any = new Error('Invalid X-180-Signature');
                err.statusCode = 401;
                throw err;
            }
        } else if (secret && !signatureHeader) {
            const err: any = new Error('Missing X-180-Signature header');
            err.statusCode = 401;
            throw err;
        }

        const payload = Buffer.isBuffer(rawOrParsedBody) || typeof rawOrParsedBody === 'string'
            ? JSON.parse(rawBuffer.toString('utf8'))
            : rawOrParsedBody;

        const eventType = String(payload?.type || payload?.event || '').toLowerCase();
        const isIgnorableEvent =
            eventType &&
            !['payment.succeeded', 'checkout.session.completed', 'subscription.activated', 'invoice.paid', 'monthly', 'recharge'].includes(eventType);

        if (isIgnorableEvent) {
            return { received: true, status: 'ignored', eventType };
        }

        const obj = payload?.data?.object || payload?.data || payload;
        const meta = obj?.metadata || payload?.metadata || {};
        const targetUserId = meta.userId || obj?.userId || payload?.userId;
        const targetCompanyId = meta.companyId || obj?.companyId || payload?.companyId;

        if (targetCompanyId || targetUserId) {
            await this.activatePass(targetUserId || 'webhook_user', targetCompanyId, {
                type: (meta.type || payload?.type) === 'recharge' ? 'recharge' : 'monthly',
                days: meta.days || payload?.days ? parseInt(String(meta.days || payload?.days), 10) : undefined,
                amount: obj?.amount || payload?.amount ? Number(obj?.amount || payload?.amount) : undefined,
            });
        }

        return { received: true, status: 'processed', eventType: eventType || 'legacy' };
    }

    /**
     * Available plans configuration.
     */
    static async getPlans() {
        return [
            {
                id: 'pro_monthly',
                name: '180 Social Studio Creator Monthly',
                price: 20.0,
                interval: 'monthly',
                description: 'Full unlimited access to AI Director, Studio Video Engine, Autopilot Swarm & Multi-Platform Publishing.',
                features: [
                    'Unlimited Social Accounts (Instagram, YouTube, LinkedIn, Facebook)',
                    'AI Video Director & Kinetic Auto-Captions',
                    'Autonomous Autopilot Calendar Generator (7, 14, 30 days & Custom)',
                    'Direct Video & Reel Auto-Publishing',
                ],
            },
            {
                id: 'daily_pass',
                name: 'Recharge & Use Pass',
                price: 0.71,
                interval: 'daily',
                description: 'Pay as you go per day based on $20 / 28 days. Exact 24-hour access per day purchased.',
                features: [
                    'Full Studio Creator Access for Exact 24 Hours per Day',
                    'Stackable: Additional days add 24 hours to existing remaining time',
                    'Zero long-term commitment',
                ],
            },
        ];
    }
}
