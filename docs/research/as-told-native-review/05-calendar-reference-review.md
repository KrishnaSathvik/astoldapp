# Calendar reference review

Reviewed repository: [kargulstudio/calender-app-design](https://github.com/kargulstudio/calender-app-design). Pinned commit: [b4a9e8bb927724cf69ba34013b221114ab9456c3](https://github.com/kargulstudio/calender-app-design/commit/b4a9e8bb927724cf69ba34013b221114ab9456c3), default main HEAD returned by GitHub during this review, authored 2026-10-26. Read README, LICENSE, recursive tree and relevant sources through the GitHub connector.

README describes a React 19 / Next.js 16 browser prototype with Zustand/localStorage, Tailwind, Radix/shadcn and next-themes. This is not a native notes architecture or backend durability example. No dependency or asset was imported into As Told.

## Live inspection versus source

OBSERVED: navigation to [live site](https://calender-app-design.vercel.app/time-off) showed Time off, November 2026, a week grid, selected November 10, sidebar, leave statistics and requests. Clicking Month changed to a six-row month grid with item previews. Opening the synthetic Personal matters item displayed its date/time and Edit/Duplicate/Delete popover; Escape dismissed it. At 390×844, the month uses small dots instead of chips and the tab says “3 days.” [Captured mobile viewport](evidence/calendar-mobile.png) was visually inspected: faint weekday labels, a dense header and a tall fixed six-row month are visible. This is a narrow live sample, not an accessibility audit or proof of the deployed commit. Live deployment SHA was not exposed/verified.

No events were created, moved or deleted. Dark mode, search-to-item focus, overflow interaction and keyboard-only operation were reviewed in source, not functionally certified. The initial screenshot destination in /private/tmp was denied by the browser tool's allowed roots; saving in this review succeeded.

## Pattern assessment

All source paths below are relative to the pinned repository. [Browse pinned source](https://github.com/kargulstudio/calender-app-design/tree/b4a9e8bb927724cf69ba34013b221114ab9456c3/src).

| Pattern / files | Evidence and caveat | Decision for As Told |
|---|---|---|
| Shell: `components/shell/app-shell.tsx`, `sidebar.tsx` | Flexible main area with separate sidebar; native-like navigation labels. Full page adds a stats column and request table. | KEEP As Told two panels. Skip account/workspace/HR controls and third-column stats. |
| Header: `components/calendar/calendar-header.tsx` | Period title/subtitle, Today, previous/next and day/week/month tabs. Desktop segments have fixed geometry; title truncates. | ADAPT Today on iPhone if it fits; Mac already has it. Keep native layout, no fixed pixel segment widths or extra view modes. |
| Month: `month-view.tsx` | Local day-key grouping, six rows, MAX_CHIPS=3, overflow routes to day; mobile dots and day drill-down. | KEEP As Told dots + exact spoken counts + separate selected-day list. DEFER in-cell note previews; they add duplication and narrow-width truncation. |
| Day/week: `calendar.tsx`, `time-grid.tsx`, `layout.ts` | Timed events, overlap columns, now-line, all-day lane, pointer create/move/resize; phone week becomes three days. | SKIP scheduling semantics. Notes have createdAt, not duration, rescheduling or all-day status. No timed grid port. |
| Today/selection: `month-view.tsx`, `time-grid.tsx`, `hooks/use-today.ts` | Separate selected and today state; date source refreshes every 30 seconds. | KEEP native ring/fill and accessibility value. ADAPT refresh intent using native day/timezone/activation notifications; no 30-second polling required. |
| Detail: `event-popover.tsx` | Origin-anchored popover, max-width constrained, collision padding; explicit actions. Automatic open focus is prevented. | KEEP direct note opening and native menus. DEFER preview popovers unless a navigation need is demonstrated; verify focus before borrowing popover behavior. |
| Search: `shell/global-search.tsx`, `stores/calendar-store.ts`, `time-grid.tsx` | Palette selects event/date, routes to calendar and timed grid scrolls/highlights focused event. Month view has no equivalent focusEventId consumption in reviewed source. | KEEP direct UUID-based note opening. ADAPT focus restoration principle only. Do not copy an unverified pulse or palette. |
| Tokens: `app/globals.css` | Light/dark semantic variables, event color pairs, reduced-motion rules; light dayname #c2c2c2 and section #b8b8b8. | KEEP As Told SF/fonts/colors/feather. Faint labels are a warning for contrast review, not a recommended palette. No gradient badges. |
| Responsive sizing | Header wraps on mobile, tabs become equal thirds; popover is 300px with viewport cap; time grid retains minimum columns/horizontal overflow. | ADAPT constraint-aware sizing concept where a native defect exists; do not import fixed widths, fixed 6-week height or truncated long localized labels. |
| Keyboard: `shell/keyboard-shortcuts.tsx` | Typing guards and dialog/menu guards for single-key navigation; native input undo remains local. Day/week/month shortcuts and event delete exist. | ADAPT context-scoping as a validation criterion. Existing focused native commands are better suited; no global letter shortcuts while writing. |
| Dates: `lib/dates.ts` | Local YYYY-MM-DD keys, calendar day/month increments and month-end clamping; weekStartsOn 0/1. English month/weekday arrays; some helpers divide milliseconds by 86400000. | KEEP Foundation Calendar/date interval helpers and localized symbols. Translate no date code now: As Told already has stronger locale/week-start support for its use case. |
| State: `stores/calendar-store.ts`, `stores/app-store.ts` | Separate app data, transient calendar navigation and overlay state; data persistence via localStorage middleware. | KEEP per-window MacNavigation and shared local SwiftData. No singleton browser store port; no localStorage durability analogy. |

## License and attribution

[LICENSE at reviewed commit](https://github.com/kargulstudio/calender-app-design/blob/b4a9e8bb927724cf69ba34013b221114ab9456c3/LICENSE) is MIT, copyright 2026 Kargul Studio, and requires the copyright and permission notice with copies/substantial portions. This review reuses ideas only and links sources; it copies no implementation/assets into the apps. If future work reuses source or assets, retain the license notice in the distributed attribution materials and check separately licensed dependencies/fonts/assets rather than assuming the repository notice covers them all. Preserve As Told branding.
