import fs from 'fs';
import path from 'path';

export interface WorkspaceSkill {
    id: string;
    name: string;
    description: string;
    compactDirective: string;
    fullGuidance: string;
    domains: string[];
    sourcePath?: string;
}

export interface SkillRetrievalQuery {
    format?: 'reel' | 'carousel' | 'static' | 'text' | 'director' | 'trend' | 'general';
    platform?: string;
    mood?: string;
    brandType?: string;
    goal?: string;
    compact?: boolean;
    maxSkills?: number;
}

const COMPACT_DIRECTIVES: Record<string, { domains: string[]; compact: string }> = {
    'skill-retrieval-and-learning': {
        domains: ['general', 'director', 'trend', 'reel', 'carousel', 'text', 'static'],
        compact: 'Retrieve active domain skills before generating; flag missing constraints cleanly instead of inventing generic filler.',
    },
    'prompt-engineering-architect': {
        domains: ['general', 'director', 'trend', 'reel', 'carousel', 'text', 'static'],
        compact: 'Follow 4-Part Command hierarchy (Role, Task, Rules, Output) & TCREI: constrain tone, length, excluded words, and schema strictly.',
    },
    'script-hooks-and-storytelling': {
        domains: ['reel', 'trend', 'director'],
        compact: 'Enforce 3-element Hook Order (Context -> Problem/Curiosity -> Solution-Tease) in <3s; use narrative tension + pattern interrupts every ~60-90s or beats.',
    },
    'script-doctor': {
        domains: ['reel', 'director'],
        compact: 'Engineer retention: remove fluff setup, tighten rhythm, place visual cut points, open loops before paywalling insight.',
    },
    'plain-script': {
        domains: ['reel', 'educational', 'calm_educational'],
        compact: 'One clear idea per beat/slide; introduce real concept first, explain straight, spoken sentences only.',
    },
    'teleprompter-polish': {
        domains: ['reel', 'voice'],
        compact: 'Polish spoken lines for on-camera reading: conversational contractions, 6-11 word speakable beats, zero unpronounceable symbols/jargon.',
    },
    'pitch': {
        domains: ['reel', 'business', 'company'],
        compact: 'Sharp problem -> why now -> differentiated proof -> concrete single ask without hype clichés.',
    },
    'design-storytelling': {
        domains: ['carousel', 'static', 'business'],
        compact: 'Structure product/brand stories around user conflict, decision rationale, and tangible before/after outcomes.',
    },
    'ai-voice-audio-mastery': {
        domains: ['reel', 'director', 'voice'],
        compact: 'Write voice-first sentences paced ~145 WPM with clear emphasis words and breathing pauses between thoughts.',
    },
    'ai-image-generation-systems': {
        domains: ['carousel', 'static', 'reel', 'visual', 'director'],
        compact: 'Build visual prompts with 7 parts: Subject, Style, Environment, Camera/Composition, Lighting, Mood, Negative Constraints (copyright-safe).',
    },
    'ai-video-and-stock-pipeline': {
        domains: ['reel', 'director', 'visual'],
        compact: 'Script-first visual layering: match each beat to specific B-roll, screen mockup, or kinetic motion cue with clean contrast and safe audio.',
    },
    '2d-animation': {
        domains: ['reel', 'director', 'visual'],
        compact: 'Match animation beats to exact spoken timing; select single cohesive route (kinetic explainer vs character).',
    },
    'mma-animation': {
        domains: ['reel', 'director', 'visual'],
        compact: 'Use punchy HTML/SVG kinetic explainer overlays & lower-thirds anchored to high-retention stats or key insights.',
    },
    'arch-diagram': {
        domains: ['carousel', 'visual', 'educational'],
        compact: 'Design clean white/high-contrast technical workflow visuals showing inputs, steps, and outcomes without clutter.',
    },
    'youtube-seo-discovery': {
        domains: ['youtube', 'reel', 'seo'],
        compact: 'YouTube title <60 chars with lead keyword + curiosity gap; align first 10s promise with title; clean keyword-rich description & focused tags.',
    },
    'carousel-storytelling': {
        domains: ['carousel'],
        compact: 'Strict carousel flow: Slide 1 hook (<=10w) -> Slide 2 reveal -> Value slides (1 idea/slide) -> Proof -> Single CTA CTA slide matching exact requested slideCount.',
    },
    'trend-angle-mining': {
        domains: ['trend', 'reel', 'carousel', 'text'],
        compact: 'Convert signals/notes into audience tension + contrarian insight + actionable payoff without fabricating facts.',
    },
    'local-slm-json-prompting': {
        domains: ['local', 'reel', 'carousel', 'director', 'trend'],
        compact: 'Anchor every output to Brand Positioning, Audience, Pillars, and strict schema keys; zero markdown wrapping.',
    },
};

function findSkillsRoot(): string | null {
    const candidates = [
        path.resolve(process.cwd(), 'skills'),
        path.resolve(__dirname, '../../../../skills'),
        path.resolve(__dirname, '../../../../../skills'),
    ];
    for (const dir of candidates) {
        if (fs.existsSync(dir) && fs.statSync(dir).isDirectory()) {
            return dir;
        }
    }
    return null;
}

