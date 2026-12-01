# As Told website redesign

Website only. The iOS and macOS apps were not changed. Nothing was deployed.

## Current architecture (2026-11-26)

Home tells the story. Features explains capabilities, with no screenshots. iPhone and Mac each show two or three screens of that platform. `/voice` redirects to `/features`.

Header: As Told, Features, iPhone, Mac. No button in the bar. The current page is the only underlined item. Get As Told appears in the home hero and the home close, and once in each platform hero. The footer is Privacy, Support, and Terms.

The notes below are the earlier pass. Where they still say Voice is a page, this section wins.

## 1. What was wrong

The site was clean, and it read like product notes stacked in a column.

- Home was a headline and two links. The app did not appear until another page.
- iPhone and Mac repeated the same shape: label, heading, paragraph, then a screenshot with a large gap above it.
- Voice explained the right things, but the recording itself was not the first thing you saw, and the later sections all looked alike.
- The favicon was the mark floating in a large empty tile, so it looked tiny in the tab.

## 2. Information architecture

Unchanged routes.

| Route | Job |
|---|---|
| `/` | The whole story, in the order someone uses As Told |
| `/iphone` | The iPhone path, in more detail |
| `/mac` | The Mac window, in more detail |
| `/voice` | Recording, pause, the note, language behavior, consent, recovery |
| `/privacy`, `/support`, `/terms`, `/languages` | Left as they were |

Header: As Told, iPhone, Mac, Voice, Get As Told. Below 720px the three links move into a Menu button. Get As Told stays in the bar. Footer stays Privacy, Support, Terms. No email in the footer.

## 3. Homepage

The order is the use of the product.

1. **See it.** Headline, one sentence, Get As Told, then the Mac library and an iPhone note side by side. On a phone they stack, Mac first.
2. **Begin.** Write (a plain note) and Say (the recording) as two columns.
3. **Shape.** One large Mac note: heading, list, checklist, code.
4. **Voice.** The spoken note, with a link to `/voice`.
5. **Return.** Folder, search, and calendar in one section, with the Mac calendar.
6. **Both devices.** Short iPhone and Mac paths, then the real iCloud rule: off until you turn it on.
7. **Trust.** On the device, transcription only when you agree, retry, optional lock.
8. **Close.** “Your thoughts. Your words. As told.”

Sections are not the same height or the same layout.

## 4. Product pages

**iPhone.** The library is in the first screen, beside the headline. Then the note, the microphone, the calendar, and light/dark. Copy sits beside the phone instead of a full-width gap above it.

**Mac.** The window is the first screen, at 1080px wide on a laptop. Then the note in the window, the calendar, and light beside dark.

**Voice.** The recording is in the first screen. Then where a transcript lands, pause, the finished note, language behavior, spoken structure, and a closing pair: the consent sheet and the retry sheet. Copy still says transcription is not done on the phone. The audio goes to OpenAI only after you agree, and it is not kept.

## 5. Type, color, space

Existing tokens. White canvas, black and charcoal type, serif headlines, system sans for body and navigation. Function colors stay inside the screenshots. Screenshots are full captures in a frame. Nothing is cropped, faded, or overlapped.

The favicon viewBox is tightened to the mark, and the PNG and `.ico` sizes were rebuilt from that. The tile is the black mark, with transparent corners. The header still uses `mark-160.webp`.

## 6. What was checked

`npx tsc --noEmit` in `website/` passed.

In the browser, against the local dev server:

| Width | What held |
|---|---|
| 1440 | Home: Mac window and iPhone note side by side, about the same height, no horizontal scroll. All ten images loaded. |
| 1280 | Mac hero window measured 1080×695. Primary nav in the bar. No horizontal scroll. |
| 768 | Home: no horizontal scroll. Menu button hidden. iPhone, Mac, and Voice stay in the bar. |
| 390 | Home, iPhone, Mac, and Voice: no horizontal scroll, headlines inside the width, images loaded. Menu opens to iPhone, Mac, and Voice and can close. |

Get As Told points at `https://apps.apple.com/us/app/as-told/id6804007726`. The footer text is the promise, Privacy, Support, Terms, and the copyright line.

## 7. Still open

- The iPhone library capture shows an empty folder area. The page does not claim that shot is full of folders.
- `og.png` is still the previous social image.
- There is no Mac App Store link, because there is no Mac listing to point at.
