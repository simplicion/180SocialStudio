import test from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'crypto';
import { prisma } from '@workspace/db';
import { SocialBillingService } from './social-billing.service';

function stubCompanyDb() {
    const db = prisma as any;
    const saved = {
        findUnique: db.company?.findUnique,
        findFirst: db.company?.findFirst,
        create: db.company?.create,
        update: db.company?.update,
    };

    const companyRecord: any = {
        id: 'test_company_1',
        name: 'Test Creator Studio',
        metadata: {},
    };

    db.company = {
        findUnique: async () => companyRecord,
        findFirst: async () => companyRecord,
        create: async ({ data }: any) => ({ ...companyRecord, ...data }),
        update: async ({ data }: any) => {
            companyRecord.metadata = data.metadata;
            companyRecord.subscriptionStatus = data.subscriptionStatus;
            return companyRecord;
        },
    };

    return {
        companyRecord,
        restore: () => {
            db.company = saved;
        },
    };
}

test('createCheckout calls 180 Core /api/v1/checkout/sessions when credentials exist', async () => {
    const dbStub = stubCompanyDb();
    const origFetch = globalThis.fetch;
    const origId = process.env['180_CLIENT_ID'];
    const origSecret = process.env['180_CLIENT_SECRET'];

    process.env['180_CLIENT_ID'] = 'test_client_id';
    process.env['180_CLIENT_SECRET'] = 'test_client_secret';

    let capturedUrl = '';
    let capturedBody: any = null;
    globalThis.fetch = (async (url: any, init: any) => {
        capturedUrl = String(url);
        capturedBody = JSON.parse(init.body);
        return new Response(
            JSON.stringify({ sessionId: 'cs_live_12345', status: 'pending' }),
            { status: 200, headers: { 'Content-Type': 'application/json' } }
        );
    }) as any;

    try {
        const res = await SocialBillingService.createCheckout('user_1', 'test_company_1', 'u@example.com', {
            type: 'monthly',
            returnUrl: '180social://oauth-callback',
        });

        assert.equal(capturedUrl, 'https://api.180core.cloud/api/v1/checkout/sessions');
        assert.equal(capturedBody.client_id, 'test_client_id');
        assert.equal(capturedBody.client_secret, 'test_client_secret');
        assert.equal(capturedBody.mode, 'subscription');
        assert.equal(res.sessionId, 'cs_live_12345');
        assert.equal(res.provider, '180_pay');
        assert.match(res.checkoutUrl, /^https:\/\/pay\.vaishora\.com\/checkout\/cs_live_12345\?/);
    } finally {
        globalThis.fetch = origFetch;
        process.env['180_CLIENT_ID'] = origId;
        process.env['180_CLIENT_SECRET'] = origSecret;
        dbStub.restore();
    }
});

test('handleWebhook verifies X-180-Signature HMAC SHA-256 and rejects invalid signatures', async () => {
    const dbStub = stubCompanyDb();
    const origWebhookSecret = process.env['180_WEBHOOK_SECRET'];
    const origClientSecret = process.env['180_CLIENT_SECRET'];
    process.env['180_WEBHOOK_SECRET'] = 'synthetic_webhook_signing_key';

    const payloadObj = {
        type: 'payment.succeeded',
        data: {
            amount: 20,
            metadata: { userId: 'user_1', companyId: 'test_company_1', type: 'monthly' },
        },
    };
    const rawBuf = Buffer.from(JSON.stringify(payloadObj), 'utf8');
    const validSig = crypto
        .createHmac('sha256', 'synthetic_webhook_signing_key')
        .update(rawBuf)
        .digest('hex');

    try {
        await assert.rejects(
            () => SocialBillingService.handleWebhook(rawBuf, { 'x-180-signature': '0'.repeat(64) }),
            (err: any) => err?.statusCode === 401
        );

        const ok = await SocialBillingService.handleWebhook(rawBuf, { 'x-180-signature': validSig });
        assert.equal(ok.received, true);
        assert.equal(ok.status, 'processed');
        assert.equal(dbStub.companyRecord.metadata.creatorPass.type, 'monthly');
        assert.equal(dbStub.companyRecord.metadata.creatorPass.status, 'ACTIVE');
    } finally {
        process.env['180_WEBHOOK_SECRET'] = origWebhookSecret;
        process.env['180_CLIENT_SECRET'] = origClientSecret;
        dbStub.restore();
    }
});

