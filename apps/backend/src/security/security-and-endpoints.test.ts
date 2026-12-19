import test, { after, before } from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import http from 'http';
import fs from 'fs';
import os from 'os';
import path from 'path';
import type { AddressInfo } from 'net';
import jwt from 'jsonwebtoken';
import { prisma } from '@workspace/db';
import { clearAuthTokenCache, protect } from '../middleware/auth';
import authRoutes from '../routes/auth.routes';
import filesRoutes from '../routes/files.routes';
import socialBillingRoutes from '../api/v1/social-media/billing/social-billing.routes';
import { requireActiveSubscriptionOrPass } from '../middleware/creator-access-guard';
import { SocialBillingService } from '../api/v1/social-media/billing/social-billing.service';
import { sendRouteError } from '../api/v1/social-media/route-errors';

const testJwtSecret = () =>
    process.env.JWT_SECRET || process.env.JWT_ACCESS_SECRET || '180_social_studio_jwt_secret_dev';

let server: http.Server;
let base = '';

const companies = new Map<string, any>([
    [
        'sec_co_1',
        {
            id: 'sec_co_1',
            name: 'Security Test Studio',
            slug: 'sec-test-studio',
            subscriptionStatus: 'expired',
            metadata: {},
        },
    ],
]);

const users = new Map<string, any>([
    [
        'creator@sec.test',
        {
            id: 'sec_user_1',
            email: 'creator@sec.test',
            name: 'Sec Creator',
            role: 'creator',
            companyId: 'sec_co_1',
        },
    ],
]);

const companyState: any = companies.get('sec_co_1');

const db = prisma as any;
const origCompany = db.company;
const origUser = db.user;

function stubPrisma() {
    db.company = {
        findUnique: async ({ where }: any) => (where?.id ? companies.get(where.id) || null : null),
        findFirst: async () => companies.values().next().value || null,
        upsert: async ({ where, create, update }: any) => {
            const key = where?.id || create?.id;
            const existing = key ? companies.get(key) : null;
            if (existing) {
                Object.assign(existing, update || {});
                return existing;
            }
            const next = { metadata: {}, ...create };
            companies.set(next.id, next);
            return next;
        },
        create: async ({ data }: any) => {
            const id = data?.id || `co_auto_${companies.size + 1}`;
            const rec = { metadata: {}, ...data, id };
            companies.set(id, rec);
            return rec;
        },
        update: async ({ where, data }: any) => {
            const rec = (where?.id ? companies.get(where.id) : companyState) || companyState;
            if (data.metadata !== undefined) rec.metadata = data.metadata;
            if (data.subscriptionStatus !== undefined) rec.subscriptionStatus = data.subscriptionStatus;
            if (data.name !== undefined) rec.name = data.name;
            return rec;
        },
    };
    db.user = {
        findFirst: async ({ where }: any) => {
            if (where?.OR) {
                for (const cond of where.OR) {
                    if (cond.email && users.has(String(cond.email).toLowerCase())) {
                        return users.get(String(cond.email).toLowerCase());
                    }
                    if (cond.id) {
                        for (const u of users.values()) {
                            if (u.id === cond.id) return u;
                        }
                    }
                }
                return null;
            }
            if (where?.email) return users.get(String(where.email).toLowerCase()) || null;
            if (where?.id) {
                for (const u of users.values()) {
                    if (u.id === where.id) return u;
                }
            }
            return null;
        },
        upsert: async ({ where, create, update }: any) => {
            const email = String(where?.email || create?.email || '').toLowerCase();
            const existing = email ? users.get(email) : null;
            if (existing) {
                Object.assign(existing, update || {});
                return existing;
            }
            const next = { ...create, email };
            if (email) users.set(email, next);
            return next;
        },
        create: async ({ data }: any) => {
            const email = String(data?.email || '').toLowerCase();
            const next = { ...data, ...(email ? { email } : {}) };
            if (email) users.set(email, next);
            return next;
        },
        update: async ({ where, data }: any) => {
            const email = where?.email ? String(where.email).toLowerCase() : undefined;
            const existing = email ? users.get(email) : users.values().next().value;
            if (existing) Object.assign(existing, data);
            return existing;
        },
    };
}

