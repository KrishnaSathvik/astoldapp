# Integrations and transfer surfaces

Status: COMPLETE
Scope: bounded static/documented integration map; all operational tests remain blocked.
Target: Notes 4.13 (3146.141.6), macOS 26.6.2 (25G83).
Owner: coordinator. Finalized 2026-10-24.

F-004/E-002 identifies Intents, Spotlight, Share, Quick Look and WidgetKit declarations. The Quick Look metadata names the Notes archive type; the Intents metadata names create/append/search intents. F-014/E-008 declares `notes` and `applenotes` schemes. No URL syntax, callback or extension operation was tested.

F-012/F-013 map document handlers and imported/exported UTIs. Exported type declarations define types, not necessarily user-facing export commands. F-D2-05 documents Markdown import/export and other formats; F-D4-03 identifies unsupported ENEX content omission. Markdown/PDF full-fidelity round trips are not established. Detailed maps are in docs/13 and docs/16.

F-D2-06 documents audio prerequisites; its device-language list is not a recognition-accuracy test or proof of universal inability to recognize Hindi/Telugu. F-D3-03 documents account restrictions for attachments. No microphone, clipboard, app extension, account or user content was accessed.

Future probes require isolation: synthetic imports/exports with loss accounting; Share/Quick Look/Spotlight/intent flows; deep-link validation; keyboard/VoiceOver labels and order. One UI owner at a time. No personal exports or real-contact invitations.

