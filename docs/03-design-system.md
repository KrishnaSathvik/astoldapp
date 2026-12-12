# UI/UX & Design System

## 0. Visual reference (canonical)

The approved visual reference for V1 is:

`docs/design-reference/screens-overview.png`

It is a 10-screen mockup and is the **canonical target** for look and feel. When pixels and prose
disagree on layout, defer to this reference for visual intent and to the specs/`RULES.md` for behavior.
A per-screen walkthrough lives in `docs/design-reference/README.md`.

### Screens shown

1. Splash — brand mark centered above the wordmark.
2. Welcome (first launch) — mark, wordmark, tagline, short explanation, single `Continue` button.
3. Home — Light and Dark, identical layout.
4. Calendar — month grid with note dots + the selected day's notes beneath it, pushed inside Home's stack.
5. Note editor — Light and Dark (`Title` placeholder, `Start writing…`, mic bottom-left/right).
6. Voice recording — inline transcript with real Telugu+English code-switching, dark recording surface
   (waveform, elapsed time, `Cancel` / stop / `Done`).
7. Search — query field, results as title + preview + date, `Cancel`.
8. Swipe to delete — native red `Delete` revealed.
9. Settings — `PRIVACY` (Lock with Face ID) and `ABOUT` (Privacy Policy, About As Told, Version 1.0.0).
10. Lock screen (Face ID) — mark, wordmark, Face ID glyph, `Unlock`.

### Brand mark & wordmark

- **Mark:** the **three-blade tile** (black ground, cream blades), used on Splash, Welcome, Lock,
  and About. **It is the same artwork as the app icon and the website mark** — one tile across every
  surface (`Core/DesignSystem/FeatherMark.swift`, `Resources/Assets.xcassets/FeatherMark.imageset`,
  `AppIcon.appiconset/icon-1024.png`, from `logo.png`). It ships in its **original colours**, not as a
  template, so Dark Mode does not recolour it. The mark is square; do not re-draw it as a vector path.
- **Wordmark:** the word **As Told** rendered in an **elegant serif** logotype (the reference PNG still
  shows the older "Yourly" wordmark; the locked name is **As Told** — see `README.md` §2).
- **Important — this does not change the "no custom font in V1" rule.** The serif is a **brand
  logotype asset** (mark + wordmark image), used only on Splash / Welcome / Lock. **All UI text**
  (titles, note content, controls, settings) still uses the system San Francisco font with Dynamic
  Type. Do not set a serif as a UI text font.

### What the reference confirms / pins down

- Warm off-white `canvas` in Light and near-black `canvas` in Dark, matching §5.2 tokens.
- Dark navy `accent` used for: the `Continue` button, the floating `+`, and the selected calendar day.
- Home rows are dense rows inside one grouped surface per period — no card per *note* (§4.3, 2026-08-30).
- The four header glyphs keep distinct muted tints; the neutral palette applies to grounds, note
  surfaces, text and dividers (§4.3, 2026-08-31).
- The floating `+` is a filled dark circular control, bottom-right, quiet.
- Calendar selected day is a filled accent circle; days-with-notes carry a small dot; a "Go to" list
  offers `Today` and the most recent note date.
- The voice recording surface is the only place using a dark system-material panel; the writing surface
  stays solid (see §10).
- Settings About row reads `About As Told` and `Version` followed by the shipping marketing version
  — read from `CFBundleShortVersionString`, never hard-coded, so a version bump in `project.yml` is
  the only place it is written (`1.1.0` as of 2026-08-29).

---

## 1. Design direction

### Name

**Quiet Editorial**

### Desired feeling

- private
- calm
- intentional
- native
- warm
- precise
- premium without decoration

### Avoid

- SaaS dashboard aesthetics
- excessive cards
- generic glassmorphism
- bright gradients
- AI sparkle icons
- emoji controls
- heavy shadows
- colorful category systems
- oversized floating controls
- decorative animation that slows capture

---

## 2. Core UX rules

1. The note is more important than the interface.
2. Never require Save.
3. Never require organization before capture.
4. Never ask a permission before the user invokes the feature.
5. Prefer inline interactions over extra screens.
6. Prefer native iOS controls when they already solve the interaction.
7. Voice and typing are the same note.
8. Deletion should be reversible for a short period.
9. No user-facing pagination.
10. No interface copy that judges, encourages, gamifies, or diagnoses the user.
11. No time-of-day greeting.
12. Do not show creation time on normal Home rows.
13. Follow the system Light/Dark setting automatically.

---

# 3. Navigation model

```text
Welcome (first launch only)
        ↓
       Home
   ┌────┼───────────┐
   │    │           │
Editor Search    Calendar
   │
 Voice
   │
Settings / App Lock
```

Do not add a tab bar in V1.

There are not enough top-level destinations to justify one.

---

# 4. Screen specifications

## 4.1 Native launch screen

### Layout

Centered app mark and/or app name.

### Rules

- no button
- no fake loading progress
- no complex animation
- match first rendered background to reduce flash

---

## 4.2 Welcome

### Hierarchy

1. app mark
2. app name
3. tagline
4. short explanation
5. Continue

### Copy

**Write it. Say it. Keep it.**

A quiet place for anything you want to put into words.

Exactly these two lines. The earlier third line ("Write it, say it, shape it your way.") restated the
tagline and is gone — the tagline already says it, and repeating it is what made the screen read as a
placeholder.

### Layout

Three blocks: brand, message, action.

- Brand: feather at 76 pt + serif wordmark (`AppMark(markSize: 76)`).
- Message: 24 pt below the brand block, 12 pt between its two lines, capped at 240 pt wide so the
  supporting sentence breaks over two even lines rather than a ragged three.
- Action: one primary button, pinned by `safeAreaInset(edge: .bottom)` — which also lifts the optical
  centre of the brand + message above the centre of the screen. 24 pt side and vertical padding,
  54 pt tall, `DSRadius.large`. Built with `Spacer()`s, never hard-coded vertical offsets, so it
  holds from SE to Max.