test('verifyCheckoutSession polls 180 Core and activates pass once settled (including CAPTURED / isPaid)', async () => {
    const dbStub = stubCompanyDb();
    const origFetch = globalThis.fetch;

    globalThis.fetch = (async () =>
        new Response(
            JSON.stringify({
                success: true,
                status: 'CAPTURED',
                isPaid: true,
                transactionId: 'pay_180_test_1',
                returnUrl: 'workspace180://oauth/callback',
            }),
            { status: 200, headers: { 'Content-Type': 'application/json' } }
        )) as any;

    try {
        const res = await SocialBillingService.verifyCheckoutSession('cs_test_99', 'user_1', 'test_company_1');
        assert.equal(res.settled, true);
        assert.equal(res.pass.type, 'monthly');
        assert.equal(res.pass.days, 30);

        // Idempotent second call with same sessionId must NOT stack another 30 days
        const prevExpiry = res.pass.expiresAt;
        const res2 = await SocialBillingService.verifyCheckoutSession('cs_test_99', 'user_1', 'test_company_1');
        assert.equal(res2.settled, true);
        assert.equal(res2.pass.expiresAt, prevExpiry);
    } finally {
        globalThis.fetch = origFetch;
        dbStub.restore();
    }
});

test('getBillingStatus auto-reconciles pending 180 Pay sessions from server', async () => {
    const dbStub = stubCompanyDb();
    dbStub.companyRecord.metadata = {
        pendingCheckoutSessions: [
            {
                sessionId: 'cs_pending_abc',
                userId: 'user_1',
                companyId: 'test_company_1',
                type: 'monthly',
                days: 30,
                amount: 20,
                createdAt: new Date().toISOString(),
            },
        ],
    };
    const origFetch = globalThis.fetch;
    globalThis.fetch = (async () =>
        new Response(
            JSON.stringify({ success: true, status: 'CAPTURED', isPaid: true }),
            { status: 200, headers: { 'Content-Type': 'application/json' } }
        )) as any;

    try {
        const st = await SocialBillingService.getBillingStatus('user_1', 'test_company_1');
        assert.equal(st.canAccess, true);
        assert.equal(st.hasActiveSubscription, true);
        assert.equal(dbStub.companyRecord.metadata.pendingCheckoutSessions.length, 0);
    } finally {
        globalThis.fetch = origFetch;
        dbStub.restore();
    }
});

test('createCheckout converts >= 28 days automatically to $20 monthly plan', async () => {
    const dbStub = stubCompanyDb();
    const origFetch = globalThis.fetch;
    const origNodeEnv = process.env.NODE_ENV;
    const origStrict = process.env.STRICT_BILLING_CHECKOUT;
    const origId = process.env['180_CLIENT_ID'];
    const origSecret = process.env['180_CLIENT_SECRET'];
    process.env.NODE_ENV = 'test';
    delete process.env.STRICT_BILLING_CHECKOUT;
    delete process.env['180_CLIENT_ID'];
    delete process.env['180_CLIENT_SECRET'];

    try {
        const co = await SocialBillingService.createCheckout('user_1', 'test_company_1', 'u@example.com', {
            type: 'recharge',
            days: 30,
        });
        assert.equal(co.type, 'monthly');
        assert.equal(co.days, 30);
        assert.equal(co.amount, 20.0);
    } finally {
        globalThis.fetch = origFetch;
        process.env.NODE_ENV = origNodeEnv;
        if (origStrict !== undefined) process.env.STRICT_BILLING_CHECKOUT = origStrict;
        if (origId !== undefined) process.env['180_CLIENT_ID'] = origId;
        if (origSecret !== undefined) process.env['180_CLIENT_SECRET'] = origSecret;
        dbStub.restore();
    }
});
