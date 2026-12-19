import test from 'node:test';
import assert from 'node:assert/strict';
import { skillRegistry } from '../src/skills/skill-registry';
import { runTeleprompterPolishAgent } from '../src/content/autopilot/agents/teleprompter-polish.agent';
import { runVisualAssemblyAgent } from '../src/content/autopilot/agents/visual-assembly.agent';
import { runSkillCriticAgent } from '../src/content/autopilot/agents/skill-critic.agent';
import { sanitizeProviderErrorMessage } from '../src/content/autopilot/llm';
import { validateRunInput } from '../src/content/autopilot/pipeline';
import type { AutopilotBrandContext, AutopilotPiece, AutopilotRunInput } from '../src/content/autopilot/types';

function makeBrand(): AutopilotBrandContext {
    return {
        brandName: '180 Studio',
        industry: 'Creator Tech',
        positioning: 'We help founders turn raw clips into daily high-retention short videos.',
        tone: 'Direct, punchy',
        audience: 'Founders and creators',
        forbiddenWords: ['synergy', 'guru'],
        defaultHashtags: ['#creatorworkflow'],
        standardCtas: ['Comment STUDIO'],
        promptContext: 'Brand: 180 Studio',
    };
}

function makePiece(overrides: Partial<AutopilotPiece> = {}): AutopilotPiece {
    return {
        slotId: 'slot-1',
        day: 1,
        date: '2026-12-20',
        weekNumber: 1,
        platforms: ['instagram', 'youtube'],
        primaryPlatform: 'instagram',
        format: 'reel',
        pillar: 'Editing Systems',
        topic: 'Cut dead air automatically',
        angle: 'Why 80% of viewers drop in the first 3 seconds',
        headline: 'Fix your retention drop-off',
        hookType: 'contrarian',
        spokenHook: 'Stop losing viewers in #seconds — fix this [pause] now',
        onScreenHook: 'Fix 3-second drop',
        script: {
            hook: 'Stop losing viewers in #seconds — fix this now',
            body: [
                { beat: 'Most creators waste the first 4 seconds clearing their throat [pause].' },
                { beat: 'Remove silences longer than half a second so your pacing feels twice as fast.' },
            ],
            retentionLoop: 'And that brings us right back to frame one.',
            cta: 'Save this workflow #editing',
            estimatedDurationSec: 25,
        },
        shotNotes: [],
        captions: {
            instagram: {
                caption: 'Save this 3-step retention workflow.',
                cta: 'Comment GUIDE',
                hashtags: ['#editing'],
                postingTime: '18:00',
            },
        },
        timezone: 'UTC',
        sources: [],
        critic: { verdict: 'ok', issues: [] },
        status: 'ready',
        ...overrides,
    };
}

test('skillRegistry discovers all 18 workspace skills and builds targeted directives', () => {
    const all = skillRegistry.list();
    assert.ok(all.length >= 18, `expected >= 18 skills, got ${all.length}`);

    const ids = new Set(all.map((s) => s.id));
    for (const required of [
        'carousel-storytelling',
        'trend-angle-mining',
        'local-slm-json-prompting',
        'script-hooks-and-storytelling',
        'teleprompter-polish',
        'prompt-engineering-architect',
        'youtube-seo-discovery',
    ]) {
        assert.ok(ids.has(required), `missing required skill ${required}`);
    }

    const hookDir = skillRegistry.buildSkillDirectives({ format: 'reel', compact: true });
    assert.match(hookDir.promptBlock, /ACTIVE WORKSPACE SKILLS/i);
    assert.ok(hookDir.skillIds.includes('script-hooks-and-storytelling'));

    const carouselDir = skillRegistry.buildSkillDirectives({ format: 'carousel', platform: 'instagram' });
    assert.ok(carouselDir.skillIds.includes('carousel-storytelling'));
    assert.match(carouselDir.promptBlock, /carousel-storytelling/i);
});