- Side margin 24 pt (wider than Home's 20 pt — this screen is a card, not a list).
- The filled button's label is `Color.ds.onAccent`, **not** `.white`: the Dark Mode accent (`#8AA9BE`)
  is light enough that white on it lands at 2.5:1 and reads as a *disabled* control. `onAccent` takes
  the same fill to 7.6:1 (8.8:1 in Light).
- Press feedback is a 0.98 scale, not the system label fade — on a filled button that fade also reads
  as switched off.
- No permission controls, and no navigation chrome: Welcome is a bare root view in `AppRootView`,
  never pushed, so there is no back affordance.

---

## 4.3 Home — populated

_Redesigned 2026-08-30, refined 2026-08-31. The header above this content — Profile, Calendar, New
Note, Quick Voice, `.searchable` — is unchanged in position, order and behavior throughout. Only the
library below it changed. The four header glyphs keep their **own muted accent tints** (§5.2): the
monochrome rule is about content and surfaces, not about navigation._

**Unified iPhone library placement (2026-11-04):** keep Profile, Calendar, New Folder,
New Note and Quick Voice in the top action row. Place the three-dot More menu beside the
Folders heading below it, with Done replacing it in place during selection. The selection
menu does not occupy the top navigation bar or add a separate floating button above the header.
Home hides its empty navigation bar and uses 8 pt above the action row and 4 pt below it,
bringing the actions and Folders heading together without adding a page title.

### Top region

The subtle current date, sitting directly above the **first period heading**, and appearing exactly
once:

```text
AUGUST 31, 2026
Today
```

The date rides on the first heading rather than occupying a section of its own — as its own section
the platform gave it a full section's spacing above and below, and the top of Home was mostly empty
before the first note. The prominent largeTitle `Today` **anchor is gone**: `Today` is now a period
heading, and drawing it as both would render it twice.

Home carries **no title of its own and no note count**. An `As Told` largeTitle over `14 notes`
was tried on 2026-08-31 and removed the same day: the name is on the icon the reader just tapped, a
count of the library is a statistic (§4.12 forbids Home from showing statistics), and together they
took a large block of the screen above the first note without helping anyone use the app.

### Content

Notes bucketed by relative age. Each period is **one rounded surface** holding that period's rows,
separated by hairline dividers.

```text
AUGUST 30, 2026
Today

╭─────────────────────────────────────────╮
│ Japan Trip                              │
│ Tokyo, then Kyoto, then Osaka. Two…     │
├─────────────────────────────────────────┤
│ Launch Checklist                        │
│ ☑ App Store screenshots  ☐ Update the…  │
├─────────────────────────────────────────┤
│ SQL Questions                           │
│ Find the two products with the highest…  │
╰─────────────────────────────────────────╯

Previous 7 Days

╭─────────────────────────────────────────╮
│ Weekend Plans                           │
│ Mackinac Island, if the ferry still…    │
├─────────────────────────────────────────┤
│ Alaska Trip                             │
│ Anchorage, Seward, Denali. Nothing…     │
╰─────────────────────────────────────────╯
```

**Home draws `Today` and `Previous 7 Days` only** (2026-08-31), each capped — 4 and 5 — with a
reversible toggle under the group:

```text
Show all 14        →  the whole period, in place
Show less          →  back to the cap
```

`Previous 30 Days` and `Older` exist, but on the **All Notes** screen behind `Browse older notes`.
That affordance is drawn **only when notes actually sit outside the two periods Home holds** — with a
library that is entirely recent, `Show all N` already reaches every note, and an archive link beside
it would be the same offer made twice:

```text
Show all 14                       ← 14 recent notes, nothing older
                                    (no archive affordance)

Show all 14
Browse older notes  ›             ← 14 recent, 106 older
```

It is named for **why you would tap it**, not for what the next screen is called; the screen it
pushes is still titled `All Notes`, because that names where you have arrived.

Boundaries are inclusive, counted in whole **calendar** days. A period nothing landed in is not
drawn.

Implemented as an inset-grouped `List` — the container, the hairlines and their inset, the section
semantics VoiceOver reads, and **swipe-to-delete** are all things the platform already draws
correctly at every Dynamic Type size, and the swipe is the one that cannot be recovered once the
list stops being a list.

### Note row

**No card per _note_.** One rounded surface per **period**, many rows inside it.

| | Titled note | Untitled note |
|---|---|---|
| Title line | title, `body` **semibold** (~17 pt), `textPrimary`, 1 line | **none — the row has no title line** |
| Excerpt | flattened body, `subheadline` (~15 pt), `textSecondary`, **2 lines** | flattened body, `body` **regular** (~17 pt), `textSecondary`, **2 lines** |

**The primary/semibold treatment means exactly one thing: the writer named this note.** Nothing else
earns it. A titleless note is not given a promoted first line at a lower weight — it is given *no
title line*, and its body is drawn as the excerpt it is.

That rule was reached the hard way on 2026-08-31, twice in one day: semibold on the promoted line
claimed a name the writer never gave, and medium was the same mistake in a smaller amount. Any extra
weight on a body line reads as a heading, and a column of voice transcripts then looks like a list of
headlines nobody wrote. Weight now belongs to titles exclusively; the titleless excerpt carries its
emphasis in **size** instead — body rather than `subheadline`, because with no title above it the
excerpt *is* the row.

`Untitled`, `Voice Note`, a generated title, and a badge all stay forbidden. A voice capture with no
title is an ordinary titleless note and takes the identical row. Decided in `NoteRowContent`, not in
the view, so every part of it is checkable without a screen.

Two lines either way, and the **same** limit for every row, so truncation is deterministic rather than
dependent on what happens to fit. The excerpt carries the **whole** body in both cases — a titleless
note no longer spends its first line paying for a title it never had.

**Rows are no longer a uniform height, deliberately** (2026-08-31). A titled note has three lines of
content and a titleless one has two, and forcing them to match is what previously cost the excerpt
its second line.

Measured off a full-size screenshot at default type, 12 pt inset: a titled row with a two-line
excerpt is **85–87 pt**, a titleless one **67 pt**. The target set for this pass was 76–84, and the
titled row sits 1–3 pt above it — kept deliberately. The line heights inside a row are Dynamic
Type's, so the inset is the only lever, and the next step down the 4-pt scale (12 → 8) would leave
8 pt between a divider and the text: tighter than the row was *before* this pass, which is the
opposite of the breathing room it exists to add. A number is not worth a row that reads as cramped.

The preview is **flattened**: the lines the reader would have seen, joined onto one line with two
spaces, so a checklist reads `✓ Website  ✓ Voice V2  ○ Screenshots` rather than showing its first
item alone. Leading blank lines are skipped. No marker, fence, or table pipe ever reaches a row
(`StructuredTextExport.previewLines`). A checklist item is drawn with the editor's **circle**
(`○` / `✓`, since 2026-09-01), not the `☐`/`☑` box that text copied *out* of the app carries — the
row is a picture of the page, and the page draws circles; the box is the interop spelling other
apps recognise. The row never renders `Untitled`, and **never shows a creation time**.

### Spacing

| Gap | Value |
|---|---|
| Period heading → its surface | ~10 pt |
| Surface → next period heading | 24 pt |
| Row vertical inset | 12 pt |
| Title → excerpt | 4 pt |

Deliberately tighter than the iOS default: at this row density the platform's section spacing turns
scrolling into whitespace.

The **grouped surface's corner radius, its inset, and the hairline inset are the platform's** and are
deliberately not overridden. Measured on iOS 26 at @3x: a **~20 pt** continuous corner and a **16 pt**
side inset — already the shape the refinement asked for. There is no public API to set a section's
radius, so reaching an exact number by hand would mean abandoning `List` for rectangles in a
`ScrollView` and losing swipe-to-delete, which RULES.md §4 does not allow trading away.

---

## 4.4 Home — empty

The mark, the state, the tagline. Centred, monochrome, no card and no illustration panel.

```text
                    ✒︎

            Nothing here yet.

         Write it. Say it. Keep it.
```

No creation control here: the header already carries both ways into a note, and a second one would
be the same verb twice. The second line is the **locked tagline** rather than new copy — interface
text must not encourage or coach the user (RULES.md §4). The feather keeps `accent`; it is the one
place brand colour belongs on Home, because the mark is identity rather than content.

---

## 4.5 Search state

Prefer native `.searchable` behavior that can appear via pull-down/activation.

Result:

```text
[ Search notes: Alaska                         ]

Alaska trip idea
I keep thinking maybe instead...
August 17, 2026

Something about flights
Maybe Alaska next summer...
August 12, 2026
```

Dates are useful in search even though they are omitted from normal Home rows.

---

## 4.6 Calendar

### Presentation

Pushed inside Home's navigation stack, not a sheet. _(Changed 2026-08-19: the spec said sheet, the
push shipped. It carries the system back button, so the screen needs no close control and no second
way out — the reason there is also no "Go to Today" button on it.)_

