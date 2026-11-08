raise SystemExit("Historical batch assembler is disabled: rerunning would overwrite later research. Read its source for provenance.")
from pathlib import Path
import json,datetime,csv
R=Path(__file__).resolve().parents[1]
def load(p):return json.loads((R/p).read_text())
def merge(name,items):
 p=R/'registers'/f'{name}.json';d=json.loads(p.read_text());ids={x['id'] for x in items};d['records']=[x for x in d['records'] if x['id'] not in ids]+items;p.write_text(json.dumps(d,indent=2)+'\n')
r=load('evidence/session-002/bundle-resources.json');previous=load('evidence/session-001/static-structure.json');sections={};arch=None
for line in r['crosscheck'][0]['stdout'].splitlines():
 if '(architecture ' in line:arch=line.split('(architecture ')[1].split(')')[0];sections[arch]=[]
 elif line.startswith('\t'):sections[arch].append(line.strip().split(' (compatibility version')[0])
comparison={a:{'otool_count':len(sections[a]),'parser_count':len(previous['slices'][i]['dependencies']),'same_paths':sorted(sections[a])==sorted(x['path'] for x in previous['slices'][i]['dependencies'])} for i,a in enumerate(['x86_64','arm64e'])}
(R/'evidence/session-002/dependency-comparison.json').write_text(json.dumps({'timestamp':datetime.datetime.now(datetime.timezone.utc).isoformat(),'operation':'scripts/record_second_batch.py compares sorted dylib path lists, not versions or weak-load flags','comparison':comparison},indent=2)+'\n')
assert all(v['same_paths'] for v in comparison.values())
target='Notes 4.13 (3146.141.6); SHA256 '+r['executable_sha256']
ev=[]
for id,path,op,loc in [('E-004','bundle-resources.json','python3 scripts/capture_bundle_resources.py','resources; crosscheck'),('E-005','dependency-comparison.json','python3 scripts/record_second_batch.py','comparison'),('E-006','rea-package-static.json','python3 drafts/session-002-rea/probe.py; static package inspection','whole record'),('E-007','rea-node-baseline.json','python3 drafts/session-002-rea/probe.py; package-free Node startup','whole record')]:
 d=load('evidence/session-002/'+path);ev.append(dict(id=id,kind='static-resource-or-tool-output',session='session-002',target=target,tool_version='Python '+r['python_version']+'; installed developer otool; Node version in E-007',operation=op,timestamp=d.get('timestamp',r['timestamp']),raw_path='evidence/session-002/'+path,locator=loc,coverage='Selected installed bundle resources or tooling diagnostic; see raw record',limitations='No UI, user store, runtime Notes behavior or app launch. NIB tokens are not decoded UI structure.'))
