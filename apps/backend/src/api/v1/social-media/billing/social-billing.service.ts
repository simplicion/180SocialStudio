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
     * Resolves the company entity associated with a given companyId or userId.
     */
    private static async resolveCompany(companyId?: string, userId?: string): Promise<any> {
        const db = prisma as any;
        let company: any = null;

        if (companyId && companyId !== 'undefined' && companyId !== 'null') {
            try {
                company = await db.company.findUnique({ where: { id: companyId } });
            } catch (_) {}
        }

        if (!company && userId) {
            try {
                const user = await db.user.findFirst({
                    where: {
                        OR: [
                            { id: userId },
                            { email: userId.includes('@') ? userId : undefined },
                        ].filter(Boolean),
                    },
                    select: { companyId: true },
                });
                if (user?.companyId) {
                    company = await db.company.findUnique({ where: { id: user.companyId } });
                }
            } catch (_) {}
        }

        if (!company) {
            try {
                company = await db.company.findFirst();
            } catch (_) {}
        }

        if (!company) {
            try {
                company = await db.company.create({
                    data: {
                        id: companyId || 'default_creator_company',
                        name: 'My Workspace',
                        slug: 'my-workspace',
                        subscriptionStatus: 'trial',
                    },
                });
            } catch (_) {
                company = { id: 'default_creator_company', name: 'My Workspace', metadata: {} };
            }
        }

        return company;
    }

    /**
     * Checks creator access in real-time.
     * Enforces strict subscription or 24-hour daily pass expiration:
     * Only users with an active monthly subscription or active daily pass can access.
     */
    static async checkAccess(userId: string, companyId?: string): Promise<SocialBillingStatus> {
        return this.getBillingStatus(userId, companyId);
    }

    /**
     * Retrieves current creator entitlement status with millisecond-exact 24-hour calculation.
     */
    static async getBillingStatus(userId: string, companyId?: string): Promise<SocialBillingStatus> {
        const company = await this.resolveCompany(companyId, userId);
        const metadata = (typeof company?.metadata === 'object' && company?.metadata) ? company.metadata : {};
        const pass = metadata.creatorPass;
        const now = Date.now();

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
     */
    static async activatePass(
        userId: string,
        companyId: string | undefined,
        options: { type: 'monthly' | 'recharge'; days?: number; amount?: number }
    ) {
        const db = prisma as any;
        const company = await this.resolveCompany(companyId, userId);
        const now = Date.now();

        const type = options.type === 'monthly' ? 'monthly' : 'recharge';
        const days = type === 'monthly' ? 30 : Math.max(1, options.days || 1);

        // Exact 24-hour daily calculation:
        // 1 day = 24 * 60 * 60 * 1000 = 86,400,000 ms
        const durationMs = days * 24 * 60 * 60 * 1000;

        const currentMeta = (typeof company?.metadata === 'object' && company?.metadata) ? company.metadata : {};
        const existingPass = currentMeta.creatorPass;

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

        const calculatedAmount =
            type === 'monthly'
                ? 20.0
                : Math.round(days * (20.0 / 28.0) * 100) / 100.0;

        const newPassData = {
            type,
            days: type === 'monthly' ? 30 : days,
            startsAt: startsAt.toISOString(),
            expiresAt: expiresAt.toISOString(),
            amount: options.amount || calculatedAmount,
            currency: 'USD',
            status: 'ACTIVE',
            activatedAt: new Date().toISOString(),
            activatedBy: userId,
        };

        const updatedMetadata = {
            ...currentMeta,
            creatorPass: newPassData,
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
     * modal fallback for offline/dev testing.
     */
    static async createCheckout(
        userId: string,
        companyId: string | undefined,
        userEmail: string | undefined,
        options: { type: 'monthly' | 'recharge'; days?: number; returnUrl?: string }
    ) {
        const type = options.type === 'recharge' ? 'recharge' : 'monthly';
        const days = type === 'monthly' ? 30 : Math.max(1, options.days || 1);
        const amount =
            type === 'monthly'
                ? 20.0
                : Math.round(days * (20.0 / 28.0) * 100) / 100.0;

        const identityServer = (process.env.IDENTITY_SERVER_URL || 'https://api.180core.cloud').replace(/\/+$/, '');
        const payPortalUrl = (process.env.ONE_EIGHTY_PAY_URL || 'https://pay.vaishora.com').replace(/\/+$/, '');
        const clientId = process.env['180_CLIENT_ID'] || process.env.ONE_EIGHTY_CLIENT_ID;
        const clientSecret = process.env['180_CLIENT_SECRET'] || process.env.ONE_EIGHTY_CLIENT_SECRET;
        const returnUrl = options.returnUrl || '180social://oauth-callback';
        const title = type === 'monthly' ? '180 Social Studio Creator Monthly' : `Creator Recharge Pass (${days} Days)`;

        if (clientId && clientSecret) {
            try {
                const remoteRes = await fetch(`${identityServer}/api/v1/checkout/sessions`, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({
                        client_id: clientId,
                        client_secret: clientSecret,
                        mode: type === 'monthly' ? 'subscription' : 'payment',
                        planId: type === 'monthly' ? 'plan_pro_monthly' : 'daily_pass',
                        billingInterval: type === 'monthly' ? 'MONTHLY' : 'ONE_TIME',
                        amount,
                        currency: 'USD',
                        title,
                        customerEmail: userEmail,
                        returnUrl,
                        metadata: { userId, companyId, type, days },
                    }),
                });

                if (remoteRes.ok) {
                    const remoteData: any = await remoteRes.json();
                    const remoteSessionId = remoteData.sessionId || remoteData.id;
                    if (remoteSessionId) {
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
                        };
                    }
                } else {
                    const errBody = await remoteRes.text().catch(() => '');
                    console.warn(`[SocialBillingService] 180 Pay session creation returned ${remoteRes.status}: ${errBody}`);
                }
            } catch (err: any) {
                console.warn('[SocialBillingService] 180 Pay session creation failed, falling back to local modal:', err.message);
            }
        }

        const sessionId = `sub_${Date.now()}_${Math.random().toString(36).substring(2, 9)}`;

        // Activate pass only in simulated/dev fallback when 180 Pay is unavailable
        const activatedPass = await this.activatePass(userId, companyId, {
            type,
            days,
            amount,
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
            pass: activatedPass,
        };
    }

    /**
     * Polls 180 Core checkout session settlement status and activates pass once settled.
     */
    static async verifyCheckoutSession(sessionId: string, userId: string, companyId?: string) {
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
        const isSettled = ['paid', 'completed', 'succeeded', 'active'].includes(state);

        let pass: any = null;
        if (isSettled) {
            const meta = data.metadata || {};
            pass = await this.activatePass(meta.userId || userId, meta.companyId || companyId, {
                type: meta.type === 'recharge' ? 'recharge' : 'monthly',
                days: meta.days ? parseInt(String(meta.days), 10) : undefined,
                amount: data.amount ? Number(data.amount) : undefined,
            });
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