**One vertical scroll for the whole page** (2026-08-31). The month header, the grid, the day heading,
the notes, and the way past the cap are all in the same `ScrollView`. The grid used to sit above a
`List` that scrolled *inside* it, so a day with eleven notes handed the reader two stacked scrolling
surfaces and no way to tell which one a drag would move. A nested notes list is forbidden here.

### Header

- current month/year
- month step controls (previous / next), in `calendarAccent`
- **Accessibility sizes (B5, AT-016):** the arrows sit beside the month as before up to the largest
  non-accessibility size and move to a line of their own below it at accessibility sizes, so the month name has the full width and never
  hyphenates. The grid keeps seven columns: day numbers scale to 28 pt, the circle from 36 to 44 pt,
  the column gap closes to 2 pt; holding a day shows it in the Large Content Viewer. Weekday initials
  are `textSecondary`; day-list rows press with `DSRowPressStyle`.

### Visit and freshness (Batch 5, 2026-11-05)

Both platforms observe the displayed month's live, nonempty notes by **createdAt**, keeping activity
counts and selected-day rows current after local or synced create/delete/restore. No whole-library
refetch is triggered by typing. Month stepping selects today if entering today's month, otherwise
the first day of that month. Mac's existing Today control selects today and its month; iOS retains
its existing arrows without adding a Today control. Opening a note and returning preserves the visit.

Data changes and midnight do not advance the selected day or collapse its expansion. Native day,
clock and timezone notifications, plus appearance/foreground activation, refresh today's marker and
date-dependent presentation. A timezone change preserves the selected civil year/month/day while
recomputing note membership in the new local timezone. This may correctly move a note to another
local day; its stored createdAt never changes. Window restoration remains a separate release gate.

### The calendar's own accent

The calendar page uses **one** token for every piece of interaction state: `calendarAccent`. Since M2
(`0ba25e0`) it is **graphite ink** (`#171717` / `#F5F5F5`) — selection is ink, not colour. Sage stays
on the Calendar *control's glyph* only (accent policy, §5.2). *(Corrected in Phase B1, 2026-11-12: this
section still described a sage `#457968` the asset no longer had.)*

| State | Treatment |
|---|---|
| Ordinary date | plain `textPrimary`, no decoration |
| Has 1 note | one graphite dot beneath |
| Has 2–3 notes | two dots |
| Has 4+ notes | three dots |
| Today, unselected | thin graphite ring (1.5 pt) |
| Selected | solid graphite circle, `onAccent` number |
| Month arrows | graphite |

Today's ring and the selected fill are different **shapes**, not different colours: one says *you are
here in time*, the other *you are looking at this*, and both are true on the day you open the screen.

`calendarAccent` is deliberately **not** `iconCalendar`: a day number on the selected fill must clear
4.5:1 against `onAccent` (graphite: 17.18:1 Light, 16.44:1 Dark). `DesignSystemTokenTests` measures it.

### Density dots

**Maximum three, always.** The dots are a *sense* of activity, not a count: seven dots for seven notes
is a bar chart and a number is a badge, and both turn a calendar into the dashboard §1 fences it away
from. Three levels answer the only question the grid is asked from across the room — *quiet day or
busy day* — and the exact answer is one tap below.

They carry no category and never will. A voice-created note is an ordinary note; `Note` owns no type,
tag, or colour for anything here to render. No voice icons, checklist icons, category colours, or
numerical badges.

State is never carried by colour alone (§14): a cell's accessibility value speaks the **exact** count
(`3 notes`, `Today, 2 notes`), not the number of dots drawn — a reader who cannot see the dots is not
helped by an approximation of them.

A **selected** day draws no dots. Selection has already claimed the cell and its notes are listed
directly below, so dots under a filled circle would be the same fact drawn twice.

### Selected day

Beneath the grid: the day heading, then that day's notes using the same `NoteRow` as Home.

The heading is `Today` when today is selected, and otherwise the weekday **and** the date —
`Saturday, August 29`. The weekday places the note in a week, which a bare `August 29` withholds for
no gain in quietness. Deliberately **not** the timeline's `dayLabel`, which answers `Yesterday`: on a
calendar the reader has a grid in front of them and has pointed at a square, so a relative name
answers a question they did not ask. **No count beside it.**

**At most 4 notes, then `Show all N` ⇄ `Show less`** (2026-08-31) — the same control, in the same
words, that Home uses, because a reader who learned it once must not have to learn it again. Four
rather than Home's five, because the grid above is tall: eleven notes under it pushed the calendar
itself several screens up, and the calendar stopped being a calendar. Expansion resets when the
selection moves — a new day is a new question — and need not survive leaving the screen.

Tapping a note opens it **from here**, so Back returns to the calendar with the day still selected. A
day with nothing on it reads `Nothing written on this day.`

**Flat rows with hairline dividers — not a grouped card.** Home wraps each period in a rounded surface
because it has several periods to tell apart; here the grid already gives the page all the structure
it needs, and a second large container under it would only add weight. Same row typography as Home
(§4.3), different surrounding presentation.

This list is a way *to* a note, not a place to browse. It has no search, no sort, no grouping, no
pagination, and no counts — see RULES.md §1. Swipe-to-delete is deliberately not offered here; the
note's own overflow (`···` → Delete Note) covers it, and the Undo banner appears on this screen.

### No

- heatmap
- note-count badge, or any exact count on the grid
- streak colors
- per-note-type colours, voice icons, or checklist icons
- more than three dots on a day
- a second search field
- a nested scrolling notes list

---

## 4.7 Editor — idle/typing

```text
<                                   Aa

AUGUST 17, 2026

Title

Start writing...




                                      [mic]
```

### Rules

- title has no box
- body has no box
- no bar above the page — the writing controls float below it, above the keyboard (RULES.md §1, §4)
- no Save
- no word count
- keyboard behaves natively
- generous horizontal margins
- date is visually secondary
- body uses generous line spacing — the screen must be comfortable to *read*, not only to fill in

### Reading vs editing

The same screen serves both; only the arriving focus differs.

| | New note | Existing note |
|---|---|---|
| On open | body focused, keyboard up | reading — nothing focused, no keyboard |
| Trailing toolbar | nothing | nothing |
| Floating writing toolbar | `Aa` · `•` · `1.` · `☑` · mic | mic only |
| Starting to edit | already editing | tap title or body; caret lands where tapped |

A new note takes focus **after the push finishes**, never during it. Focus taken mid-transition puts
the keyboard on a view that is still sliding, so it travels sideways into the screen with the editor
instead of rising from the bottom once the editor has arrived — in Light mode, a grey panel sweeping
in from the right edge. The wait is on the navigation transition coordinator, not a delay
(`NotePageView.afterNavigationTransition`, 2026-08-20).

`Aa` shows only when the **body** has the caret. Editing the title shows no trailing chrome at all —
a title has no block structure, so offering to style it would be offering something that does
nothing.

No `Read Mode` / `Edit Mode` toggle, no custom "Hide Keyboard" bar, and **no `Done`**. The keyboard
leaves by scrolling the body interactively or by navigating Back. There is no completion control at
all: autosave already saved, and a button that ends editing teaches people that not pressing it
loses work — which is exactly what happened before it was removed (2026-08-19).

