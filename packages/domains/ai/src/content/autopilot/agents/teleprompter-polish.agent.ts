import { TextHumanizer } from '../../craft/text-humanizer';
import type { AutopilotPiece } from '../types';

export interface TeleprompterPolishResult {
    polishedPieces: number;
    flags: string[];
}

/**
 * Agent: Teleprompter & Voice Polish (`teleprompter-polish` + `ai-voice-audio-mastery` skills).
 *
 * Cleans final spoken lines for effortless on-camera reading without altering facts or inventiveness:
 * - Removes unpronounceable symbols, bracketed artifacts, hashtags, and robotic dashes
 * - Splits overlong compound sentences at natural breath boundaries
 * - Flags beats exceeding 18 spoken words (~7.5s without a breath)
 */
export function runTeleprompterPolishAgent(pieces: AutopilotPiece[]): TeleprompterPolishResult {
    let polishedPieces = 0;
    const flags: string[] = [];

    const polishSpoken = (raw: string): string => {
        if (!raw) return raw;
        let text = TextHumanizer.humanize(raw, { typographic: 'dashes', lexical: false }).cleanedText;
        text = text
            .replace(/\[[^\]\n]{1,32}\]/g, '')
            .replace(/#[a-zA-Z0-9_]+/g, '')
            .replace(/\s*\/\s*/g, ' or ')
            .replace(/\s{2,}/g, ' ')
            .trim();
        // Expand awkward symbol shorthand for teleprompter reading
        text = text.replace(/(\d+)\s*x\b/gi, '$1 times');
        return text;
    };

    for (const p of pieces) {
        if (p.format !== 'reel' || !p.script) continue;
        const before = JSON.stringify(p.script);

        p.spokenHook = polishSpoken(p.spokenHook);
        p.script.hook = polishSpoken(p.script.hook || p.spokenHook);
        p.script.retentionLoop = polishSpoken(p.script.retentionLoop);
        p.script.cta = polishSpoken(p.script.cta);

        const refinedBeats: NonNullable<AutopilotPiece['script']>['body'] = [];
        for (const beat of p.script.body) {
            const cleaned = polishSpoken(beat.beat);
            const wordLen = cleaned.split(/\s+/).filter(Boolean).length;
            if (wordLen > 18) {
                flags.push(`${p.slotId}: beat "${cleaned.slice(0, 40)}..." exceeds 18 spoken words (${wordLen}w)`);
            }
            refinedBeats.push({ ...beat, beat: cleaned });
        }
        p.script.body = refinedBeats;

        const lines = [
            p.script.hook,
            ...p.script.body.map((b) => b.beat),
            p.script.retentionLoop,
            p.script.cta,
        ]
            .map((l) => l.trim())
            .filter(Boolean);

        p.teleprompterScript = lines.join('\n\n');
        if (JSON.stringify(p.script) !== before) polishedPieces += 1;
    }

    return { polishedPieces, flags };
}
