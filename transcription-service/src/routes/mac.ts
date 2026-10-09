import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import type { RateLimiter } from '../security/rateLimit.js';
import { MacAuthError, type MacAuthService } from '../security/mac/macAuth.js';

/**
 * Mac access endpoints (docs/m4.0-mac-voice-security.md §5). Registered only when
 * `MAC_VOICE_ENABLED=true`. Both are reachable before a Mac holds an enrolled key, so each sits behind
 * the same per-IP limiters as the App Attest endpoints (hardening A3).
 */

const registerSchema = z.object({
  signedAppTransaction: z.string().min(1).max(16_384),
  publicKey: z.string().min(1).max(512),
  challenge: z.string().min(1).max(64),
  signature: z.string().min(1).max(200),
});

const unenrollSchema = z.object({
  keyId: z.string().min(1).max(64),
  challenge: z.string().min(1).max(64),
  signature: z.string().min(1).max(200),
});

interface MacRouteDeps {
  macAuth: MacAuthService;
  challengeLimiter: RateLimiter;
  registerLimiter: RateLimiter;
}

export async function macRoutes(app: FastifyInstance, deps: MacRouteDeps): Promise<void> {
  const { macAuth, challengeLimiter, registerLimiter } = deps;

  const fail = (err: unknown, reply: import('fastify').FastifyReply, log: import('fastify').FastifyBaseLogger) => {
    if (err instanceof MacAuthError) {
      // Metadata only: our own reason text. The support code is returned to the client (it is the
      // user's own way to ask for help) and never logged.
      log.warn({ status: err.status, reason: err.reason }, 'mac access rejected');
      return reply
        .code(err.status)
        .send({ error: err.code, ...(err.supportCode ? { supportCode: err.supportCode } : {}) });
    }
    throw err;
  };

  app.post('/v1/mac/challenge', async (req, reply) => {
    if (!challengeLimiter.take(req.clientIpKey)) return reply.code(429).send({ error: 'rate_limited' });
    try {
      return macAuth.issueChallenge();
    } catch (err) {
      return fail(err, reply, req.log);
    }
  });

  app.post('/v1/mac/register', async (req, reply) => {
    if (!registerLimiter.take(req.clientIpKey)) return reply.code(429).send({ error: 'rate_limited' });
    const parsed = registerSchema.safeParse(req.body);
    if (!parsed.success) return reply.code(400).send({ error: 'invalid_request' });
    try {
      return await macAuth.register(parsed.data);
    } catch (err) {
      return fail(err, reply, req.log);
    }
  });

  app.post('/v1/mac/unenroll', async (req, reply) => {
    if (!registerLimiter.take(req.clientIpKey)) return reply.code(429).send({ error: 'rate_limited' });
    const parsed = unenrollSchema.safeParse(req.body);
    if (!parsed.success) return reply.code(400).send({ error: 'invalid_request' });
    try {
      macAuth.unenroll(parsed.data);
      return reply.code(204).send();
    } catch (err) {
      return fail(err, reply, req.log);
    }
  });
}