### Rows and drafts

Home, Search, and the calendar never render a note with nothing in it. An editor may hold an
effectively empty draft — that is what keeps a note from being destroyed by a temporary scene
transition — but such a draft is not a row. Home used to draw one as a zero-height row whose
separator survived as a stray line under `Today` for the moment between leaving an untouched New
Note and the deletion propagating. The rule lives in `Note.isUserVisible` (RULES.md §4).

### Scrolling

The note is one page and it scrolls as one. Date, title, and body live inside a single scroll view
(`NotePageView`), so the date and title scroll away with the text instead of staying pinned to the top
of the screen. Nothing in the editor shows a scroll indicator — a note is a page that flows, not a
document with a measuring stick down its side.

Both were fixed on 2026-08-20. Before it, the body was the only thing that scrolled: a long note ran
on underneath a fixed date and title and was clipped mid-line against them, and the body drew UIKit's
default scrollbar while every other surface in the app hides one.

### Title

Placeholder: `Title`

**Wraps; never shrinks or truncates (B5, 2026-11-24).** The title is a non-scrolling text view at
the 28-pt `editorTitle` role at every length; the body starts below its last line. It is still one line
of *text*: Return moves the caret to the body, a pasted or dictated line break becomes a space, and a
stored title that already contains a line break is displayed and kept as is. While the title is being
edited the writing toolbar is hidden, and the line being typed is kept above the keyboard.

Do not display the word `optional` unless usability testing proves users are confused.

### Body

Placeholder: `Start writing…`, and nothing under it. (An empty note carried a three-marker syntax hint
until 2026-08-19; it went with the arrival of the Style menu, which made the syntax optional knowledge
rather than the price of entry.)

### Style menu (`Aa`)

One toolbar item, SF Symbol `textformat`, accessibility label "Style". Shown only while the body
has the caret. Opens a menu — never a sheet, because a sheet resigns first responder and would drop
both the keyboard and the selection being styled.

```
Style
  Paragraph
  Heading
✓ Bulleted List
  Numbered List
  Checklist
  ─────────────
  Writing help…
```

- The current block is checked. A selection spanning two different structures checks nothing.
- Picking a structure converts every line the selection touches, in one undo step.
- **Paragraph** is the explicit way out of a list, alongside the fast one (Return on an empty item).
  Either way the caret is drawn at the paragraph inset immediately, before anything else is typed.
- Rows are **title case**, Apple's wording for these ("Bulleted List", not "Bullet list"). The label
  is not the voice command: you still *say* "bullet list" (RULES.md §1). Every surface reads the label
  from `BlockStyle.name`, so the menu and the writing-help sheet cannot disagree.
- **Selected state on the bar (B5, 2026-11-24).** `Aa` (while a heading style is on) and the active
  list shortcut draw an `accent` plate with an `onAccent`, semibold glyph — the same inversion as the
  calendar's selected day — and carry `.isSelected`. The B3 `selection` plate measured ~1.07:1 (Light)
  and ~1.1:1 (Dark) against the bar, so the state was effectively invisible.
- Six structures and the help row. Nothing else joins it — inline formatting (bold, italic, colors,
  alignment) is full rich text and stays on the do-not-build list (RULES.md §7).

### How structure renders (`Core/Editor/StructuredTextRendering.swift`)

Source markers (`# `, `- `, `1. `, `- [ ] `) stay in `body` and are hidden at the glyph layer; the
visible bullet, number, and checkbox are drawn in a left gutter. **The gutter is 28pt at the default
text size and grows with the marker** (B7, 2026-11-24; `StructuredTextStyle.listIndent(for:numbers:)`):
it is the widest marker the note draws — the ring, the bullet, or its widest number ("10.", "100.") —
plus a clear gap of max(6pt, ¼ of the body size), and never less than 28pt. One value for every list
line in a note, so a list's words keep one edge from item 9 to item 10. At AX5 on a 375pt phone the
ring is ~56pt and the gutter ~71pt (~85pt with two-digit numbers). A fixed 28pt let the number touch
its words and the ring sit on them at the accessibility sizes. iPhone only; the Mac body has no
Dynamic Type and keeps its fixed 28pt gutter.

**The checkbox is a circle, not a box** (2026-08-31; `StructuredTextStyle.checkboxFrame`). A square
says *task manager*, and a checklist here is content to tick off, not a task (docs/02-features.md
Milestone A); a thin ring beside the words says *note*, and sits with the rounded cards, search, and
buttons the rest of the app is made of. It is As Told's own mark, not Apple's — drawn, not an SF
Symbol, so the stroke, the diameter, and the gap before the words are ours:

- **Unticked:** a 1.5pt ring in `TextSecondary`, transparent inside.
- **Ticked:** a solid `Accent` disc with a bold tick in `onAccent` — white in Light, near-black on the
  lighter Dark accent, the same rule every glyph on an accent follows. The tick is the one SF Symbol
  in the mark, sized to the disc rather than the font so it stays centred at every text size.
- **Diameter is derived from the line's cap height** (≈18pt at the default body size), so it scales
  with Dynamic Type like the bullet and the number beside it. It ends at least 6pt before the text —
  the gutter widens for it at the accessibility sizes (above).
- **A ticked item's words step back to `TextSecondary`** — muted, never faded: 6.3:1 Light / 8.5:1
  Dark, and still the note. No strikethrough, no custom alpha, and the item stays where it is; a
  checklist that reorders itself is a task list.
- Rendering only. The source still holds `- [ ] ` / `- [x] `, export still writes `☐` / `☑`,
  VoiceOver still hears "Checked, …", and the 44pt target below is untouched. The design reference
  still shows a box; read it as this circle.

**A checkbox's target is wider and taller than its gutter** (`StructuredTextStyle.checkboxHitWidth`
and `checkboxHitHeight`, 44pt each, 2026-08-21; the width never narrower than the gutter, B7). The box stays small — a marker is not the sentence —
but the region that ticks it has to clear the 44pt floor below, and ticking items off is the whole
point of a checklist. The overhang past the gutter covers roughly the item's first character, and only
a checklist line claims it.

Height is the harder half, and it is settled in the *layout* rather than in the hit test. **A checklist
row is 44pt tall** (`StructuredTextStyle.checklistLeading`, 2026-08-21): the extra leading over a line
of body type is split evenly above and below, so the words stay centred in their row and a run of items
keeps an even rhythm. It is derived from the body line height, so it tracks Dynamic Type and falls to
zero on its own at the text sizes where a line already clears 44pt.

No hit test could have done this. A middle item's target is its own line — two adjacent controls cannot
both hold 44pt of exclusive space at a 24pt pitch, and every attempt to overlap them either steals
touches from a neighbour or collapses back to the line height. Measured: every item in a run now gets
exactly 44.0pt, and paragraphs, bullets, and numbered items are untouched at 24.3pt. A checkbox is a
control and takes what §4 asks for; the rest of the page is prose, which does not —
`onlyChecklistLinesCarryTheExtraLeading` holds that line.

The hit test still bounds the target and still grows it where the row is somehow short, in
`BodyTextView.Coordinator.checkboxLine(in:at:)`, by two rules:

1. **A touch inside an item's own line is that item's.** Lines never overlap, so a stack of adjacent
   items cannot steal from each other: the item you touched is the item that ticks.