function httpCall(
    method: string,
    urlPath: string,
    opts: { headers?: Record<string, string>; body?: any; rawBody?: string } = {}
): Promise<{ status: number; json: any; text: string }> {
    const raw =
        opts.rawBody !== undefined
            ? opts.rawBody
            : opts.body !== undefined
            ? JSON.stringify(opts.body)
            : undefined;
    return new Promise((resolve, reject) => {
        const req = http.request(
            `${base}${urlPath}`,
            {
                method,
                agent: false,
                headers: {
                    ...(opts.rawBody === undefined && opts.body !== undefined ? { 'Content-Type': 'application/json' } : {}),
                    ...(raw !== undefined ? { 'Content-Length': String(Buffer.byteLength(raw)) } : {}),
                    ...(opts.headers || {}),
                },
            },
            (res) => {
                const chunks: Buffer[] = [];
                res.on('data', (c) => chunks.push(c));
                res.on('end', () => {
                    const text = Buffer.concat(chunks).toString('utf8');
                    let json: any = null;
                    try {
                        json = JSON.parse(text);
                    } catch {}
                    resolve({ status: res.statusCode || 0, json, text });
                });
            }
        );
        req.on('error', reject);
        if (raw !== undefined) req.write(raw);
        req.end();
    });
}

before(async () => {
    stubPrisma();
    const app = express();
    app.use(express.json());
    app.use('/api/auth', authRoutes);
    app.use('/api/v1/social-media/billing', socialBillingRoutes);
    app.use('/api/files', filesRoutes);
    app.get('/api/billing', protect, async (req: any, res) => {
        const status = await SocialBillingService.getBillingStatus(req.user.id, req.user.companyId, req.user.email);
        return res.json({
            canAccess: status.canAccess,
            isPaidPlan: status.canAccess,
            isExpired: !status.canAccess,
            enabledApps: status.canAccess ? ['social-media'] : [],
        });
    });

    const guardedRouter = express.Router();
    guardedRouter.use(requireActiveSubscriptionOrPass);
    for (const prefix of [
        '/projects',
        '/saved-banks',
        '/assets',
        '/content-calendar',
        '/posts',
        '/calendar-pieces',
        '/accounts',
        '/brand-voice',
        '/inbox',
        '/evergreen',
        '/engagement',
        '/manager',
        '/library',
    ]) {
        guardedRouter.get(prefix, (_req, res) => res.json({ success: true, route: prefix }));
    }
    guardedRouter.post('/projects/p1/trend-lab/start', (_req, res) => res.status(202).json({ success: true }));
    guardedRouter.post('/projects/p1/autopilot/start', (_req, res) => res.status(202).json({ success: true }));
    guardedRouter.post('/projects/p1/creative/concept', (_req, res) => res.status(200).json({ success: true }));
    app.use('/api/v1/social-media', protect, guardedRouter);

    // Mounted protected media-editor & desktop contract routes
    app.post('/api/v1/media-editor/ai-direct', protect, (_req, res) => res.json({ success: true }));
    app.get('/api/desktop/devices', protect, (_req, res) => res.json({ success: true, devices: [] }));

    // Route error redaction probe
    app.get('/__test/redact-ai-error', (_req, res) =>
        sendRouteError(
            res,
            Object.assign(new Error('Incorrect API key provided: sk-proj-secret1234567890abcdef'), {
                code: 'AI_PROVIDER_ERROR',
                statusCode: 502,
            }),
            'test'
        )
    );

    server = app.listen(0);
    await new Promise((r) => server.once('listening', r));
    base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});

after(async () => {
    db.company = origCompany;
    db.user = origUser;
    clearAuthTokenCache();
    await new Promise((r) => server?.close(r));
});

test('security: rejects unsigned (alg=none) and invalid-signature JWTs with 401', async () => {
    const header = Buffer.from(JSON.stringify({ alg: 'none', typ: 'JWT' })).toString('base64url');
    const payload = Buffer.from(JSON.stringify({ id: 'victim', email: 'victim@evil.test', role: 'admin' })).toString('base64url');
    const unsignedJwt = `${header}.${payload}.`;

    const origFetch = globalThis.fetch;
    globalThis.fetch = (async () => new Response('Unauthorized', { status: 401 })) as any;
    try {
        clearAuthTokenCache();
        const r1 = await httpCall('GET', '/api/auth/me', {
            headers: { Authorization: `Bearer ${unsignedJwt}` },
        });
        assert.equal(r1.status, 401);

        const forgedHmac = jwt.sign({ id: 'attacker', email: 'a@b.c' }, 'wrong_secret_key');
        const r2 = await httpCall('GET', '/api/v1/social-media/projects', {
            headers: { Authorization: `Bearer ${forgedHmac}` },
        });
        assert.equal(r2.status, 401);
    } finally {
        globalThis.fetch = origFetch;
    }
});

