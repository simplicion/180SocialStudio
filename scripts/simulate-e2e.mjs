import { execSync } from 'child_process';

const args = new Set(process.argv.slice(2));
const skipFlutter = args.has('--skip-flutter');
const runLive = args.has('--live');

const rootDir = process.cwd();

console.log('================================================================');
console.log('🛡️  180 SOCIAL STUDIO — FULL HANDOVER SIMULATION & VERIFICATION');
console.log('================================================================\n');

const suites = [
    { name: 'Video Contracts Typecheck', cmd: 'pnpm --filter @workspace/video-contracts typecheck' },
    { name: 'Video Engine Runtime Build', cmd: 'pnpm --filter @workspace/video-engine-runtime build' },
    {
        name: 'Auth, CORS, Billing & Multi-Tenant Security Simulation',
        cmd: 'npx tsx --test --test-force-exit apps/backend/src/security/security-and-endpoints.test.ts apps/backend/src/api/v1/social-media/billing/social-billing.test.ts',
    },
    {
        name: 'All Backend API Route & Service Suites (Desktop, Media Editor, Trend Lab, Autopilot, Creative, Projects)',
        cmd: 'npx tsx --test --test-force-exit apps/backend/src/api/v1/desktop/*.test.ts apps/backend/src/api/v1/media-editor/*.test.ts apps/backend/src/api/v1/media-editor/tests/*.test.ts apps/backend/src/api/v1/social-media/tenant-routes.test.ts apps/backend/src/api/v1/social-media/autopilot/*.test.ts apps/backend/src/api/v1/social-media/calendar-pieces/*.test.ts apps/backend/src/api/v1/social-media/creative/*.test.ts apps/backend/src/api/v1/social-media/projects/*.test.ts apps/backend/src/api/v1/social-media/trend-lab/*.test.ts',
    },
    {
        name: 'Video Contracts Suite (188 tests)',
        cmd: 'npx tsx --test --test-force-exit packages/video-contracts/tests/*.test.ts',
    },
    {
        name: 'Domains AI Full Suite (Skill Registry, Director, Trend Research, Autopilot, Credit Meter)',
        cmd: 'npx tsx --test --test-force-exit packages/domains/ai/tests/*.test.ts',
    },
    {
        name: 'Video Engine Runtime Full Suite (HyperFrames, EditIR, Critic, SSRF, Concurrency)',
        cmd: 'npx tsx --test --test-force-exit packages/video-engine-runtime/src/tests/*.test.ts',
    },
    {
        name: 'Social Media Core Domain Suites (Planner, Radar, Creative, Tenant Isolation, Platform Services)',
        cmd: 'npx tsx --test --test-force-exit packages/domains/social-media/test/business-planner-readiness.test.ts packages/domains/social-media/test/check-my-content.test.ts packages/domains/social-media/test/creative.test.ts packages/domains/social-media/test/engagement.test.ts packages/domains/social-media/test/manager.test.ts packages/domains/social-media/test/platform-metrics-radar.test.ts packages/domains/social-media/test/platform-team.test.ts packages/domains/social-media/test/social-os.test.ts packages/domains/social-media/test/studio-library.test.ts packages/domains/social-media/test/tenant-isolation.test.ts packages/domains/social-media/test/thumbnail.test.ts',
    },
];

if (!skipFlutter) {
    suites.push(
        {
            name: 'Flutter Static Analysis (zero errors/warnings)',
            cmd: 'flutter analyze --no-fatal-infos',
            cwd: `${rootDir}/apps/frontend`,
        },
        {
            name: 'Flutter Mobile Full Suite (BYOK, Gemma 4, 1-30d Slider, UI)',
            cmd: 'flutter test',
            cwd: `${rootDir}/apps/frontend`,
        },
        {
            name: 'Android Kotlin Native Unit Tests',
            cmd: process.platform === 'win32' ? '.\\gradlew.bat :app:testDebugUnitTest' : './gradlew :app:testDebugUnitTest',
            cwd: `${rootDir}/apps/frontend/android`,
        }
    );
}

let passed = 0;
let failed = 0;