2. **Anywhere else the nearest item wins**, measured to the edge of its line, ties to the earlier one.
   A band may take at most half of a neighbouring line that is *not* a checklist item, so the
   paragraph under a checklist keeps the half its own words sit in and stays tappable for a caret.

Bounding it was itself a fix: the previous hit test resolved *every* point above the text to the first
line, so a tap on the note's date row ticked the first item of the note
(`aTouchInThePagesHeaderSpaceIsNotAToggle`, 2026-08-21).

**VoiceOver can work a checklist, not only hear one** (`StructuredTextView.accessibilityCustomActions`,
2026-08-21). Each item carries an action of its own, named with the words the reader sees — "Check Call
Ravi", "Uncheck Book hotel" — because a note being read has no caret for a cursor-relative action to
act on. Activating one makes the same `DocumentAction.toggleChecklistEdit` a tap on the gutter makes,
through the same edit primitive: one undo step, the caret left where it was, and no second
implementation to drift. The new state is announced in the note's own words ("Checked, Call Ravi").

**VoiceOver is told the state, not the glyph** (`StructuredTextExport.spokenText`, 2026-08-21). The
body's accessibility value used to be the note with every marker stripped, so `☐ Call Ravi` and
`☑ Call Ravi` read identically and a bullet read as a paragraph — state carried by a drawn mark and
nothing else, which the Color rule below forbids. Each item now names itself: "Bullet, Eggs",
"Unchecked, Call Ravi", "Checked, Book hotel". A number reads as its own ordinal, a heading as its
words, and a table as its cells rather than the pipes it is stored in.

| Role | Type |
|---|---|
| Heading (`# `) | `.title2` semibold |
| Subheading (`## `) | `.headline` — body size, heavier |
| Body, list items | `.body` |
| Bullet / number / checkbox marker | `.body` — the line's own font, `TextSecondary` |

- Size carries *heading*, weight carries *subheading*. Two large sizes two points apart at the same
  weight read as one structure, which makes the choice between them meaningless.
- A heading and a subheading get space **above** them (0.75 / 0.55 of the body line height, so it
  tracks Dynamic Type), never on the first line. A section break has to be visible as a break.
- Drawn gutter markers align to the text **baseline**, not to the middle of the line fragment — the
  fragment carries the paragraph's line spacing underneath the text, so a centred marker rides low.
- **A marker is one colour: `TextSecondary`.** Bullet, number, and the ring of an unticked circle all
  use the semantic secondary token — quieter than the sentence, never faint. No custom alphas: the
  number was drawn at 70% of the body colour and the empty box at 55%, which put the box at 3.75:1 on
  Light canvas, below the 4.5:1 §6 requires of every glyph, and 5.7:1 in Dark. Secondary is 6.3:1
  Light / 8.5:1 Dark. A ticked circle is the only marker drawn in `Accent` — the tick is a *state*, and
  it is the one thing in the gutter worth looking at.
- **Weak markers read as small markers.** The complaint that list type "looks smaller" than prose was
  measured and is false — a list line is the same 17pt body (see below). What was actually wrong was
  contrast. Fix a faint marker with colour; **never** by enlarging it independently of the line, which
  breaks the one-definition rule below and desynchronises the gutter from Dynamic Type.
- **List items are body text.** A bullet, numbered, or checklist line uses exactly the paragraph font,
  line height, and Dynamic Type scaling — only the gutter marker differs, and it is drawn in the same
  font as the line beside it. There is one definition of a line's type,
  `StructuredTextStyle.attributes(for:)`, and the styler, the typing attributes, and the drawn marker
  all read it. A second copy is how list rows end up a size smaller than the prose around them.
- **An empty line is styled through its terminating newline, and the empty *last* line through the
  text view's typing attributes.** An empty line has no characters to carry attributes; the final one
  has no newline either, so TextKit lays it out from `typingAttributes`. Leaving those describing the
  previous line is what once left the caret sitting in the list gutter after a writer had left the
  list — a correct document, drawn wrong. Guarded by `Tests/YourlyTests/StructuredCaretTests.swift`.
- Marker glyphs are hidden with **zero advancement**, never by being nulled. A null glyph is ignored
  during layout, which collapses any line holding nothing but its marker — the line Return creates,
  and the line the Style menu styles on a blank row. Guarded by `Tests/YourlyTests/StructuredLayoutTests.swift`.

---

## 4.8 Editor — voice recording

Editor stays visible.

Bottom recording surface expands from the mic control.

Include, and only these:

- live audio level/waveform
- elapsed time
- Cancel (leading, quiet)
- Done (centre, primary circular control, labelled)

Two controls, not three. `Stop` and `Done` would trigger the identical transition — there is no
review-before-transcribe step to separate them — so the panel offers one way to end the recording
and one way to abandon it. Haptics mark start, stop, success, and failure.

The recording control can use system material/Liquid Glass treatment.

The writing surface should remain solid.

### Recording stopped unexpectedly (added 2026-08-30)

A state of this surface, not a screen of its own, and shown on both presentations of the capture —
the in-note panel and Quick Voice — from one definition (`VoiceErrorCopy`).

```text
Recording stopped unexpectedly.

What you said before it stopped is still here.

    Delete Recording        Transcribe
```

Reached only when the recorder stops without being asked: an encoder failure, or a finish nobody
requested. **Not** reached by a call, Siri, backgrounding, the duration cap, or Back — all of those
finish and transcribe as they always have, and none of them is a surprise to the person holding the
phone.

Shaped like the retained-failure state it sits beside — same two controls, same held audio, same
promise that nothing was thrown away — because from the user's side it is the same situation: there
is a recording on this iPhone and a decision to make about it. Two differences, both deliberate:

- **Transcribe**, not Retry. Nothing was attempted, so there is nothing to attempt again.
- Nothing is sent until it is tapped. A transcript arriving on its own is what made a truncated
  capture indistinguishable from a complete one.

The second line is the load-bearing one. It sets the expectation *before* the transcript is read —
that what comes back stops where the recording stopped, not where the speaker did.

---

## 4.9 Editor — transcribing

After Done:

- recording UI collapses
- show small `Transcribing…` state
- preserve insertion anchor
- prevent conflicting edit behavior only as much as required for deterministic insertion
- insert returned text
- resume normal editing

Avoid a modal transcript preview.

---

## 4.10 Swipe delete

Use native destructive swipe styling.

After delete:

`Note deleted                    Undo`

Keep feedback small and temporary. The banner is `UndoBanner` → `DSFeedbackBanner` (B2): flat
`surfaceSubtle`, neutral text, a 44-pt Undo, and only a whisper of shadow because it floats.

---

## 4.11 Settings

```text
Settings

PRIVACY

Lock with Face ID                  [toggle]


ABOUT

Privacy                              >
About As Told                      >
Version 1.1.0
```

No appearance setting in V1 because appearance follows system.

