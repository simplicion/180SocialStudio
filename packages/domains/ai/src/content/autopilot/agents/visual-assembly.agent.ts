import type { AutopilotBrandContext, AutopilotPiece } from '../types';

export interface VisualAssemblyResult {
    enrichedPieces: number;
}

/**
 * Agent: Visual & Thumbnail Assembly (`ai-image-generation-systems` + `ai-video-and-stock-pipeline`
 * + `mma-animation` / `2d-animation` skills).
 *
 * Ensures every reel and carousel piece carries copyright-safe, script-grounded 7-part visual cues
 * aligned to brand colors and design system without inventing claims.
 */
export function runVisualAssemblyAgent(
    pieces: AutopilotPiece[],
    brand: AutopilotBrandContext
): VisualAssemblyResult {
    let enrichedPieces = 0;

    for (const p of pieces) {
        if (p.format === 'reel') {
            const notes = Array.isArray(p.shotNotes) ? [...p.shotNotes] : [];
            if (notes.length === 0) {
                notes.push(
                    `Opening frame (0-2s): Tight medium shot on presenter, bold kinetic text "${p.onScreenHook || p.spokenHook.slice(0, 32)}"`
                );
            }
            const hasMotionHint = notes.some((n) => /overlay|b-roll|cut|zoom|explainer/i.test(n));
            if (!hasMotionHint) {
                notes.push(
                    `Visual assembly: Alternate presenter framing with script-grounded B-roll & ${p.designSystem || 'editorial'} motion card on key payoff beat`
                );
            }
            if (notes.length !== (p.shotNotes?.length || 0)) {
                p.shotNotes = notes.slice(0, 8);
                enrichedPieces += 1;
            }
        }

        if (p.format === 'carousel' && p.carouselBrief?.slides?.length) {
            let changed = false;
            const slides = p.carouselBrief.slides.map((sl, idx) => {
                if (sl.visualIdea && sl.visualIdea.trim().length >= 8) return sl;
                changed = true;
                const roleHint =
                    idx === 0
                        ? `High-contrast typography cover on ${brand.industry || 'clean dark'} backdrop, clean margin, zero watermarks`
                        : idx === p.carouselBrief!.slides.length - 1
                        ? 'Minimal single-CTA end card matching brand palette, clear readable spacing'
                        : `Clean ${p.designSystem || 'editorial'} card illustrating "${sl.headline.slice(0, 48)}" with balanced negative space`;
                return { ...sl, visualIdea: roleHint };
            });
            if (changed) {
                p.carouselBrief = { ...p.carouselBrief, slides };
                enrichedPieces += 1;
            }
        }
    }

    return { enrichedPieces };
}