merge('evidence',ev)
def f(id,cls,claim,e,probe):return dict(id=id,classification=cls,claim=claim,scope=target,evidence_ids=e,source_ids=[],alternatives=[],next_probe=probe)
findings=[f('F-006','static-supported','Notes.sdef declares account, folder, note and attachment objects; note body is described as HTML and plaintext is read-only. These are scripting interfaces, not proof of the persistence format.',['E-004'],'Only test scripting with an isolated synthetic account; no Apple Events now.'),f('F-007','static-supported','MainMenu.nib printable tokens include Import Markdown..., Markdown, importMarkdown:, exportMarkdown: and insertAudioAttachment:. Resource presence does not prove enabled UI behavior.',['E-004'],'Verify availability later in an isolated account.'),f('F-008','static-supported','The installed resource ICMTK2NoteEditorController.nib contains the same controller name plus link, checklist, table and paragraph-style tokens. This naming alone does not prove TextKit 2 execution.',['E-004'],'Complete UI baseline before any focused native tracing.'),f('F-009','observed','Direct /Library/Developer/CommandLineTools/usr/bin/otool -arch all -L succeeded; all 107 dependency paths in each x86_64 and arm64e slice match the earlier custom parser.',['E-004','E-005'],'Runtime loading remains unverified; cross-check only covered path lists.'),f('F-010','observed','Package-free /opt/homebrew/bin/node ran successfully and reported v26.12.0, arm64, darwin under a minimal environment. REA startup itself remains unverified.',['E-007'],'Inspect REA CLI initialization before another runtime probe.'),f('F-011','static-supported','The REA dispatcher imports dist/cli-runtime/cli.js before ordinary argument serving; the installed CLI file is 1,944,088 bytes with 90 static import statements. This does not measure initialization cost.',['E-006'],'Compare initialization paths without evaluating plugins or changing configuration.')]
proposal=load('drafts/session-002-docs/proposed-registers.json');merge('findings',findings+proposal['findings']);merge('sources',proposal['sources']);merge('runs',[dict(id='R-002',experiment='Read-only bundle resource and documentation continuation',session='session-002',status='COMPLETE',evidence_ids=[x['id'] for x in ev],finding_ids=[x['id'] for x in findings+proposal['findings']],limitations='Complete only for bounded static/documentation batch; no functional experiments executed.')])
# Record current explicit user boundary everywhere the previous isolation uncertainty appeared.
for directory,pattern in [('docs','*.md'),('experiments','EXP-*.md')]:
 for p in (R/directory).glob(pattern):
  text=p.read_text().replace('Isolated test account not confirmed; Notes UI and personal store intentionally not inspected.','User confirmed this account contains personal notes. Research is restricted to app files and public documentation; UI and store access are blocked.').replace('No isolated account confirmed.','User confirmed this is a personal Notes account.').replace('blocked by unconfirmed isolation','blocked because this is a personal account')
  p.write_text(text)
p=R/'experiments/coverage.csv';rows=list(csv.DictReader(p.open()));fields=list(rows[0])
for row in rows:row['reason']=row['reason'].replace('Isolated test account not confirmed; Notes UI and personal store intentionally not inspected.','Personal Notes account confirmed; UI and store inspection excluded from current scope.')
with p.open('w') as out:w=csv.DictWriter(out,fieldnames=fields);w.writeheader();w.writerows(rows)
def add(file,text):
 p=R/'docs'/file;s=p.read_text();marker='\n## Session-002 update\n';s=s.split(marker)[0];p.write_text(s+marker+'\n'+text+'\n')