**Current presentation (B4, 2026-11-24 — supersedes the sketch above):** sections Appearance, Lock,
iCloud, About. Each section label is `SettingsSectionHeader` → `DSSectionHeader` alone (sentence case,
neutral, no tile — the filled accent tiles are gone), 32 pt above it and 8 below. Rows are
`SettingsRow`: at least 44 pt, touching their `SettingsSeparator` hairlines, value in `textSecondary`,
`SettingsChevron` in `textSecondary` (hidden from VoiceOver); at accessibility sizes the value moves
under the label. Navigating rows use `DSRowPressStyle`. Switches are native `Toggle`s with their own
label (never `Toggle("")` + `labelsHidden`), tinted `switchOn` (`#171717` / `#7A7A7A`) — **not**
`accent`, which is near-white in dark mode and hid the white knob, so an on switch read as a white pill
(fixed 2026-12-08). The iCloud / conflict-copy actions are
`DSTextButtonStyle` (Delete This Copy in the `destructive` role). Recently Deleted is **not** in Settings
(moved 2026-12-08): it is a library row — trash glyph in `textSecondary`, title, count, chevron — at the
foot of the iPhone library and the Mac sidebar's pinned rows, shown only while it holds a note. Its page
reuses the library's note rows with a `caption` "N days left" line; iPhone rows offer Restore on a
leading swipe and Delete Now on a trailing swipe (and a tap asks which); Mac rows have a Restore button
and Delete Now in their menu. Delete Now and Delete All are always confirmed.
Evidence: `docs/research/as-told-design-audit/PHASE_B4_VOICE_SETTINGS_SHEETS.md`.

---

## 4.12 Locked state

Keep it on the app canvas, with the mark and the name.

- Face ID or Touch ID: Apple's authentication prompt, with Cancel. If that prompt is canceled, the lock screen stays up and offers Unlock.
- No Face ID or Touch ID: a six-digit code on this screen. Cancel before a code is saved turns the lock off. Once a code is saved, opening the app asks for it. Do not present the system passcode page.
- Do not show blurred readable note text behind it.
- Presentation (B4, 2026-11-24): the code pad picks the largest arrangement that fits — mark and name
  on a tall phone, the feather alone on a small one, no mark and a scroll view at accessibility sizes —
  so nothing runs under the status bar or off the bottom. A wrong code or a wait is shown in primary
  ink behind a neutral `exclamationmark.circle`, with tabular digits, and is announced once to
  VoiceOver; keys draw `controlDisabled` while a wait disables them. Unlock (device authentication) is
  `DSPrimaryButtonStyle`. None of this changes how a lock opens.

---

# 5. Color system

## 5.1 Implementation rule

Use **semantic tokens**, not direct color names in feature code.

Good:

- `Color.ds.canvas`
- `Color.ds.textPrimary`
- `Color.ds.textSecondary`

Avoid:

- `Color(hex: "#F8F7F4")` scattered across views
- `gray500`
- `darkGray`

Use adaptive Asset Catalog colors or dynamic system colors.

## 5.2 Reference palette

**Monochrome + Purposeful Accents** (locked 2026-11-08). Values as of Phase B1 (2026-11-12); the asset
catalog is the source of truth, `DesignSystemTokenTests` re-measures contrast, and the full table with
Increase Contrast variants and measurements is in
`docs/research/as-told-design-audit/PHASE_B1_DESIGN_FOUNDATION.md` §2.

| Token | Light | Dark | Role |
|---|---|---|---|
| `canvas`, `groupedCanvas` | `#FFFFFF` | `#000000` | Writing ground; list ground |
| `surface` (`SurfaceElevated`) | `#FFFFFF` | `#171717` | Grouped period surface, cards |
| `surfaceSubtle` | `#F5F5F5` | `#171717` | Banners, wells, pressed rows |
| `selection` | `#EDEDED` | `#2A2A2A` | Selected row / control fill |
| `separator`, `border` | `#E6E6E6` | `#303030` | Row hairlines; surface outlines |
| `textPrimary` | `#000000` | `#FFFFFF` | Content, titles |
| `textSecondary` | `#6B6B6B` | `#A3A3A3` | **All** readable supporting text |
| `textTertiary` | `#A3A3A3` | `#707070` | **Legacy** — not for new text (2.52:1 on white) |
| `controlDisabled` | `#8E8E8E` | `#707070` | Disabled glyphs/labels, with `.disabled` |
| `destructive` | `#B3261E` | `#FF6B60` | Delete / Remove (system red fails 4.5:1 on white) |
| `accent` / `onAccent` | `#171717` / `#FAFAFA` | `#F5F5F5` / `#171717` | Graphite ink: toggles, selection, primary button |
| `link` | `#2B5C8F` | `#8DB5E2` | Links (always underlined) |
| `iconCalendar` (sage) | `#4E8A76` | `#86BCA9` | Calendar glyph only |
| `iconCompose` (slate) | `#314D63` | `#8AA9BE` | New Note / New Folder glyph only |
| `iconProfile` (terracotta) | `#BE6E52` | `#D99C84` | Profile / Settings glyph only |
| `iconVoice` (violet) | `#6B5E93` | `#A99BD1` | Voice glyph only |

**Accent policy:** an accent may colour a control's glyph when the colour identifies that control's
function. It may not colour text, rows, backgrounds, section labels, or decorative tiles. Code syntax
colours (`code*`) are a separate concern.

**On the Mac (B6, 2026-11-24):** folder and note rows use the neutral `MacRowGlyph` (`textSecondary`);
`MacTint` keeps only the four function accents for glyphs (the "+" controls, the toolbar mic, the
Calendar and Settings glyphs at the sidebar foot, the start cards). Page headers have no tile.
Hover, press and selection plates are neutral `selection`; a selected writing-toolbar control is the
B5 `accent` plate; custom controls with keyboard focus draw a 2-pt `accent` ring. See
`docs/research/as-told-design-audit/PHASE_B6_MACOS.md`.

### Native semantic preference

Where native colors provide better behavior, prefer:

- `Color.primary`
- `Color.secondary`
- system red
- system materials
- system separator semantics

The warm canvas/accent should be custom adaptive tokens.

---

# 6. Typography

## 6.1 Font family

System San Francisco / SwiftUI system typography.

Do not introduce a custom font in V1.

## 6.2 Type roles

Use Dynamic Type-backed semantic styles (`Font.ds.*`). One role table serves both platforms; macOS text
styles have their own sizes (largeTitle 26, title3 15, body 13, subheadline 11).

| Token | iPhone | Mac | Usage |
|---|---|---|---|
| `pageTitle` (`homeTitle`) | 34 Bold | 26 Bold | Today, month, page headers |
| `groupTitle` | 20 Semibold | 15 Semibold | Period or day heading |
| `sectionLabel` | 15 Semibold | 11 Semibold | Sentence-case label above rows/settings |
| `noteTitle` | 17 Semibold | 13 Semibold | Row title — a name the writer chose |
| `noteBody` | 17 Regular | 13 Regular | Excerpt of an **untitled** row — the whole row (§4.3) |
| `preview` / `supporting` | 15 Regular | 11 Regular | Excerpt under a title; banner and settings text |
| `editorTitle` | **28 Semibold** | 26 Bold (title field) | Optional note title — one step above the H1 |
| `editorBody` | 17 Regular | 13 Regular | Main writing |
| `dateLabel` | 12 Semibold | 10 Semibold | Top date |
| `caption` | 12 Regular | 10 Regular | Low-level metadata |
| `action` | 17 Semibold | 13 Semibold | Primary button label |
| `textAction` | 15 Semibold | 11 Semibold | Quiet text action (Undo, Retry) |
| `code` | Monospaced body | Monospaced body | Code blocks |
| `timer` | Body, tabular digits | Same | Recording timers, changing counts |
| `wordmark` | Serif largeTitle | Same | Brand wordmark **only** |

