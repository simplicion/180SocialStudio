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
    { name: 'HyperFrames Motion Graphics & Planner Simulation', cmd: 'npx tsx packages/video-engine-runtime/src/tests/hyperframes.test.ts' },
    { name: 'Auth, Billing & Files Security Simulation', cmd: 'npx tsx --test --test-force-exit apps/backend/src/security/security-and-endpoints.test.ts' },
    { name: '180 Pay Billing & Monthly Conversion Simulation', cmd: 'npx tsx --test apps/backend/src/api/v1/social-media/billing/social-billing.test.ts' },
    { name: 'Desktop Device Registry & Push Simulation', cmd: 'npx tsx --test apps/backend/src/api/v1/desktop/desktop-device.test.ts' },
    { name: 'Tenant Isolation & Route Auth Simulation', cmd: 'npx tsx --test --test-force-exit apps/backend/src/api/v1/social-media/tenant-routes.test.ts' },
    { name: 'AI Director Engine & Fallback Simulation', cmd: 'npx tsx packages/domains/ai/tests/video-director.test.ts' },
    { name: 'Workspace Skills Registry, 90d & Agent Checks', cmd: 'npx tsx --test packages/domains/ai/tests/skill-registry.test.ts' },
    { name: 'Trend Lab & Autopilot Domain Simulation', cmd: 'npx tsx --test --test-force-exit apps/backend/src/api/v1/social-media/trend-lab/trend-lab.test.ts apps/backend/src/api/v1/social-media/autopilot/autopilot.test.ts' },
];

if (!skipFlutter) {
    suites.push({
        name: 'Flutter Analyze & Full Mobile Suite (BYOK, Gemma 4, 1-30d Slider, UI)',
        cmd: 'flutter test',
        cwd: `${rootDir}/apps/frontend`,
    });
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
        { name: 'Auth /me requires token (401)', url: `${apiBase}/api/auth/me`, expect: [401] },
        { name: 'Billing /status requires token (401)', url: `${apiBase}/api/v1/social-media/billing/status`, expect: [401] },
        { name: '/api/billing requires token (401)', url: `${apiBase}/api/billing`, expect: [401] },
        { name: 'Projects guarded (401)', url: `${apiBase}/api/v1/social-media/projects`, expect: [401] },
        { name: 'AI Director guarded (401)', url: `${apiBase}/api/v1/media-editor/ai-direct`, method: 'POST', expect: [401] },
        { name: 'Upload-direct blocks unsigned PUT (401)', url: `${apiBase}/api/files/upload-direct?key=probe.txt`, method: 'PUT', expect: [401] },
        { name: 'Desktop devices guarded (401)', url: `${apiBase}/api/desktop/devices`, expect: [401] },
        { name: '180workspace.com Website Live', url: 'https://180workspace.com', expect: [200, 301, 302, 307, 308] },
        { name: 'docs.180workspace.com Docs Live', url: 'https://docs.180workspace.com', expect: [200, 301, 302, 307, 308] },
    ];

    let liveFailed = 0;
    for (const c of checks) {
        try {
            const res = await fetch(c.url, { method: c.method || 'GET', redirect: 'manual' });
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
