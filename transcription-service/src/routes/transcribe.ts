import { randomUUID } from 'node:crypto';
import type { FastifyInstance } from 'fastify';
import { ALLOWED_AUDIO_MIME, type Config } from '../config.js';
import { audioDurationSeconds, UnreadableAudioError } from '../media/audioDuration.js';
import { AttestationError, type AttestationVerifier } from '../security/attestation.js';
import type { RateLimiter } from '../security/rateLimit.js';
import type { DailyVoiceBudget, Day } from '../security/dailyBudget.js';
import type { Period, VoiceUsageStore } from '../security/voiceUsage.js';
import {
  MacAuthError,
  macQuotaIdentity,
  type MacAuthService,
  type MacPreflight,
} from '../security/mac/macAuth.js';
import {
  EmptyTranscriptError,
  type TranscriptionProvider,
} from '../services/transcription.js';

interface TranscribeDeps {
  config: Config;
  provider: TranscriptionProvider;
  verifier: AttestationVerifier;
  limiter: RateLimiter;
  transcribeIpLimiter: RateLimiter;
  usage: VoiceUsageStore;
  dailyBudget: DailyVoiceBudget;
  /** Present only when `MAC_VOICE_ENABLED=true` (docs/m4.0-mac-voice-security.md §5). */
  macAuth?: MacAuthService | undefined;
  /** The Mac sub-budget beneath the global one. Present whenever `macAuth` is. */
  macDailyBudget?: DailyVoiceBudget | undefined;
}