test('security: verifies genuine 180 Core SSO tokens online and rejects expired tokens', async () => {
    const origFetch = globalThis.fetch;
    const ssoJwt = jwt.sign({ sub: 'sso_usr_1', email: 'creator@sec.test' }, 'remote_180core_key');
    globalThis.fetch = (async () =>
        new Response(
            JSON.stringify({
                user: { id: 'sec_user_1', email: 'creator@sec.test', name: 'Sec Creator', role: 'creator' },
            }),
            { status: 200, headers: { 'Content-Type': 'application/json' } }
        )) as any;

    try {
        clearAuthTokenCache();
        const ok = await httpCall('GET', '/api/v1/social-media/billing/status', {
            headers: { Authorization: `Bearer ${ssoJwt}` },
        });
        assert.equal(ok.status, 200);
        assert.equal(ok.json.success, true);

        const expiredJwt = jwt.sign({ id: 'sec_user_1', exp: Math.floor(Date.now() / 1000) - 60 }, testJwtSecret());
        const expiredRes = await httpCall('GET', '/api/v1/social-media/billing/status', {
            headers: { Authorization: `Bearer ${expiredJwt}` },
        });
        assert.equal(expiredRes.status, 401);
        assert.equal(expiredRes.json.code, 'TOKEN_EXPIRED');
    } finally {
        globalThis.fetch = origFetch;
    }
});