function parseSkillMarkdown(skillId: string, raw: string): { name: string; description: string; body: string } {
    let name = skillId;
    let description = COMPACT_DIRECTIVES[skillId]?.compact || '';
    let body = raw.trim();

    if (raw.startsWith('---')) {
        const endIdx = raw.indexOf('\n---', 3);
        if (endIdx > 0) {
            const frontmatter = raw.slice(3, endIdx);
            body = raw.slice(endIdx + 4).trim();
            const nameMatch = frontmatter.match(/^name:\s*(.+)$/m);
            if (nameMatch) name = nameMatch[1].trim().replace(/^['"]|['"]$/g, '');
            const descLine = frontmatter.match(/^description:\s*(>-|[|])?\s*([\s\S]*?)(?=^\w+:|\s*$)/m);
            if (descLine && descLine[2]) {
                description = descLine[2].replace(/\r?\n\s*/g, ' ').trim();
            }
        }
    }
    return { name, description, body };
}

class SkillRegistryService {
    private cache: Map<string, WorkspaceSkill> | null = null;

    loadAll(forceReload = false): WorkspaceSkill[] {
        if (this.cache && !forceReload) {
            return Array.from(this.cache.values());
        }
        const map = new Map<string, WorkspaceSkill>();

        // Seed embedded baselines first so packaged runtime never lacks skills
        for (const [id, meta] of Object.entries(COMPACT_DIRECTIVES)) {
            map.set(id, {
                id,
                name: id,
                description: meta.compact,
                compactDirective: meta.compact,
                fullGuidance: meta.compact,
                domains: meta.domains,
            });
        }

        const root = findSkillsRoot();
        if (root) {
            const entries = fs.readdirSync(root, { withFileTypes: true });
            for (const entry of entries) {
                if (!entry.isDirectory()) continue;
                const skillMd = path.join(root, entry.name, 'SKILL.md');
                if (!fs.existsSync(skillMd)) continue;
                try {
                    const raw = fs.readFileSync(skillMd, 'utf8');
                    const parsed = parseSkillMarkdown(entry.name, raw);
                    const meta = COMPACT_DIRECTIVES[entry.name];
                    map.set(entry.name, {
                        id: entry.name,
                        name: parsed.name,
                        description: parsed.description || meta?.compact || '',
                        compactDirective: meta?.compact || parsed.description || parsed.body.slice(0, 260),
                        fullGuidance: parsed.body.slice(0, 1800),
                        domains: meta?.domains || ['general'],
                        sourcePath: skillMd,
                    });
                } catch {
                    // Preserve baseline entry on read error
                }
            }
        }

        this.cache = map;
        return Array.from(map.values());
    }

    list(): WorkspaceSkill[] {
        return this.loadAll();
    }

    getById(id: string): WorkspaceSkill | undefined {
        this.loadAll();
        return this.cache?.get(id);
    }

    retrieveSkillsForTask(query: SkillRetrievalQuery): WorkspaceSkill[] {
        const all = this.loadAll();
        const scored: Array<{ skill: WorkspaceSkill; score: number }> = [];
        const plat = (query.platform || '').toLowerCase();
        const mood = (query.mood || '').toLowerCase();
        const goal = (query.goal || '').toLowerCase();
        const brandType = (query.brandType || '').toLowerCase();

        for (const s of all) {
            let score = 0;
            if (query.format && s.domains.includes(query.format)) score += 5;
            if (plat && s.domains.includes(plat)) score += 5;
            if (mood && s.domains.includes(mood)) score += 3;
            if (brandType && s.domains.includes(brandType)) score += 2;
            if (s.id === 'prompt-engineering-architect') score += 2;
            if (query.format === 'reel') {
                if (s.id === 'script-hooks-and-storytelling' || s.id === 'teleprompter-polish' || s.id === 'script-doctor') score += 4;
                if (goal.includes('educat') && s.id === 'plain-script') score += 3;
                if ((goal.includes('sales') || goal.includes('lead') || brandType === 'company') && s.id === 'pitch') score += 3;
            }
            if (query.format === 'carousel' && s.id === 'carousel-storytelling') score += 6;
            if (query.format === 'trend' && s.id === 'trend-angle-mining') score += 6;
            if (query.compact && s.id === 'local-slm-json-prompting') score += 5;
            if (plat === 'youtube' && s.id === 'youtube-seo-discovery') score += 6;

            if (score > 0) scored.push({ skill: s, score });
        }

        scored.sort((a, b) => b.score - a.score);
        const cap = query.maxSkills ?? (query.compact ? 4 : 6);
        return scored.slice(0, cap).map((x) => x.skill);
    }

    buildSkillDirectives(query: SkillRetrievalQuery): { skillIds: string[]; promptBlock: string } {
        const picked = this.retrieveSkillsForTask(query);
        const lines = [
            'ACTIVE WORKSPACE SKILLS (Follow strictly):',
            ...picked.map((s) => `- [${s.id}] ${s.compactDirective}`),
        ];
        return {
            skillIds: picked.map((s) => s.id),
            promptBlock: lines.join('\n'),
        };
    }
}

export const skillRegistry = new SkillRegistryService();
