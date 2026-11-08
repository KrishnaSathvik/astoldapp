raise SystemExit("Historical batch assembler is disabled: rerunning would overwrite later research. Read its source for provenance.")
"""Assemble session-001 from retained discovery and reviewed worker proposals."""
from pathlib import Path
import json,csv
root=Path(__file__).resolve().parents[1]
def read(p):return json.loads((root/p).read_text())
def register(name,rows):
 p=root/'registers'/f'{name}.json';d=json.loads(p.read_text());d['records']=rows;p.write_text(json.dumps(d,indent=2)+'\n')
r=read('evidence/session-001/bounded-discovery.json');s=read('evidence/session-001/static-structure.json');proposal=read('drafts/search-sync/proposed-registers.json');target=f"Notes 4.13 (3146.141.6); SHA256 {r['target']['executable_sha256']}";session='session-001'
evidence=[]
for i,(file,operation,coverage) in enumerate([
 ('bounded-discovery.json','sw_vers; uname -m; plistlib Info.plist; hashlib.sha256 executable; file; otool -L; codesign -d --entitlements :-; codesign -dv; rea --help; Path.rglob bundle files','Host, app identity, binary architectures, bundle file inventory; tool failures retained'),
 ('static-structure.json','Python struct parsing of fat headers and LC_LOAD_DYLIB-family commands; plistlib nested Info.plist','Both executable slices; declared dependencies and bundle extension metadata'),
 ('readiness.json','rea doctor --provider ghidra --json; file --version, with 20-second subprocess timeouts','Bounded provider readiness probe, not absence proof')],1):
 p=root/'evidence/session-001'/file
 if p.exists():
  d=json.loads(p.read_text());evidence.append(dict(id=f'E-{i:03}',kind='local-static-and-tool-output',session=session,target=target,tool_version='macOS 26.6.2 built-in tools; Python 3.14; installed REA package 6.7.0; exact executable tool versions partly unverified',operation=operation,timestamp=d['timestamp'],raw_path=f'evidence/session-001/{file}',locator='JSON keys operations, target, bundle_paths, slices, component_plists as applicable',coverage=coverage,limitations='No Notes process/UI/store inspection. Static metadata does not prove runtime use. Timeouts reflect this invocation only; custom parser not independently cross-checked with otool.'))
findings=[]
def finding(n,cls,claim,ids,probe):findings.append(dict(id=f'F-{n:03}',classification=cls,claim=claim,scope=target,evidence_ids=ids,source_ids=[],alternatives=[],next_probe=probe))
finding(1,'observed','sw_vers reports macOS 26.6.2 build 25G83; uname -m reports arm64.',['E-001'],'Record locale, display geometry and isolated account before UI survey.')
finding(2,'static-supported','/System/Applications/Notes.app Info.plist identifies com.apple.Notes, version 4.13, build 3146.141.6. file identifies x86_64 and arm64e executable slices.',['E-001'],'Recheck executable hash when resuming.')
finding(3,'static-supported','Both parsed executable slices declare dependencies on AppKit, SwiftUI, CoreData, CloudKit, CoreSpotlight, NotesEditor, NotesShared and NotesUI. This establishes load-command references only.',['E-002'],'Cross-check parser with functioning otool before tracing runtime behavior.')
finding(4,'static-supported','Bundle plists declare five extensions: Intents, Spotlight indexing, sharing, Quick Look preview and WidgetKit.',['E-002'],'Test extension flows with synthetic data in an isolated account.')
finding(5,'observed','rea --help and otool -L each exceeded the bounded 12-second invocation limit; installed rea-agents package metadata reports 6.7.0.',['E-001'],'Diagnose execution readiness separately; do not upgrade based on timeout.')
findings.extend(proposal['findings']);sources=proposal['sources']
register('evidence',evidence);register('findings',findings);register('sources',sources)
questions=[('Q-001','Which isolated macOS account may be used for interactive Notes experiments?','P0','No isolated account confirmed; personal content must remain uninspected.','Confirm an isolated account before launching Notes.'),('Q-002','Can installed REA run and reach a native provider?','P1','CLI timeout; no live provider/session verified.','Review readiness.json and diagnose CLI startup without installing/upgrading.'),('Q-003','What are actual persistence, editor, index and sync mechanisms?','P1','UI baseline and isolated store are unavailable; static links are insufficient.','Complete EXP-01 then inspect an isolated consistent snapshot.'),('Q-004','Why does codesign report an invalid entitlements blob?','P1','Diagnostic warning not independently verified; no security conclusion established.','Repeat read-only signature inspection with a verified toolchain; do not change signatures.')]
register('questions',[dict(id=i,question=q,priority=p,status='OPEN',owner='coordinator',next_probe=n,blocker=b) for i,q,p,b,n in questions])
register('runs',[dict(id='R-001',experiment='P0 environment and bounded static survey',session=session,status='PARTIAL',evidence_ids=[x['id'] for x in evidence],finding_ids=[f'F-{n:03}' for n in range(1,6)],limitations='No functional experiments completed. No Notes app launch, content access, mutations or store copies.')])
blocked='Isolated test account not confirmed; Notes UI and personal store intentionally not inspected.'
p=root/'experiments/coverage.csv';rows=list(csv.DictReader(p.open()));fields=list(rows[0])
for row in rows:
 row.update(status='BLOCKED',owner='coordinator',reason=blocked)
 if row['feature_id'] in ['FT-09','FT-10']:row['reason']+=' Designated test devices/collaborator also not established.'
 if row['feature_id']=='FT-12':row['reason']+=' Extension declarations recorded in F-004; behavior remains untested.'
