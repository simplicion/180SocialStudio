import { Request, Response } from 'express';
import { isPublishError } from '@workspace/social-media';

function redactSensitiveMessage(raw: any): string {
    const msg = String(raw || 'Unexpected error');
    if (/incorrect api key|invalid api key|api_key|api key.*provided/i.test(msg)) {
        return 'AI provider authentication failed on server. Switch to your connected BYOK key or Local Gemma 4 in Settings.';
    }
    return msg
        .replace(/sk-[a-zA-Z0-9_*-]{8,}/g, 'sk-***')
        .replace(/AIza[0-9A-Za-z_-]{16,}/g, 'AIza***')
        .replace(/Bearer\s+[A-Za-z0-9._-]{12,}/gi, 'Bearer ***');
}

/**
 * Error responses for the social-media routes. Typed errors keep their status and code (PublishError,
 * SocialDomainError and other `{ code, statusCode }` errors with a 4xx/503 status); anything else is logged
 * server-side and answered with a generic 500 so Prisma / provider internals never reach the client.
 */
export function sendRouteError(res: Response, error: any, scope: string) {
    if (isPublishError(error)) {
        return res.status(error.httpStatus).json({ success: false, code: error.code, error: redactSensitiveMessage(error.message), platform: error.platform, details: error.details });
    }
    const status = Number(error?.statusCode);
    if (error?.code && Number.isInteger(status) && status >= 400 && status < 600 && status !== 500) {
        return res.status(status).json({ success: false, code: error.code, error: redactSensitiveMessage(error.message), ...(error.details ? { details: error.details } : {}) });
    }
    // Logged in full here; the client gets no internals (a Prisma message carries the query and the database host).
    console.error(`[social-media:${scope}] unexpected error`, error);
    return res.status(500).json({ success: false, code: 'INTERNAL', error: 'Unexpected error', message: 'Unexpected error' });
}

/** The caller's company from the verified JWT only (never a header, body or query value). */
export const companyOfUser = (req: Request): string | undefined => (req as any).user?.companyId || undefined;