Headings inside a note stay `.title2` semibold (H1) and `.headline` (subheading). Capped scaling for
glyphs and display titles: `dsScaledFont(size:relativeTo:maxSize:)`.

### Editor line rhythm

Target visual line height around 1.35–1.45× font size.

Use readable paragraph spacing; do not compress the body to fit more content.

### Date label

Small uppercase is acceptable if legibility remains good.

Do not manually letter-space aggressively.

---

# 7. Spacing tokens

4-point foundation.

```text
space.1  = 4
space.2  = 8
space.3  = 12
space.4  = 16
space.5  = 20
space.6  = 24
space.8  = 32
space.10 = 40
space.12 = 48
space.16 = 64
```

### Screen margin

Default horizontal content margin:

- 20 pt Home
- test 20–24 pt Editor depending on device width

### Vertical rhythm

Prefer larger gaps between conceptual note entries over visible container chrome.

---

# 8. Radius tokens

Use only where controls/sheets require shape.

```text
radius.control = 6    (Mac controls)
radius.small   = 8
radius.medium  = 12   (banners, wells, cards, primary button)
radius.large   = 18   (sheets)
radius.pill    = Capsule()
```

`xl` (24) was removed in Phase B1; nothing used it.

Do not wrap every note in `radius.large`.

---

# 9. Iconography

Use SF Symbols for system actions.

Preferred symbol families:

- `plus`
- `mic`
- `calendar`
- `magnifyingglass`
- `ellipsis`
- `chevron.left`
- `trash`
- `xmark`
- `checkmark`
- `faceid`
- `lock`

### Rules

- no emoji
- no Font Awesome
- no mixed icon libraries
- symbols should inherit appropriate text/control weight
- interactive icons have >= 44×44 pt hit region even if glyph is smaller

---

# 10. Materials / Liquid Glass

Use modern system material for **controls and navigation**, not content.

Good candidates:

- New Note control
- mic control
- expanded recording surface
- sheet/nav controls

Do not:

- place every note inside a glass card
- put the entire editor on glass
- layer multiple decorative glass surfaces

The content plane should remain calm and opaque.

---

# 11. Shadows

Default: none.

If needed for a floating control:

- extremely subtle
- system-like
- only enough to separate from content

Depth should come primarily from material, hierarchy, and motion.

---

# 12. Motion

Do not hardcode web-style animation timing everywhere. Prefer SwiftUI transitions/springs.

Reference categories:

| Token | Feel | Use |
|---|---|---|
| `motion.fast` | ~150–180 ms | opacity/control state |
| `motion.standard` | ~220–280 ms | small transitions |
| `motion.spring` | native spring | mic expansion, sheet-like transforms |

### Reduce Motion

Respect user preference.

Replace large movement with opacity/state changes where appropriate.

---

# 13. Haptics

Use selectively.

| Event | Feedback |
|---|---|
| Mic start | light |
| Mic Done | light/soft |
| Delete | light |
| Successful significant state | subtle |
| Error | notification/error |
| Every normal tap | none |

SwiftUI sensory feedback is preferred where deployment target supports it.

---

# 14. Accessibility

Required from first implementation.

### Automated audit (enforced)

UI tests run Apple's `performAccessibilityAudit` on Home and Profile, scoped to **hit-region size**
and **sufficient element descriptions** — both must pass. Note rows, search results, and date headers
carry explicit VoiceOver labels/traits; decorative elements (separators, spacers, the avatar disc) are
`accessibilityHidden`. Contrast and Dynamic-Type audits are logged but not gated: the muted
secondary/tertiary greys are a deliberate "Quiet Editorial" choice (tuned darker for readability), and
some contrast flags come from text scrolling under the translucent search bar.

### Dynamic Type

- all text scales
- editor remains usable at accessibility sizes
- controls do not overlap

### VoiceOver

Every icon action has a clear label:

- `New note`
- `Start recording`
- `Stop recording`
- `Open calendar`
- `Delete note`

### Contrast

Review both themes.

### Touch targets

At least ~44×44 pt for primary controls.

### Reduce Motion

Supported.

### Color

Never use only a dot color/state without another accessible label/trait when state must be understood.

---

# 15. Theme behavior

## Table card (reading a note)

A table that arrived by paste is *read* as a table and *written* as its source. The card is the reading
half — see `docs/02-features.md` and RULES.md §7.

Editorial, not spreadsheet. The point of reference is a table set in a book, not a grid in a
spreadsheet: what separates two columns is the space between them.

| Element | Treatment |
|---|---|
| Container | `SurfaceElevated`, 12 pt corner radius, hairline border at `TextTertiary` 35% |
| Heading row | body size / semibold, `TextPrimary`, over a `TextPrimary` 4.5% tint |
| Rule under headings | one hairline, full card width |
| Rows | body size, `TextPrimary`, hairline separators between rows — **no zebra striping** |
| Vertical rules | none, ever |
| Cell padding | 10 pt vertical, 14 pt from the card edge, 14 pt between columns |
| Column widths | measured from the cells, slack shared in the same proportion — never equal shares |
| Alignment | left, except a column whose every value is a quantity, which is right-aligned |
| Wrapping | cells wrap; only a *preview* truncates, and only because the full grid is one tap away |
| Preview footer | footnote, "9 rows · 7 columns" at `TextSecondary`, "View Table ›" at `Accent` |
| Air around the card | 10 pt above and below, inside the space the note reserves for it |

Never on the card: pipes, a delimiter row, a caret, sorting, resizing, or any control at all. A card that
can be typed into has become the spreadsheet RULES.md §7 excludes.

**When a card gives way to its source (amended 2026-08-23).** Only the block the caret is inside. Not
"whenever the keyboard is up" — that made one edit anywhere turn every table and code block in the note
into raw syntax at once, which is how a long note came to look broken while someone added a sentence to
the end of it.

| The caret is… | This table | Other tables and code blocks |
|---|---|---|
| nowhere (reading) | card | card |
| in prose elsewhere | **card** | **card** |
| inside this table | source | **card** |
| spanning the whole note | source | source |

The caret's position **on screen** is held across the height change, so a block changing shape above the
caret does not move the words out from under the writer's finger.

**The source, while the caret is in it (added 2026-08-23).** It is the note's own characters, in the body
font, under the same quiet container the card used — nothing is re-spaced and nothing is aligned. The
pipes recede to `TextSecondary` so the words carry the line, and **the delimiter row is not drawn at
all**: its glyphs are hidden and its line keeps no height, so the source the writer edits is the header
and the rows, with no rule of dashes cutting it in half. The characters stay in `body` (RULES.md §7), so
copy and search are unchanged — and because the line cannot be seen, the caret is never left on it, and
Backspace at the start of the first row joins that row to the header rather than to something invisible.

## Links (added 2026-08-23 — V2 Phase 1)

A link reads as a destination without turning a page of writing into a web page.

