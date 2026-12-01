import OpenAI, { toFile } from 'openai';
import { promptFor } from '../prompt.js';
import {
  EmptyTranscriptError,
  type TranscriptionInput,
  type TranscriptionProvider,
  type TranscriptionResult,
} from './transcription.js';

/**
 * Real relay to OpenAI's transcription API (docs/06-tech-stack.md §8).
 *
 * The production model is `gpt-transcribe` (switched 2026-11-26). `gpt-4o-transcribe` shuts down
 * 2027-02-26. The request is the same for either name: audio plus the static prompt.
 * `detectedLanguageCodes` reads either JSON body.
 *
 * Contract enforcement:
 *  - Sends ONLY the audio and the static instruction — never the note, and never a `language`
 *    or `languages` hint. Forcing one language, or hinting a set that has not been measured,
 *    would change code-switching before the benchmark says it helps.
 *  - No second text-generation / cleanup pass (RULES.md §2, docs/04-voice-transcription.md §11).
 *    Punctuation comes from the transcription model itself, never from a rewrite pass.
 *  - `response_format: 'json'` stays. Both models return a JSON object; `gpt-transcribe` adds
 *    `languages`, and `gpt-4o-transcribe` omits it.
 */
export class OpenAITranscriptionProvider implements TranscriptionProvider {
  private readonly client: OpenAI;

  private readonly prompt: string;

  constructor(
    apiKey: string,
    readonly model: string = 'gpt-transcribe',
    promptVariant?: string,
  ) {
    this.client = new OpenAI({ apiKey });
    this.prompt = promptFor(promptVariant);
  }

  async transcribe(input: TranscriptionInput): Promise<TranscriptionResult> {
    const file = await toFile(input.audio, input.filename, { type: input.contentType });

    const response = await this.client.audio.transcriptions.create({
      file,
      model: this.model,
      prompt: this.prompt,
      response_format: 'json',
    });

    const text = (response.text ?? '').trim();
    if (text.length === 0) throw new EmptyTranscriptError();

    // The installed SDK types `Transcription` as `{ text, logprobs? }` and parses with JSON.parse,
    // so a `languages` field the types do not name is still on the object when the API sends one.
    return {
      text,
      languages: detectedLanguageCodes((response as { languages?: unknown }).languages),
    };
  }
}

/**
 * Language codes from a transcription JSON body, in the shape the iPhone and Mac clients already
 * decode: a string array. `gpt-4o-transcribe` omits the field. `gpt-transcribe` returns
 * `{ code }` objects and uses an empty array when it cannot tell. A bare string array is accepted
 * so a later SDK that flattens the field does not drop it. Anything else is dropped, never guessed.
 */
export function detectedLanguageCodes(languages: unknown): string[] {
  if (!Array.isArray(languages)) return [];
  const codes: string[] = [];
  for (const item of languages) {
    const raw = typeof item === 'string' ? item : codeField(item);
    if (typeof raw !== 'string') continue;
    const code = raw.trim().toLowerCase();
    if (code.length === 0 || code.length > 16 || /\s/.test(code)) continue;
    if (!codes.includes(code)) codes.push(code);
  }
  return codes;
}

function codeField(item: unknown): unknown {
  if (item !== null && typeof item === 'object' && 'code' in item) {
    return (item as { code: unknown }).code;
  }
  return undefined;
}