export async function transcribeRoutes(
  app: FastifyInstance,
  deps: TranscribeDeps,
): Promise<void> {
  const { config, provider, verifier, limiter, transcribeIpLimiter, usage, dailyBudget, macAuth, macDailyBudget } =
    deps;

  app.post('/v1/transcriptions', async (req, reply) => {
    const requestId =
      (req.headers['x-request-id'] as string | undefined)?.slice(0, 64) ?? randomUUID();

    // 1) Who is asking. iPhone: App Attest. Mac: account-bound proof of possession (M4.2), whose
    //    key and one-time challenge are checked here, *before* the body is read; the signature over
    //    the audio is checked once the audio exists (step 5b). A request presenting both kinds of
    //    credential is refused outright rather than having one silently chosen for it.
    const hasMacProof = req.headers['x-mac-key-id'] !== undefined;
    const hasAttestProof =
      req.headers['x-attest-key-id'] !== undefined || req.headers['x-attest-assertion'] !== undefined;
    if (hasMacProof && hasAttestProof) {
      return reply.code(400).send({ requestId, error: 'conflicting_credentials' });
    }
    let identity: string;
    let macPreflight: MacPreflight | undefined;
    if (hasMacProof) {
      if (!macAuth) {
        req.log.warn({ requestId, status: 401, reason: 'mac voice disabled' }, 'mac auth rejected');
        return reply.code(401).send({ requestId, error: 'mac_auth_failed' });
      }
      try {
        macPreflight = macAuth.preflight({
          keyId: req.headers['x-mac-key-id'] as string | undefined,
          challenge: req.headers['x-mac-challenge'] as string | undefined,
          signature: req.headers['x-mac-signature'] as string | undefined,
        });
        identity = macQuotaIdentity(macPreflight.accountHash);
      } catch (err) {
        if (err instanceof MacAuthError) {
          // Metadata only: our own reason text, never the key id, account, or any header value.
          req.log.warn({ requestId, status: err.status, reason: err.reason }, 'mac auth rejected');
          return reply.code(err.status).send({ requestId, error: err.code });
        }
        throw err;
      }
    } else try {
      const result = await verifier.verifyRequest({
        keyId: req.headers['x-attest-key-id'] as string | undefined,
        assertionBase64: req.headers['x-attest-assertion'] as string | undefined,
        challenge: req.headers['x-attest-challenge'] as string | undefined,
      });
      identity = result.identity;
    } catch (err) {
      if (err instanceof AttestationError) {
        // **Log why.** The verifier distinguishes `missing assertion`, `invalid or expired
        // challenge`, `unknown key`, and a failed signature check, and every one of them used to
        // arrive at the client as the same opaque 401 — which meant the one failure most likely to
        // be a bug in our own setup was the one nobody could diagnose. Added 2026-08-31, after a
        // first-request 401 whose cause could not be established from production logs.
        //
        // Metadata only: the reason is our own text, and `keyId` is recorded as *present or not*
        // rather than by value — it identifies an install (RULES.md §3).
        req.log.warn(
          {
            requestId,
            status: 401,
            reason: err.message,
            hadKeyId: Boolean(req.headers['x-attest-key-id']),
            hadAssertion: Boolean(req.headers['x-attest-assertion']),
          },
          'attestation rejected',
        );
        return reply.code(401).send({ requestId, error: 'attestation_failed' });
      }
      throw err;
    }

    // 2) Rate limit (primary key = attested identity; IP as secondary).
    const rateKey = `${identity}|${req.clientIpKey}`;
    if (!limiter.take(rateKey)) {
      return reply.code(429).send({ requestId, error: 'rate_limited' });
    }
    // 2b) Per-IP ceiling, independent of identity (hardening A6). The limiter above keys on
    //     identity|ip, so one address minting fresh attested keys would get a fresh budget per key;
    //     this one does not care which key is speaking.
    if (!transcribeIpLimiter.take(req.clientIpKey)) {
      return reply.code(429).send({ requestId, error: 'rate_limited' });
    }

    // 3) Multipart audio.
    const file = await req.file();
    if (!file) {
      return reply.code(400).send({ requestId, error: 'missing_audio' });
    }

    // 4) MIME validation.
    if (!ALLOWED_AUDIO_MIME.has(file.mimetype)) {
      return reply.code(415).send({ requestId, error: 'unsupported_media_type' });
    }

    // 5) Read with size guard.
    let audio: Buffer;
    try {
      audio = await file.toBuffer();
    } catch {
      return reply.code(413).send({ requestId, error: 'audio_too_large' });
    }
    if (file.file.truncated || audio.byteLength > config.MAX_AUDIO_BYTES) {
      return reply.code(413).send({ requestId, error: 'audio_too_large' });
    }
    if (audio.byteLength === 0) {
      return reply.code(400).send({ requestId, error: 'empty_audio' });
    }

    // 5b) Mac: the signature must cover these exact bytes — a captured signature cannot carry other
    //     audio. Checked before measuring or charging anything.
    if (macPreflight && macAuth) {
      try {
        macAuth.verifyAudio(macPreflight, audio);
      } catch (err) {
        if (err instanceof MacAuthError) {
          req.log.warn({ requestId, status: err.status, reason: err.reason }, 'mac auth rejected');
          return reply.code(err.status).send({ requestId, error: err.code });
        }
        throw err;
      }
    }

    // 6) Duration limit — the authoritative one. The byte cap above does NOT bound minutes (25 MB of
    //    8 kbps AAC is hours of audio), and OpenAI bills per minute, so this is what actually caps
    //    the cost of a single request. Measured from the container here, never taken from the client,
    //    and always checked BEFORE the paid call is made.
    let durationSeconds: number;
    try {
      durationSeconds = audioDurationSeconds(audio);
    } catch (err) {
      if (err instanceof UnreadableAudioError) {
        // Fail closed: audio we cannot measure is audio we cannot bound.
        req.log.warn(
          { requestId, status: 400, bytes: audio.byteLength, reason: err.reason },
          'audio duration unreadable',
        );
        return reply.code(400).send({ requestId, error: 'unreadable_audio' });
      }
      throw err;
    }
    if (durationSeconds > config.MAX_DURATION_SECONDS) {
      req.log.warn(
        {
          requestId,
          status: 413,
          bytes: audio.byteLength,
          seconds: Math.round(durationSeconds),
          maxSeconds: config.MAX_DURATION_SECONDS,
        },
        'audio duration over limit',
      );
      return reply.code(413).send({
        requestId,
        error: 'audio_duration_exceeded',
        maxSeconds: config.MAX_DURATION_SECONDS,
      });
    }

    // Refunds must never turn a response into a 500: a store that fails here leaves at most one
    // recording's seconds charged, which is the safe direction for a spend control. Metadata only.
    const safeRefund = (ledger: 'daily' | 'monthly', refund: () => void) => {
      try {
        refund();
      } catch (err) {
        req.log.error({ requestId, ledger, err_kind: (err as Error).name }, 'voice refund failed');
      }
    };
    // The Mac sub-budget's day, once reserved. Every refund of the global day refunds it too.
    let macDay: Day | undefined;
    const refundDaily = (day: Day) => {
      safeRefund('daily', () => dailyBudget.refund(day, durationSeconds));
      if (macDay !== undefined && macDailyBudget) {
        const reserved = macDay;
        safeRefund('daily', () => macDailyBudget.refund(reserved, durationSeconds));
      }
    };
    const refundMonthly = (period: Period) =>
      safeRefund('monthly', () => usage.refund(identity, period, durationSeconds));
    // A state store that throws (disk full, locked past busy_timeout, corrupt file) fails CLOSED:
    // no provider call is made when the relay cannot account for it. 503, not 500, so the client
    // reads it as "try later", the same as an exhausted daily budget.
    const storeFailed = (ledger: 'daily' | 'monthly', err: unknown) => {
      req.log.error(
        { requestId, status: 503, ledger, err_kind: (err as Error).name },
        'voice accounting unavailable',
      );
      return reply.code(503).send({ requestId, error: 'voice_capacity' });
    };

    // 7) Global daily budget (hardening A5) — relay-wide, identity-free, measured seconds. Checked
    //    before the monthly allowance so a refused request never touches the per-install counter.
    //    An estimated provider-spend control, not a bill ceiling (src/security/dailyBudget.ts).
    let daily: ReturnType<DailyVoiceBudget['reserve']>;
    try {
      daily = dailyBudget.reserve(durationSeconds);
    } catch (err) {
      return storeFailed('daily', err);
    }
    if (!daily.allowed) {
      req.log.warn(
        { requestId, status: 503, reason: 'global_daily_voice_budget' },
        'global daily voice budget reached',
      );
      return reply.code(503).send({ requestId, error: 'voice_capacity' });
    }
    const day = daily.day;

    // 7b) Mac sub-budget, beneath the global one, so Mac use can never take the whole relay's day
    //     from iPhone users (docs/m4.0-mac-voice-security.md §4). Refused → the global seconds go back.
    if (macPreflight) {
      if (!macDailyBudget) {
        safeRefund('daily', () => dailyBudget.refund(day, durationSeconds));
        return storeFailed('daily', new Error('mac daily budget missing'));
      }
      let macDaily: ReturnType<DailyVoiceBudget['reserve']>;
      try {
        macDaily = macDailyBudget.reserve(durationSeconds);
      } catch (err) {
        safeRefund('daily', () => dailyBudget.refund(day, durationSeconds));
        return storeFailed('daily', err);
      }
      if (!macDaily.allowed) {
        safeRefund('daily', () => dailyBudget.refund(day, durationSeconds));
        req.log.warn({ requestId, status: 503, reason: 'mac_daily_voice_budget' }, 'mac daily voice budget reached');
        return reply.code(503).send({ requestId, error: 'voice_capacity' });
      }
      macDay = macDaily.day;
    }

    // 8) Monthly fair-use allowance. The last gate before money is spent, and deliberately after
    //    every free rejection above so a refused request never touches the counter. It charges the
    //    duration measured in step 6 — there is no second measurement and never a client-reported
    //    one. Soft ceiling: being *under* the limit admits this recording whole, however long it is
    //    (docs/04-voice-transcription.md §14).
    let reservation: ReturnType<VoiceUsageStore['reserve']>;
    try {
      reservation = usage.reserve(identity, durationSeconds);
    } catch (err) {
      refundDaily(day);
      return storeFailed('monthly', err);
    }
    if (!reservation.allowed) {
      // Nothing will be spent, so the relay-wide budget gets its seconds back too.
      refundDaily(day);
      req.log.info(
        { requestId, status: 429, reason: 'monthly_voice_limit' },
        'monthly voice allowance reached',
      );
      // Shares 429 with the rate limiter, so the code is what separates them: the two mean
      // different things to the user and get different copy.
      return reply.code(429).send({
        requestId,
        error: 'monthly_voice_limit',
        resetsAt: reservation.resetsAt,
      });
    }

    // 9) Relay to the provider. Nothing is persisted; the buffer is dropped after this scope.
    //    Every exit that does not return a transcript refunds — a user is charged for words they
    //    got back, never for a call that happened to cost us money.
    try {
      const result = await provider.transcribe({
        audio,
        filename: file.filename || 'audio.m4a',
        contentType: file.mimetype,
        requestId,
      });
      req.log.info(
        {
          requestId,
          model: provider.model,
          bytes: audio.byteLength,
          seconds: Math.round(durationSeconds),
          status: 200,
        },
        'transcription ok',
      );
      return reply.code(200).send({
        requestId,
        text: result.text,
        languages: result.languages,
        // Only when this very recording spent the last of the allowance. The app caches the reset
        // instant and refuses the *next* microphone tap before the recorder opens, so nobody has to
        // lose a spoken thought to find out where the ceiling was. Deliberately a flag and a date
        // and nothing else — a remaining-minutes figure is a usage meter waiting to be drawn.
        ...(reservation.exhausted
          ? { allowanceExhausted: true, resetsAt: reservation.resetsAt }
          : {}),
      });
    } catch (err) {
      refundMonthly(reservation.period);
      refundDaily(day);
      if (err instanceof EmptyTranscriptError) {
        // A billed provider call that returned nothing. We absorb the cost; charging a user for
        // silence they got no text from would be indefensible, and repeated-silence abuse is the
        // rate limiter's problem. Provider cost and user quota are different ledgers.
        return reply.code(422).send({ requestId, error: 'no_speech' });
      }
      req.log.error({ requestId, status: 502, err_kind: (err as Error).name }, 'transcription failed');
      return reply.code(502).send({ requestId, error: 'transcription_failed' });
    }
  });
}