test('validateRunInput allows 1 to 90 days including 7, 14, 30, 60, 90', () => {
    const brand = makeBrand();
    for (const days of [1, 7, 14, 30, 60, 90]) {
        assert.doesNotThrow(() =>
            validateRunInput({
                days,
                startDate: '2026-12-20',
                timezone: 'UTC',
                platforms: ['instagram', 'youtube'],
                goals: ['Grow followers'],
                brand,
                contentMix: { dailyReels: 1, dailyCarousels: 1, carouselSlideCount: 5 },
            })
        );
    }
    assert.throws(() =>
        validateRunInput({
            days: 0,
            startDate: '2026-12-20',
            timezone: 'UTC',
            platforms: ['instagram'],
            goals: ['Grow'],
            brand,
        })
    );
    assert.throws(() =>
        validateRunInput({
            days: 91,
            startDate: '2026-12-20',
            timezone: 'UTC',
            platforms: ['instagram'],
            goals: ['Grow'],
            brand,
        })
    );
});

test('sanitizeProviderErrorMessage redacts sk-proj secrets and explains 401/402/429 cleanly', () => {
    const raw401 = 'Incorrect API key provided: sk-proj-abc1234567890xyzABCDEFDi0A. You can find your API key at https://platform.openai.com/account/api-keys.';
    const clean401 = sanitizeProviderErrorMessage(new Error(raw401), 'openai');
    assert.doesNotMatch(clean401, /sk-proj/);
    assert.doesNotMatch(clean401, /platform\.openai\.com/);
    assert.match(clean401, /authentication failed/i);

    const clean429 = sanitizeProviderErrorMessage(new Error('HTTP 429 rate_limit reached'), 'groq');
    assert.match(clean429, /rate limit/i);

    const cleanGeneric = sanitizeProviderErrorMessage(new Error('Bearer secret_tok_999 failed at AIzaSy1234567890123456'), 'gemini');
    assert.doesNotMatch(cleanGeneric, /secret_tok_999/);
    assert.doesNotMatch(cleanGeneric, /AIzaSy/);
});

test('teleprompter, visual assembly, and skill critic agents polish and validate pieces', () => {
    const brand = makeBrand();
    const reel = makePiece();
    const carousel = makePiece({
        slotId: 'slot-2',
        format: 'carousel',
        carouselBrief: {
            coverHeadline: '5 Editing Mistakes',
            slides: [
                { slideNumber: 1, headline: 'Slide 1', body: 'Cut silences.', visualIdea: '' },
                { slideNumber: 2, headline: 'Slide 2', body: 'Keep pacing tight.', visualIdea: '' },
                { slideNumber: 3, headline: 'Slide 3', body: 'Save for later.', visualIdea: '' },
            ],
            ctaSlide: 'Save this carousel',
        },
    });

    const polish = runTeleprompterPolishAgent([reel]);
    assert.ok(polish.polishedPieces >= 1);
    assert.doesNotMatch(reel.spokenHook, /#seconds|\[pause\]/);

    const visual = runVisualAssemblyAgent([reel, carousel], brand);
    assert.equal(visual.enrichedPieces, 2);
    assert.ok((reel.shotNotes?.length || 0) >= 2);
    assert.ok(carousel.carouselBrief!.slides.every((s) => s.visualIdea.length >= 8));

    const input: AutopilotRunInput = {
        days: 7,
        startDate: '2026-12-20',
        timezone: 'UTC',
        platforms: ['instagram', 'youtube'],
        goals: ['Audience growth'],
        brand,
        contentMix: { dailyReels: 1, dailyCarousels: 1, carouselSlideCount: 5 },
    };
    const audit = runSkillCriticAgent([reel, carousel], input);
    assert.equal(audit.checked, 2);
    assert.ok(audit.skillsApplied.length >= 1);
    assert.ok(audit.flags.some((f) => f.includes('3 slides (target 5)')));
});