| Element | Treatment |
|---|---|
| Colour | `Color.ds.link` — a muted ink blue, **not** browser blue, and clearly not body ink. Light `#2B5C8F`, Dark `#8DB5E2` (was graphite `#404040`/`#C4C4C4` until 2026-12-08, which read as plain text) |
| Measured contrast | 6.9:1 on `Canvas`, 5.9:1 on `SelectionFill` (Light); 9.8:1 / 6.7:1 (Dark) |
| Underline | **always** (2026-12-08). It used to appear only under Differentiate Without Color, and without it a link looked like any other words |
| VoiceOver | "Link, «the words»" for a web address, "Email, …" for a mailbox, "Phone, …" for a number (`StructuredTextExport.spokenText`; mail and phone added 2026-12-12) |
| Bare vs labelled | identical treatment — a reader never learns how the note stored it |
| What opens | a written `http(s)` URL, a written email address (`ada@astold.app`), or a phone number written as one (`+1 415 555 2671`, `(415) 555-2671`, `415-555-2671`). A bare run of digits stays words |
| Tap / click | opens, reading or writing (2026-12-08). A web address opens in the browser, an email in Mail, a number in Phone. A tap/click while the caret is already inside that link moves the caret; a selection or double-click still selects; Mac Option-click places the caret; ⌘-click always opens |
| Mac pointer | pointing hand over a link; tooltip shows the address or number |
| Edit menu | iPhone long-press and Mac right-click on a link add **Open Link** and **Copy Link** |

Colour is never the only signal: the underline and the VoiceOver announcement are the other two,
which is what keeps this inside the §4 rule that state is never carried by a mark alone.

## Note header (navigation bar)

Three things, and the platform's own bar to hold them (changed 2026-08-26 — the date was inside the
scrolling page until then; see `RULES.md` §4).

| Element | Placement | Treatment |
|---|---|---|
| Back | `.topBarLeading` | chevron + where it goes ("Notes" / "Search" / "Calendar" — `EditorOrigin`), `Accent` |
| Date | `.principal` | `updatedAt`, reader's locale, long date + short time ("August 24, 2026 at 10:16"), `Font.ds.caption`, `TextSecondary` (B3, 2026-11-12; was `.footnote` / `TextTertiary` at 2.52:1), one line |
| Share | `.topBarTrailing` | `square.and.arrow.up`, `Accent`, opens the **system** sheet |

- `.principal` rather than spacers: the date is centred on the **screen**, so it does not drift as
  Back's word changes length.
- Share is **visible and disabled** on an empty note. A control that appears as the first character is
  typed is the header moving while somebody writes.
- Share stays present while reading **and** while editing.
- No `…`. No second timestamp — the date is drawn here and nowhere else.
- The **title** still lives in the scrolling page, above the first line of body. Only the date moved.

## Code block card (reading a note)

The mirror of the table card, and for the same reason: fences are how the note *stores* code, and a
reader should never have to look past them.

| Element | Treatment |
|---|---|
| Container | `Color.ds.codeSurface` — Light `#EFEDE6`, Dark `#1C1D20` — 12 pt corner radius |
| Code | `UIFont.monospacedSystemFont` at 92% of body size, Dynamic Type applies, `TextPrimary` |
| Long lines | **scroll horizontally**; they never wrap — a wrapped line of code is a different line. A clearly horizontal drag over the card scrolls it, on **code and preformatted cards alike** (`CardPanRule`, 2026-08-25 — first built for preformatted only, which left a wide code card drawing an indicator no finger could move). Ties go to the note: anything not clearly sideways scrolls the page as usual |
| Indentation | exact, including tabs and blank lines |
| Header | language name at `TextSecondary` (**only** when the fence named one), **Copy Code** at `Accent` |
| Copy Code | copies the code **without** its fences, and confirms with "Copied" for ~1.6 s |
| Preformatted | a fence naming `text` is the **same card**, headed **Plain text** with **Copy Text**, and never syntax-coloured (added 2026-08-25) |
| Selection | **not** selectable in place — the card is inert except Copy Code, so a tap reaches the source underneath and puts the caret in the code. Selecting part of a block means tapping into it |
| Air around the card | 10 pt above and below |
| Editing | the card goes; the fenced source returns, monospaced, on the same quiet ground |

Never on the card: a run button, a console, a caret, or any edit mode. Never on a preformatted card:
anything that redraws or interprets the drawing — no shapes, no arrows As Told generated, no colours per
box, no Mermaid.

**Syntax colour (added 2026-08-24).** Only inside the rendered card, and only when the fence *named* a
language As Told knows — a language is never inferred from the code, and an unknown one is drawn in
`TextPrimary` exactly as before. Five tokens, each measured against `codeSurface` rather than the
canvas, because that is the ground it is read on:

| Token | Light | Dark | On `codeSurface` |
|---|---|---|---|
| Keyword | `#7A2E4E` | `#E3A0BE` | 7.7:1 / 8.1:1 |
| String | `#2F6042` | `#9CC9A4` | 6.2:1 / 9.1:1 |
| Comment | `#6B6459` | `#9A948A` | 5.0:1 / 5.6:1 |
| Number | `#8A4B1F` | `#E0A579` | 5.8:1 / 7.9:1 |
| Type / call | `#3A4E8C` | `#A8B8E8` | 6.8:1 / 8.6:1 |

The comment is the quietest on purpose and still clears the 4.5:1 floor every glyph in this app clears:
recede, do not disappear. No token pair is closer than ΔE 26, so the five read as five colours rather
than as one palette smeared across a block. The **label** shows the source's language in the reader's
spelling (`sql` → `SQL`); a block that named no language shows no label at all — never "Plain text".

Editing is unchanged: the card goes, the fenced source returns in one colour. There is no
syntax-aware editing surface, and there will not be one (RULES.md §7).

## User-selectable (Profile → Settings → Theme)

Appearance is chosen by the user: **Light / Dark / Use device settings** (default). The choice is
persisted (`ThemeStore`) and applied at the app root via `preferredColorScheme(theme.colorScheme)`
(`nil` for "Use device settings", so iOS still decides in that mode).

```swift
// Applied once, at the app root, driven by the user's Theme choice:
.preferredColorScheme(themeStore.colorScheme)   // .light / .dark / nil
```

Do not scatter `.preferredColorScheme` inside feature views — the root owns it.

Custom colors are adaptive assets (Light + Dark values).

### Testing matrix

Every major screen:

- Light
- Dark
- Light + large type
- Dark + large type
- Reduce Motion
- VoiceOver pass

---

# 16. Component inventory

Keep components small.

```text
AppMark
DSPrimaryButtonStyle   DSTextButtonStyle   DSIconButtonStyle   DSRowPressStyle
DSSectionHeader        DSSheetHeader       DSFeedbackBanner (UndoBanner, SaveFailureBanner)
SettingsSectionHeader  SettingsRow         SettingsSeparator
NoteRow
DateGroupHeader
EditorDateLabel
PlainTitleField
PlainBodyEditor
VoiceButton
RecordingControl
TranscribingIndicator
PrivacyCover
LockView
```

The shared styles and components (B2, 2026-11-12) are specified in
`docs/research/as-told-design-audit/PHASE_B2_COMPONENTS.md`.

Avoid building a large generic component library before screens exist.

---

# 17. Premium quality checklist

A screen is not complete merely because it matches a mockup.

Review:

- Is any element unnecessary?
- Does spacing feel intentional?
- Are controls aligned to optical rather than arbitrary geometry?
- Does Dark Mode feel authored?
- Does keyboard appearance feel native?
- Do transitions preserve context?
- Does haptic feedback add information?
- Can the core action happen immediately?
- Does the screen still work at large text sizes?
- Are there any fake emojis or inconsistent icons?
- Are we using a card simply because it was easy?
- Does the interface disappear once the user starts writing?