add('00-environment.md','Personal-account boundary is confirmed. No Notes UI or store access allowed in this session. F-009/E-004: direct installed developer otool works; earlier /usr/bin dispatch timeout is not evidence otool analysis is unavailable. F-010/E-007: basic Node startup succeeds. REA startup/provider readiness remains unverified; see drafts/session-002-rea/readiness.md. No configuration changes made.')
add('01-feature-inventory.md','Version-specific sources S-D2-01–06 add formatting, lists, tables, links, Markdown import/export and audio to documented coverage. F-007 supplies installed menu-token evidence for Markdown/audio. These refine existing categories FT-05/06/12; no behavioral category is completed. See drafts/session-002-docs/survey.md for account/hardware conditions.')
add('02-ui-atlas.md','Static resource tokens only: F-007/F-008, E-004. MainMenu.nib has NIBArchive header and cannot be decoded with plistlib; raw printable tokens are retained without claiming their displayed order, visibility, enabled state or geometry. No screenshots or actual UI atlas exists.')
add('04-architecture.md','F-009/E-004/E-005 resolves the earlier dependency-path cross-check gap: 107/107 paths match in each architecture using developer otool. This does not validate runtime use, versions or weak-load flags. F-008 identifies an ICMTK2NoteEditorController resource without claiming TextKit 2 is the active editor. F-006 identifies the separate scripting surface; it cannot reveal storage representation.')
add('05-editor.md','F-D2-01–04 / S-D2-01–04 document formatting, collapsible headings, list/checklist behavior, tables and links for guide 4.13/macOS 26. Table pasting can remove paragraph styles; note-link titles can track the target note. F-006 declares HTML/plaintext scripting surfaces; F-008 is a controller resource name, not a runtime technology finding. Rich-text fidelity remains untested.')
add('06-storage.md','F-006: HTML body and plaintext are scripting interface declarations. They must not be mistaken for disk serialization; no store/schema investigation occurred.')
add('09-integrations.md','F-D2-05 / S-D2-05 documents Markdown import/export, PDF export and other import types; F-007 independently finds installed menu tokens. F-D2-06 / S-D2-06 documents audio recording and transcription subject to hardware/device-language requirements. Its listed languages omit Hindi/Telugu; this is not an accuracy or code-switching test. F-006 describes scripting objects without sending Apple Events. Personal content has not been exported.')
add('11-evidence-review.md','Second batch adds 4 evidence records, 6 local findings and 6 documented findings. Totals: 7 evidence records, 23 findings, 12 sources, 2 run records. All 12 baseline behavioral categories remain blocked; 0/10 functional experiments executed. The dependency-path parser is now independently cross-checked; NIB-token extraction and scripting declarations are explicitly limited. REA diagnosis remains open; speculative root causes were not promoted to canonical findings. Structural validator is required after merge.')
add('12-findings-and-options.md','User confirmed personal Notes content; current scope is app files and public documentation only. New supported findings: HTML/plaintext scripting declarations (F-006), Markdown/audio menu resources (F-007), editor resource tokens (F-008), successful dependency cross-check (F-009), working basic Node startup but unresolved REA readiness (F-010/F-011). Six version-specific Apple sources cover formatting, lists, tables, links, Markdown and audio (F-D2-01–06). See their canonical source URLs in registers/sources.json. No note data was inspected.\n\nNext within current scope: inspect bundle-declared import/export type metadata; refine account/hardware feature prerequisites from official sources; inspect REA initialization statically. UI tests require a separate account and are not part of this continuation.')
q=load('registers/questions.json')
for x in q['records']:
 if x['id']=='Q-001':x.update(status='BLOCKED',blocker='User explicitly confirmed personal Notes account; UI/store access excluded.',next_probe='Keep research static/docs-only. Separate test account needed only for later behavioral work.')
(R/'registers/questions.json').write_text(json.dumps(q,indent=2)+'\n')
(R/'handoffs/LATEST.md').write_text('''# Current handoff

Status: SECOND_BATCH_RECORDED; static/documentation research continues, behavioral research blocked.
Session: session-002; 2026-10-24 UTC / 2026-10-23 America/Chicago.
User boundary: account has personal notes. Do not open Notes, inspect its database/container, capture its UI, send Apple Events or mutate notes. Continue installed app files and public documentation only.
UI lease: none. Corpus never created; no cleanup needed.
Target: Notes 4.13 (3146.141.6); executable hash unchanged from E-001, rechecked in E-004.
Completed: four-resource static survey; developer otool dependency-path cross-check; six additional version-specific Apple pages; two bounded REA readiness probes.
Totals: 7 evidence records, 23 findings, 12 sources, 2 runs. Functional experiments: 0/10. Behavioral categories: 0/12 complete, 12 blocked.
Resolved: direct developer otool works; 107 dependency paths per slice match custom parser. Basic Node startup succeeds.
Open: REA initialization/provider readiness; codesign warning; actual editor/storage/search/sync mechanisms. No inferred root cause accepted.
Next three actions within authorized scope:
1. Inspect bundle-declared document/import/export type metadata.
2. Refine documented account/hardware prerequisites and gaps.
3. Inspect REA CLI initialization statically before choosing any new diagnostic.
No installs, configuration changes, app launch, personal data access, pushes or uploads.
''')
print(json.dumps(comparison,indent=2));print('Merged second batch.')