for (const s of suites) {
    console.log(`▶ Running: ${s.name}...`);
    try {
        execSync(s.cmd, { cwd: s.cwd || rootDir, stdio: 'inherit' });
        console.log(`✅ [PASS] ${s.name}\n`);
        passed++;
    } catch {
        console.error(`❌ [FAIL] ${s.name}\n`);
        failed++;
    }
}

async function runLiveProbes() {
    console.log('================================================================');
    console.log('🌐 LIVE PRODUCTION ENDPOINT VERIFICATION');
    console.log('================================================================');
    const apiBase = (process.env.LIVE_API_URL || 'https://api.180workspace.com').replace(/\/+$/, '');
    const checks = [
        { name: 'API Health (HTTPS)', url: `${apiBase}/health`, expect: [200] },
        { name: 'Billing Plans (Public)', url: `${apiBase}/api/v1/social-media/billing/plans`, expect: [200] },
        { name: 'Auth /login blocks passwordless request in prod (400)', url: `${apiBase}/api/auth/login`, method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ email: 'probe@example.com' }), expect: [400] },
        { name: 'Auth /google rejects forged idToken (401)', url: `${apiBase}/api/auth/google`, method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ idToken: 'forged_token_probe' }), expect: [401] },
        { name: 'Auth /me requires token (401)', url: `${apiBase}/api/auth/me`, expect: [401] },
        { name: 'Billing /status requires token (401)', url: `${apiBase}/api/v1/social-media/billing/status`, expect: [401] },
        { name: 'Billing /activate requires token (401)', url: `${apiBase}/api/v1/social-media/billing/activate`, method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ type: 'monthly' }), expect: [401] },
        { name: '/api/billing requires token (401)', url: `${apiBase}/api/billing`, expect: [401] },
        { name: 'Projects guarded (401)', url: `${apiBase}/api/v1/social-media/projects`, expect: [401] },
        { name: 'AI Director guarded (401)', url: `${apiBase}/api/v1/media-editor/ai-direct`, method: 'POST', expect: [401] },
        { name: 'Upload-direct blocks unsigned PUT (401)', url: `${apiBase}/api/files/upload-direct?key=probe.txt`, method: 'PUT', expect: [401] },
        { name: 'Desktop devices guarded (401)', url: `${apiBase}/api/desktop/devices`, expect: [401] },
        { name: '180workspace.com Website Live', url: 'https://180workspace.com', expect: [200, 301, 302, 307, 308] },
        { name: 'docs.180workspace.com Docs Live', url: 'https://docs.180workspace.com', expect: [200, 301, 302, 307, 308] },
        { name: 'Gemma 4 E2B R2 Range Weight Reachable (200)', url: 'https://pub-73622b8ffeaa436d83a676e27d5739a6.r2.dev/models/litertlm/gemma-4-E2B-it.litertlm', method: 'HEAD', expect: [200] },
        { name: 'Gemma 4 E4B R2 Range Weight Reachable (200)', url: 'https://pub-73622b8ffeaa436d83a676e27d5739a6.r2.dev/models/litertlm/gemma-4-E4B-it.litertlm', method: 'HEAD', expect: [200] },
    ];

    let liveFailed = 0;
    for (const c of checks) {
        try {
            const res = await fetch(c.url, {
                method: c.method || 'GET',
                headers: c.headers,
                body: c.body,
                redirect: 'manual',
            });
            if (c.expect.includes(res.status)) {
                console.log(`✅ [${res.status}] ${c.name}`);
            } else {
                console.error(`❌ [${res.status}] ${c.name} (expected ${c.expect.join('/')})`);
                liveFailed++;
            }
        } catch (err) {
            console.error(`❌ [ERR] ${c.name}: ${err?.message || err}`);
            liveFailed++;
        }
    }
    return liveFailed;
}

(async () => {
    let liveFailed = 0;
    if (runLive) {
        liveFailed = await runLiveProbes();
    }
    console.log('\n================================================================');
    console.log(`📊 SUMMARY: ${passed} suites passed, ${failed} failed` + (runLive ? `, ${liveFailed} live checks failed` : ''));
    console.log('================================================================');
    if (failed > 0 || liveFailed > 0) process.exit(1);
})();
