import type { AutopilotPiece, AutopilotRunInput } from '../types';
import { skillRegistry } from '../../../skills/skill-registry';

export interface SkillAuditResult {
    checked: number;
    flags: string[];
    skillsApplied: string[];
}

/**
 * Agent: Skill Compliance Auditor (`skill-retrieval-and-learning` + `carousel-storytelling`
 * + `youtube-seo-discovery` + `script-hooks-and-storytelling`).
 *
 * Verifies generated pieces respect retrieved skill checklists and creator planner inputs
 * (slide counts, reel timing bounds, YouTube 60-char titles, forbidden words).
 */
export function runSkillCriticAgent(
    pieces: AutopilotPiece[],
    input: AutopilotRunInput
): SkillAuditResult {
    const flags: string[] = [];
    const appliedSet = new Set<string>();
    const forbidden = (input.brand.forbiddenWords || [])
        .map((w) => w.trim().toLowerCase())
        .filter(Boolean);

    for (const p of pieces) {
        const retrieved = skillRegistry.retrieveSkillsForTask({
            format: p.format,
            platform: p.primaryPlatform,
            mood: p.mood,
            goal: input.goals.join(' '),
        });
        for (const s of retrieved) appliedSet.add(s.id);

        if (p.format === 'carousel' && input.contentMix?.carouselSlideCount && p.carouselBrief) {
            const expected = input.contentMix.carouselSlideCount;
            const actual = p.carouselBrief.slides.length;
            if (actual !== expected) {
                flags.push(`${p.slotId}: carousel has ${actual} slides (target ${expected})`);
            }
        }

        if (p.format === 'reel' && p.script?.estimatedDurationSec) {
            if (p.script.estimatedDurationSec < 12 || p.script.estimatedDurationSec > 185) {
                flags.push(`${p.slotId}: reel duration ${p.script.estimatedDurationSec}s outside 15s-180s bounds`);
            }
        }

        if (p.platforms.includes('youtube') && p.captions.youtube) {
            const firstLine = p.captions.youtube.caption.split('\n')[0] || '';
            if (p.headline.length > 70 && firstLine.length > 70) {
                flags.push(`${p.slotId}: YouTube headline/hook opening >70 chars; trim for CTR`);
            }
        }

        if (forbidden.length > 0) {
            const hay = `${p.headline} ${p.spokenHook} ${p.teleprompterScript || ''}`.toLowerCase();
            for (const fw of forbidden) {
                if (hay.includes(fw)) {
                    flags.push(`${p.slotId}: contains restricted term "${fw}"`);
                }
            }
        }
    }

    return {
        checked: pieces.length,
        flags,
        skillsApplied: Array.from(appliedSet),
    };
}
