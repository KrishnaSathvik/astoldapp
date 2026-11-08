raise SystemExit("Historical capture is sealed. Use a new session and output path; retained evidence must not be overwritten.")
#!/usr/bin/env python3
"""Capture installed app type declarations. Does not launch Notes or resolve URLs."""
from pathlib import Path
import datetime,hashlib,json,platform,plistlib
ROOT=Path(__file__).resolve().parents[1]
APP=Path('/System/Applications/Notes.app')
p=APP/'Contents/Info.plist';raw=p.read_bytes();d=plistlib.loads(raw)
keys=['CFBundleIdentifier','CFBundleShortVersionString','CFBundleVersion','LSMinimumSystemVersion','CFBundleDocumentTypes','CFBundleURLTypes','UTExportedTypeDeclarations','UTImportedTypeDeclarations','NSUserActivityTypes','CKSharingSupported']
record={'timestamp':datetime.datetime.now(datetime.timezone.utc).isoformat(),'operation':'python3 scripts/capture_type_metadata.py','python_version':platform.python_version(),'script_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'target':str(APP),'executable_sha256':hashlib.sha256((APP/'Contents/MacOS/Notes').read_bytes()).hexdigest(),'plist_path':str(p),'plist_sha256':hashlib.sha256(raw).hexdigest(),'metadata':{k:d[k] for k in keys if k in d},'limitations':'Declarations only. No Launch Services registration query, URL open, document import/export, UI, store, account or permission inspection. Type declarations do not establish storage layout or round-trip fidelity.'}
out=ROOT/'evidence/session-003';out.mkdir(parents=True,exist_ok=True);(out/'type-metadata.json').write_text(json.dumps(record,indent=2)+'\n')
print(json.dumps({'document_handlers':len(d.get('CFBundleDocumentTypes',[])),'exported_UTIs':len(d.get('UTExportedTypeDeclarations',[])),'imported_UTIs':len(d.get('UTImportedTypeDeclarations',[])),'executable_sha256':record['executable_sha256']},indent=2))
