# Feature inventory and coverage

Status: COMPLETE
Scope: bounded documented/static inventory with explicit behavioral dispositions; not an exhaustive visible-menu survey.
Target: Notes 4.13 (3146.141.6), macOS 26.6.2 (25G83).
Owner: coordinator. Finalized 2026-10-24.

The 12 baseline categories cover the ten planned experiments and integrations discovery. All have an owner and a reason in `experiments/coverage.csv`. Zero behavioral categories are complete; none is marked absent from the product.

| ID | Category | Protocol | Behavioral status |
|---|---|---|---|
| FT-01 | Create/edit/reopen | EXP-01 | BLOCKED |
| FT-02 | Sidebar/list/editor navigation | EXP-02 | BLOCKED |
| FT-03 | Search | EXP-04 | BLOCKED |
| FT-04 | Attachments | EXP-05 | BLOCKED |
| FT-05 | Rich text and paste | EXP-03 | BLOCKED |
| FT-06 | Lists/checklists/tables | EXP-03 | BLOCKED |
| FT-07 | Storage mapping | EXP-06 | BLOCKED |
| FT-08 | Folders/pin/tag/delete/recover | EXP-09 | BLOCKED |
| FT-09 | Offline and sync | EXP-07 | BLOCKED |
| FT-10 | Sharing/concurrent editing | EXP-08 | BLOCKED |
| FT-11 | Performance/relaunch | EXP-10 | BLOCKED |
| FT-12 | System integrations/advanced features | DISCOVER | BLOCKED |

## Evidence-backed feature map

| Feature group | Evidence/findings | What this establishes |
|---|---|---|
| Title/autosave/local accounts | F-SS-01/F-SS-06 | Published behavior and account distinction |
| Styles, lists, tables, note links | F-D2-01–04; F-006/F-008 | Documentation plus scripting/resource declarations |
| Search, Smart Folders, tags | F-SS-02/03; F-D3-02 | Documented matching surfaces and organization |
| Attachments and Markdown transfer | F-D2-05/F-D3-03/F-D4-03; F-007/F-013 | Documentation, import-loss caveat, menu/type declarations |
| Audio and Math Results | F-D2-06/F-D3-04; F-007/F-013 | Published prerequisites and resource/type candidates |
| Locking and copies | F-D3-01/F-D4-02/F-D5-01 | Eligibility, copy boundary and older published security design |
| Sync/collaboration | F-SS-04/05 | Documented prerequisites; no algorithm evidence |
| Keyboard/integrations | F-D4-01; F-004/F-014 | Published shortcuts and extension/URL declarations |

Subfeatures remain within the baseline categories rather than inflating completion counts. Actual toolbar/menu visibility, disabled/error states, account-specific availability and layout are unknown. New observed features would expand this inventory only in a separate isolated environment. See docs/13–16 for detailed maps.

