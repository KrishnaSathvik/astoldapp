import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import {
  AttestationError,
  ChallengeCapacityError,
  type AttestationVerifier,
} from '../security/attestation.js';
import type { RateLimiter } from '../security/rateLimit.js';

const registerSchema = z.object({
  keyId: z.string().min(1),
  attestationBase64: z.string().min(1),
  challenge: z.string().min(1),
});

interface AppAttestDeps {
  verifier: AttestationVerifier;
  challengeLimiter: RateLimiter;
  registerLimiter: RateLimiter;
}

/**
 * Both endpoints are reachable before a client holds an attested key, so neither can lean on the
 * identity limiter. Each gets its own per-IP ceiling (hardening A3): the challenge endpoint because
 * every call allocates server memory, register because every call runs the attestation chain check.
 * A 429 here carries the same `rate_limited` code the transcription route uses.
 */
export async function appAttestRoutes(app: FastifyInstance, deps: AppAttestDeps): Promise<void> {
  const { verifier, challengeLimiter, registerLimiter } = deps;

  app.post('/v1/app-attest/challenge', async (req, reply) => {
    if (!challengeLimiter.take(req.clientIpKey)) {
      return reply.code(429).send({ error: 'rate_limited' });
    }
    try {
      return verifier.issueChallenge();
    } catch (err) {
      if (err instanceof ChallengeCapacityError) {
        // Metadata only — nothing about the caller is worth recording here.
        req.log.warn({ status: 503, reason: 'challenge_capacity' }, 'challenge store full');
        return reply.code(503).send({ error: 'challenge_capacity' });
      }
      throw err;
    }
  });

  app.post('/v1/app-attest/register', async (req, reply) => {
    if (!registerLimiter.take(req.clientIpKey)) {
      return reply.code(429).send({ error: 'rate_limited' });
    }
    const parsed = registerSchema.safeParse(req.body);
    if (!parsed.success) return reply.code(400).send({ error: 'invalid_request' });
    try {
      return await verifier.register(parsed.data);
    } catch (err) {
      if (err instanceof AttestationError) {
        return reply.code(401).send({ error: 'attestation_failed' });
      }
      throw err;
    }
  });
}