with p.open('w') as f:w=csv.DictWriter(f,fieldnames=fields);w.writeheader();w.writerows(rows)
for p in (root/'experiments').glob('EXP-*.md'):
 text=p.read_text().replace('Status: PLANNED','Status: BLOCKED')
 text+='\n## Session-001 disposition\n\n'+blocked+' No procedure steps executed. Next probe: confirm isolation and UI capability, then follow the procedure above.\n';p.write_text(text)
def doc(name,title,status,body):
 (root/'docs'/name).write_text(f'# {title}\n\nStatus: {status}\nTarget/session: {target} / {session}\nOwner: coordinator\n\n'+body+'\n')
doc('00-environment.md','Environment and capabilities','IN_PROGRESS',f'''F-001: host reports macOS 26.6.2 (25G83), arm64. F-002: resolved app by inspecting application-directory plists after Spotlight returned no result; target /System/Applications/Notes.app, version 4.13 (3146.141.6). Executable SHA256: `{r['target']['executable_sha256']}`. `file` reports x86_64 and arm64e. Raw record: E-001.

Installed REA package metadata: 6.7.0. CLI help exceeded 12 seconds (F-005). See E-003 for the separate provider readiness probe if recorded. Ghidra/analyzeHeadless not found on PATH; this does not prove no installation exists. No live REA MCP tools exposed in this session's catalog. Available computer-use skill requires node_repl and @oai/sky; node_repl is exposed, but package import, Accessibility and Screen Recording permissions were not probed. UI capability remains unverified.

No isolated account confirmed. Account type, locale, theme, display scale and Notes settings unknown. No screenshots, Notes UI calls, account enumeration, store reads or note mutations performed. User asked whether research would open Notes; coordinator explained this would require isolation and continued bundle/documentation work only.

`codesign` printed an invalid-entitlements-blob warning. Treat this as an unresolved tool diagnostic, not a finding that Notes has no entitlements or weakened protections (Q-004). An earlier unbounded collection was interrupted; retained bounded evidence supersedes it. Process listing was denied by the sandbox and was not escalated.

Next: establish isolated account; verify native UI access; diagnose REA separately. P0 is partial.''')
doc('01-feature-inventory.md','Feature inventory','IN_PROGRESS','''The 12 baseline categories in experiments/coverage.csv are planned test scope, not an observed menu inventory. All 12 have owners and BLOCKED dispositions; 0/12 behavioral categories completed.

Documented: autosave/title (F-SS-01), broad search/Top Hits (F-SS-02), Smart Folders (F-SS-03), collaboration/copies (F-SS-04), iCloud requirements (F-SS-05), local-account distinction (F-SS-06). Static extension declarations (F-004) provide candidates for integrations testing.

Installed menus, toolbar actions, settings, empty/error/disabled states, appearance variants and account-specific availability remain unknown. Next probe: EXP-02 in an isolated account; expand the matrix from actual observations.''')
doc('02-ui-atlas.md','UI atlas','BLOCKED',blocked+'\n\nNo screenshots or layout measurements taken. Next: EXP-02; record locale, scale, window dimensions and logical points versus pixels, then capture empty/populated, narrow/wide, light/dark and focus/selection states. Do not derive measurements from marketing screenshots.')
doc('03-workflows.md','Core workflows','BLOCKED','''F-SS-01 documents first-line titles and automatic saving (S-SS-01). No create/edit/reopen flow has been reproduced locally. All EXP-01 steps remain pending; no persistence or timing guarantee follows from documentation.

'''+blocked+' Next: create N01, edit, move focus, quit normally, reopen, verify exact marker and formatting with timestamped evidence.')
doc('04-architecture.md','Static architecture','IN_PROGRESS','''F-003 / E-002: both executable slices have 107 parsed dylib-family load commands. References include AppKit, SwiftUI, CoreData, CloudKit, CoreSpotlight and private NotesEditor, NotesShared, NotesUI frameworks. These are static dependency edges; no runtime execution or responsibility assignment was observed.

F-004 / E-002: five extension plists declare Intents, Spotlight indexing, sharing, Quick Look and WidgetKit extension points. Their principal classes and activation metadata are retained in raw evidence.

The executable is not the entire implementation. Linked system/private frameworks and shared-cache contents were not analyzed. No decompilation performed; P1 baseline is blocked. The custom load-command parser is provisional until independently cross-checked. Next: unblock otool, finish UI baseline, then select edit-to-persist, query-to-result and attachment-to-reopen traces. Do not infer CRDT/OT, editor backing representation, persistence stack or synchronization protocol from framework names.''')
doc('05-editor.md','Editor','IN_PROGRESS','''F-SS-01 / S-SS-01 documents title extraction and automatic saving. F-003 / E-002 records a NotesEditor dependency; it does not establish attributed-string storage, TextKit version or editor architecture.

EXP-03 pending: rich text, paste, undo, lists, checklists, tables and relaunch. No round-trip fidelity results. '''+blocked)
doc('06-storage.md','Storage','BLOCKED','''No Notes databases, containers or account data inspected or copied. CoreData linkage (F-003) is not proof of the live store schema or write path. F-SS-06 documents On My Mac as local, not its physical storage implementation.

Next: after isolation and baseline flow, identify the synthetic store; take a consistent read-only snapshot via SQLite backup or verified quiescent copy with WAL state. Hash and compare controlled operations. No live SQLite writes. '''+blocked)
doc('07-search.md','Search','IN_PROGRESS','''F-SS-02 / S-SS-02: Apple documents searching bodies, attachment names, PDFs, handwriting, image content and scans; account scope and Top Hits considering titles/recent edits. This is documented coverage, not a measured indexing guarantee.

F-004 records a Spotlight indexing extension; this does not establish the in-app search implementation. EXP-04 remains blocked. Next: N01–N04 title/body/duplicate/Unicode fixtures, then N08 attachment probes. Record result ordering and indexing delay with repeated trials. '''+blocked)
doc('08-sync-collaboration.md','Sync and collaboration','IN_PROGRESS','''F-SS-04 distinguishes copies from iCloud collaboration; shared folders propagate sharing to new notes and locked notes cannot be collaboratively shared (S-SS-04). F-SS-05 documents same-account and per-device Notes enablement requirements (S-SS-05). F-SS-06 describes local On My Mac notes and account-dependent feature differences (S-SS-06).

No device/account configuration inspected. No invitations or links sent. EXP-07/08 require isolated test devices and a designated collaborator. No latency/conflict evidence; algorithm and server implementation unknown. Next: establish test participants/devices before controlled offline and concurrent-edit trials.''')
doc('09-integrations.md','Integrations','IN_PROGRESS','''F-004 / E-002: extension declarations cover com.apple.intents-service, com.apple.spotlight.index, com.apple.share-services, com.apple.quicklook.preview and com.apple.widgetkit-extension. The Quick Look plist lists com.apple.notes.archive; the Intents plist lists create, append and search intent names. These declarations do not prove successful operations.

Next: test synthetic Share, Quick Look, Spotlight and intent flows under a single UI owner. Quick Note, accessibility and other advanced behavior remain unobserved. '''+blocked)
doc('10-performance.md','Performance and reliability','BLOCKED','''No Notes timing workloads run; no latency, memory or durability measurements claimed. CLI/tool timeouts are not Notes performance results.

Next: EXP-10 with a deterministic synthetic fixture, exact bytes/characters, workload, repetitions, hardware and normal relaunch. No forced crashes. '''+blocked)
doc('11-evidence-review.md','Evidence review','COMPLETE','''Scope: first-batch traceability review only; full research is incomplete.

Reviewed local records E-001/E-002 and bounded readiness E-003 when present; five local findings and six documented Apple findings. Worker proposals were merged centrally. Sources remain distinct from local evidence. No inferred architectural mechanisms accepted. No functional experiments passed; 0/12 baseline behavioral categories completed and 12 blocked. Blocking is not a negative product finding.

Limitations: unversioned Apple pages may change; the account guide explicitly targets Notes 4.13/macOS 26. Custom binary parser lacks independent otool cross-check. codesign warning remains unresolved. Provider readiness and UI permission checks incomplete. No private data captured. REA source survey is retained separately in drafts/rea/readiness.md and is guidance, not a Notes finding.

Run scripts/validate_pack.py for structural integrity. Do not use --final to imply the investigation is finished. The validator does not certify evidence accuracy. No contradictions could be behaviorally tested.''')
doc('12-findings-and-options.md','First research dossier','IN_PROGRESS','''The first batch establishes target identity and a static component map, alongside an Apple documentation survey. It does not yet establish installed UI behavior or internal data flows.

## Supported findings

- F-001/F-002 (observed host / static app metadata): macOS 26.6.2 (25G83), Notes 4.13 (3146.141.6), arm64 host with x86_64/arm64e app slices.
- F-003/F-004 (static-supported): framework references and five declared extension types. No runtime mechanism inferred.
- F-SS-01–06 (documented): autosave/title, search, Smart Folders, sharing, iCloud requirements and local-account distinctions. See the sources register for exact URLs and scope.
- F-005 (observed tooling): bounded CLI help and otool invocations timed out. This is not a Notes defect or proof REA is unusable.

## Gaps and next actions

No Notes app opened, content read, store copied or fixture created. All 12 baseline behavioral categories are blocked by unconfirmed isolation; sync/collaboration also lack designated test endpoints. REA/native provider readiness is unverified. No performance figures or recovered server internals claimed.

1. Confirm a separate test macOS account and native UI access.
2. Complete EXP-01 create/edit/normal-quit/reopen and EXP-02 UI survey.
3. Verify tool readiness, cross-check static parsing, then choose focused editor/storage/search traces.

## Implementation options — separate from Apple findings

No replacement app or As Told changes proposed in this batch. Mechanism selection would be premature before behavior testing. The existing As Told product rules remain authoritative; Apple feature inventory is not an implementation requirement.

Raw evidence: evidence/session-001/. Canonical traceability: registers/. Resumption state: handoffs/LATEST.md.''')
(root/'handoffs/LATEST.md').write_text('''# Current handoff

Status: FIRST_BATCH_RECORDED; investigation incomplete.
Session: session-001; 2026-10-23 America/Chicago / 2026-10-24 UTC.
UI lease: none. No UI calls, launch/quit, store access or mutations performed.
Target: /System/Applications/Notes.app; 4.13 (3146.141.6); hash in E-001.
Corpus: specified, not created. No cleanup needed.
Completed: host/app identity, bounded static inventory, six-source Apple survey, release-specific REA guidance, first-batch evidence review.
Findings: five local/tooling and six documented; see registers.
Experiments: 0/10 executed. Behavioral coverage: 0/12 complete; 12 blocked.
Blockers: isolated account not confirmed; REA help/doctor readiness incomplete; no native provider verified; otool timeout; codesign warning unresolved; test devices/collaborator not designated.
User asked whether investigation would open Notes; coordinator clarified it has not and continued static/documentation work only. Do not treat that question as confirmation of isolation.
Next actions:
1. Establish isolated test account and native UI capability.
2. Complete EXP-01 and EXP-02 before deeper tracing.
3. Resolve CLI/static-tool readiness and cross-check dependency parser.
No installs, updates, configuration changes, pushes or uploads made.
''')
p=root/'README.md';text=p.read_text().replace('Status: research instructions and templates prepared; no installed Notes app has been inspected.','Status: first research batch recorded. Installed bundle inspected; UI and personal data untouched. Start with docs/12-findings-and-options.md and handoffs/LATEST.md.');p.write_text(text)
print('Recorded',len(evidence),'evidence records,',len(findings),'findings,',len(sources),'sources.')
