import { describe, expect, it } from 'vitest';
import { detectedLanguageCodes } from '../src/services/openaiTranscription.js';

/**
 * The iPhone and Mac clients decode `languages` as `[String]`. gpt-4o-transcribe omits the field.
 * gpt-transcribe returns `{ code }` objects. These lock that mapping without calling OpenAI.
 */
describe('detectedLanguageCodes', () => {
  it('treats a missing or empty field as no detection', () => {
    expect(detectedLanguageCodes(undefined)).toEqual([]);
    expect(detectedLanguageCodes(null)).toEqual([]);
    expect(detectedLanguageCodes([])).toEqual([]);
    expect(detectedLanguageCodes({})).toEqual([]);
  });

  it('reads gpt-transcribe language objects', () => {
    expect(detectedLanguageCodes([{ code: 'te' }, { code: 'en' }])).toEqual(['te', 'en']);
  });

  it('reads a string array if a later SDK flattens the field', () => {
    expect(detectedLanguageCodes(['hi', 'en'])).toEqual(['hi', 'en']);
  });

  it('drops entries that are not language codes and does not invent one', () => {
    expect(
      detectedLanguageCodes([
        { code: ' EN ' },
        { code: '' },
        { code: 'has space' },
        { name: 'Telugu' },
        'te',
        12,
        null,
        'te',
      ]),
    ).toEqual(['en', 'te']);
  });
});