test('security: blocks unauthenticated billing mutation and unverified /activate free pass bypass', async () => {
    const anonStatus = await httpCall('GET', '/api/v1/social-media/billing/status');
    assert.equal(anonStatus.status, 401);

    const anonActivate = await httpCall('POST', '/api/v1/social-media/billing/activate', {
        body: { type: 'monthly' },
    });
    assert.equal(anonActivate.status, 401);

    const token = jwt.sign(
        { id: 'sec_user_1', email: 'creator@sec.test', companyId: 'sec_co_1' },
        testJwtSecret()
    );
    const bypassAttempt = await httpCall('POST', '/api/v1/social-media/billing/activate', {
        headers: { Authorization: `Bearer ${token}` },
        body: { type: 'monthly', days: 30 },
    });
    assert.equal(bypassAttempt.status, 402);
    assert.equal(bypassAttempt.json.error, 'PAYMENT_VERIFICATION_REQUIRED');

    // Guard blocks creation endpoints while unpaid
    const lockedProjects = await httpCall('GET', '/api/v1/social-media/projects', {
        headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(lockedProjects.status, 403);
    assert.equal(lockedProjects.json.code, 'SUBSCRIPTION_EXPIRED');

    // Settled sessionId unlocks access via POST /activate & reflects in /api/billing + guarded routes
    const origFetch = globalThis.fetch;
    globalThis.fetch = (async () =>
        new Response(
            JSON.stringify({ success: true, status: 'CAPTURED', isPaid: true }),
            { status: 200, headers: { 'Content-Type': 'application/json' } }
        )) as any;

    try {
        const verifiedActivate = await httpCall('POST', '/api/v1/social-media/billing/activate', {
            headers: { Authorization: `Bearer ${token}` },
            body: { sessionId: 'cs_settled_real_1' },
        });
        assert.equal(verifiedActivate.status, 200);
        assert.equal(verifiedActivate.json.canAccess, true);

        const apiBilling = await httpCall('GET', '/api/billing', {
            headers: { Authorization: `Bearer ${token}` },
        });
        assert.equal(apiBilling.status, 200);
        assert.equal(apiBilling.json.canAccess, true);

        const unlockedProjects = await httpCall('GET', '/api/v1/social-media/projects', {
            headers: { Authorization: `Bearer ${token}` },
        });
        assert.equal(unlockedProjects.status, 200);
    } finally {
        globalThis.fetch = origFetch;
    }
});

test('security: upload-direct blocks unauthenticated/unsigned PUT and accepts valid HMAC presigned URLs', async () => {
    const anonPut = await httpCall('PUT', '/api/files/upload-direct?key=evil.txt', {
        rawBody: 'malicious',
    });
    assert.equal(anonPut.status, 401);

    const token = jwt.sign(
        { id: 'sec_user_1', email: 'creator@sec.test', companyId: 'sec_co_1' },
        testJwtSecret()
    );
    const presign = await httpCall('GET', '/api/files/presigned-url?key=..%2F..%2Fsim_test.txt', {
        headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(presign.status, 200);
    assert.ok(!String(presign.json.key).includes('..'));

    const parsed = new URL(presign.json.url);
    const signedPut = await httpCall('PUT', `${parsed.pathname}${parsed.search}`, {
        rawBody: 'verified upload payload',
    });
    assert.equal(signedPut.status, 200);
    assert.equal(signedPut.json.success, true);

    // Clean uploaded scratch file if created in cwd/uploads
    const uploadedFile = path.resolve(process.cwd(), 'uploads', presign.json.key);
    if (fs.existsSync(uploadedFile)) fs.unlinkSync(uploadedFile);

    // Public plans remain accessible without auth
    const plans = await httpCall('GET', '/api/v1/social-media/billing/plans');
    assert.equal(plans.status, 200);
    assert.equal(plans.json.plans.length, 2);
    assert.ok(os.platform().length > 0);
});

test('security: production /login and /google reject unverified credentials and forged tokens', async () => {
    const origNodeEnv = process.env.NODE_ENV;
    const origJwt = process.env.JWT_SECRET;
    const origRefresh = process.env.JWT_REFRESH_SECRET;
    const origFetch = globalThis.fetch;

    process.env.NODE_ENV = 'production';
    process.env.JWT_SECRET = 'prod_sim_secret_key_must_be_set';
    process.env.JWT_REFRESH_SECRET = 'prod_sim_refresh_key_must_be_set';

    try {
        // Passwordless /login must be rejected with 400 in production
        const noPass = await httpCall('POST', '/api/auth/login', {
            body: { email: 'victim@example.com' },
        });
        assert.equal(noPass.status, 400);

        // Wrong credentials / unreachable 180 Core returns 401 in production
        globalThis.fetch = (async () => new Response('Unauthorized', { status: 401 })) as any;
        const badCreds = await httpCall('POST', '/api/auth/login', {
            body: { email: 'victim@example.com', password: 'wrong-password' },
        });
        assert.equal(badCreds.status, 401);

        // Forged Google idToken must be rejected with 401
        const badGoogle = await httpCall('POST', '/api/auth/google', {
            body: { idToken: 'forged-google-token' },
        });
        assert.equal(badGoogle.status, 401);
        assert.equal(badGoogle.json.code, 'INVALID_GOOGLE_TOKEN');

        // Verified Google token creates isolated user + company (not sec_co_1!)
        globalThis.fetch = (async () =>
            new Response(
                JSON.stringify({
                    sub: 'google_sub_888',
                    email: 'fresh.google@example.com',
                    email_verified: 'true',
                    name: 'Fresh Google Creator',
                }),
                { status: 200, headers: { 'Content-Type': 'application/json' } }
            )) as any;

        const okGoogle = await httpCall('POST', '/api/auth/google', {
            body: { idToken: 'valid-google-token' },
        });
        assert.equal(okGoogle.status, 200);
        assert.equal(okGoogle.json.user.email, 'fresh.google@example.com');
        assert.notEqual(okGoogle.json.company.id, 'sec_co_1');
    } finally {
        globalThis.fetch = origFetch;
        process.env.NODE_ENV = origNodeEnv;
        process.env.JWT_SECRET = origJwt;
        process.env.JWT_REFRESH_SECRET = origRefresh;
    }
});

test('security: /api/auth/me reflects real unpaid->paid billing and isolates tenants + blocks prod free checkout fallback', async () => {
    // Isolate a second brand-new tenant userB (has NO active subscription)
    const userBToken = jwt.sign(
        { id: 'sec_user_2', email: 'tenantb@sec.test' },
        testJwtSecret()
    );

    const meB = await httpCall('GET', '/api/auth/me', {
        headers: { Authorization: `Bearer ${userBToken}` },
    });
    assert.equal(meB.status, 200);
    assert.notEqual(meB.json.company.id, 'sec_co_1');
    assert.equal(meB.json.entitlements.isPaidPlan, false);
    assert.equal(meB.json.entitlements.canAccess, false);
    assert.equal(meB.json.entitlements.subscriptionStatus, 'expired');
    assert.deepEqual(meB.json.entitlements.enabledApps, []);

    // Tenant A (sec_co_1 was activated in earlier test) reflects live active entitlement
    const userAToken = jwt.sign(
        { id: 'sec_user_1', email: 'creator@sec.test', companyId: 'sec_co_1' },
        testJwtSecret()
    );
    const meA = await httpCall('GET', '/api/auth/me', {
        headers: { Authorization: `Bearer ${userAToken}` },
    });
    assert.equal(meA.status, 200);
    assert.equal(meA.json.entitlements.isPaidPlan, true);
    assert.equal(meA.json.entitlements.canAccess, true);
    assert.equal(meA.json.entitlements.subscriptionStatus, 'active');

    // Full route-group sweep: Tenant B (unpaid) blocked with 403 across all social routes, Tenant A (paid) allowed
    for (const pathItem of [
        '/api/v1/social-media/projects',
        '/api/v1/social-media/saved-banks',
        '/api/v1/social-media/content-calendar',
        '/api/v1/social-media/posts',
        '/api/v1/social-media/calendar-pieces',
        '/api/v1/social-media/accounts',
        '/api/v1/social-media/brand-voice',
        '/api/v1/social-media/inbox',
        '/api/v1/social-media/evergreen',
        '/api/v1/social-media/engagement',
        '/api/v1/social-media/manager',
        '/api/v1/social-media/library',
    ]) {
        const resB = await httpCall('GET', pathItem, { headers: { Authorization: `Bearer ${userBToken}` } });
        assert.equal(resB.status, 403, `Expected 403 for unpaid tenant on ${pathItem}`);
        const resA = await httpCall('GET', pathItem, { headers: { Authorization: `Bearer ${userAToken}` } });
        assert.equal(resA.status, 200, `Expected 200 for paid tenant on ${pathItem}`);
    }

    // In NODE_ENV=production, createCheckout refuses local_fallback free activation if 180 Pay fails
    const origNodeEnv = process.env.NODE_ENV;
    const origId = process.env['180_CLIENT_ID'];
    const origSecret = process.env['180_CLIENT_SECRET'];
    process.env.NODE_ENV = 'production';
    delete process.env['180_CLIENT_ID'];
    delete process.env['180_CLIENT_SECRET'];
    try {
        await assert.rejects(
            () =>
                SocialBillingService.createCheckout('sec_user_2', meB.json.company.id, 'tenantb@sec.test', {
                    type: 'monthly',
                }),
            (err: any) => err?.statusCode === 502 && err?.code === 'CHECKOUT_UNAVAILABLE'
        );
    } finally {
        process.env.NODE_ENV = origNodeEnv;
        process.env['180_CLIENT_ID'] = origId;
        process.env['180_CLIENT_SECRET'] = origSecret;
    }

    // Sensitive API key error redaction
    const redacted = await httpCall('GET', '/__test/redact-ai-error');
    assert.equal(redacted.status, 502);
    assert.ok(!redacted.text.includes('sk-proj-secret1234567890abcdef'));
});

test('competitor radar analyzer computes real benchmarks and returns 3 scripts across platforms', async () => {
    const { PlatformTeamService } = await import('../api/v1/social-media/../../../node_modules/@workspace/social-media/src/index'.replace(
        '/api/v1/social-media/../../../node_modules/@workspace/social-media/src/index',
        ''
    )).catch(async () => await import('@workspace/social-media'));
    const svc = new PlatformTeamService({
        db: {
            project: {
                findFirst: async () => ({
                    id: 'p_rad_1',
                    companyId: 'sec_co_1',
                    socialSettings: {
                        competitorRadar: {
                            instagram: {
                                handles: ['rival_one'],
                                scan: {
                                    top: [
                                        { account: 'rival_one', hook: 'Hook A', outlierMultiple: 4.2, views: 20000, likes: 1000, comments: 50 },
                                        { account: 'rival_one', hook: 'Hook B', outlierMultiple: 2.0, views: 10000, likes: 400, comments: 20 },
                                    ],
                                    provenFormulas: [{ formulaName: 'Nobody Tells You', count: 1 }],
                                },
                            },
                        },
                    },
                }),
                updateMany: async () => ({ count: 1 }),
            },
            socialAccount: {
                findFirst: async () => null,
            },
        },
        replyAi: {
            requireLlm: async () => ({ generate: async () => '' }),
            loadBrand: async () => ({ context: 'Brand Voice', forbiddenWords: [] }),
            findForbidden: () => [],
            generate: async () =>
                JSON.stringify([
                    { title: 'Idea 1', hook: 'Hook 1', script: 'Full script 1', cta: 'Follow', expectedViews: 16000 },
                    { title: 'Idea 2', hook: 'Hook 2', script: 'Full script 2', cta: 'Save', expectedViews: 17000 },
                    { title: 'Idea 3', hook: 'Hook 3', script: 'Full script 3', cta: 'Share', expectedViews: 18000 },
                ]),
            parseJson: (s: string) => JSON.parse(s),
        } as any,
    });

    const out = await svc.analyzeRadarIdeas('instagram', { companyId: 'sec_co_1', projectId: 'p_rad_1' });
    assert.equal(out.benchmarks.avgViews, 15000);
    assert.equal(out.benchmarks.avgLikes, 700);
    assert.equal(out.ideas.length, 3);
    assert.equal(out.ideas[0].title, 'Idea 1');
});
