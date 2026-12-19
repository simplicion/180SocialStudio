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

const testJwtSecret = () =>
    process.env.JWT_SECRET || process.env.JWT_ACCESS_SECRET || '180_social_studio_jwt_secret_dev';

let server: http.Server;
let base = '';

const companyState: any = {
    id: 'sec_co_1',
    name: 'Security Test Studio',
    slug: 'sec-test-studio',
    subscriptionStatus: 'expired',
    metadata: {},
};

const userState: any = {
    id: 'sec_user_1',
    email: 'creator@sec.test',
    name: 'Sec Creator',
    role: 'creator',
    companyId: 'sec_co_1',
};

const db = prisma as any;
const origCompany = db.company;
const origUser = db.user;

function stubPrisma() {
    db.company = {
        findUnique: async ({ where }: any) => (where?.id === companyState.id ? companyState : null),
        findFirst: async () => companyState,
        upsert: async () => companyState,
        create: async ({ data }: any) => Object.assign(companyState, data),
        update: async ({ data }: any) => {
            if (data.metadata !== undefined) companyState.metadata = data.metadata;
            if (data.subscriptionStatus !== undefined) companyState.subscriptionStatus = data.subscriptionStatus;
            return companyState;
        },
    };
    db.user = {
        findFirst: async () => userState,
        create: async ({ data }: any) => Object.assign(userState, data),
        update: async ({ data }: any) => Object.assign(userState, data),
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
    guardedRouter.get('/projects', (_req, res) => res.json({ success: true, projects: [] }));
    guardedRouter.post('/trend-lab/start', (_req, res) => res.status(202).json({ success: true }));
    guardedRouter.post('/autopilot/start', (_req, res) => res.status(202).json({ success: true }));
    app.use('/api/v1/social-media', protect, guardedRouter);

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
