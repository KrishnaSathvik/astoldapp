raise SystemExit("Historical capture is sealed. Use a new session and output path; retained evidence must not be overwritten.")
#!/usr/bin/env python3
"""Read only immutable app bundle resources; never launch Notes or read its store."""
import datetime,hashlib,json,platform,re,subprocess,xml.etree.ElementTree as ET
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
APP=Path('/System/Applications/Notes.app')
OUT=ROOT/'evidence/session-002'
OUT.mkdir(parents=True,exist_ok=True)
record={'timestamp':datetime.datetime.now(datetime.timezone.utc).isoformat(),'python_version':platform.python_version(),'script':'scripts/capture_bundle_resources.py','script_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'target':str(APP),'executable_sha256':hashlib.sha256((APP/'Contents/MacOS/Notes').read_bytes()).hexdigest(),'preconditions':'No application launch, account access, user-store inspection or UI operations.','resources':[],'crosscheck':[]}
paths=['Contents/Resources/Notes.sdef','Contents/Resources/Base.lproj/MainMenu.nib','Contents/Resources/Base.lproj/ICMTK2NoteEditorController.nib','Contents/Resources/Base.lproj/Settings.storyboardc/SettingsGeneral.nib']
for rel in paths:
 data=(APP/rel).read_bytes();entry={'path':rel,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest()}
 if rel.endswith('.sdef'):
  tree=ET.fromstring(data)
  entry['declarations']=[{'tag':n.tag,'attributes':n.attrib,'children':[{'tag':c.tag,'attributes':c.attrib} for c in n]} for n in tree.iter() if n.tag in ['class','class-extension','command','enumeration']]
  entry['limitations']='Declaration only; no Apple Events sent. XML external includes not resolved.'
 else:
  entry['header']=data[:10].decode('ascii',errors='replace')
  entry['ascii_tokens']=list(dict.fromkeys(m.group().decode('ascii') for m in re.finditer(rb'[ -~]{5,}',data)))
  entry['limitations']='Printable-token extraction only; no NIB object decoding, runtime menu verification or layout measurement. Tokens can include adjacent encoded bytes.'
 record['resources'].append(entry)
# Avoid the /usr/bin developer-tool dispatcher; inspect only known installed tool paths.
for candidate in ['/Library/Developer/CommandLineTools/usr/bin/otool','/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/otool','/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/llvm-otool']:
 tool=Path(candidate)
 if not tool.is_file():continue
 cmd=[candidate,'-arch','all','-L',str(APP/'Contents/MacOS/Notes')]
 try:
  p=subprocess.run(cmd,capture_output=True,text=True,timeout=10);row={'argv':cmd,'exit_code':p.returncode,'stdout':p.stdout,'stderr':p.stderr}
 except subprocess.TimeoutExpired:row={'argv':cmd,'error':'timeout after 10 seconds'}
 record['crosscheck'].append(row)
 if row.get('exit_code')==0:break
(OUT/'bundle-resources.json').write_text(json.dumps(record,indent=2)+'\n')
print(json.dumps({'resources':len(record['resources']),'crosscheck':[{k:v for k,v in r.items() if k not in ['stdout','stderr']} for r in record['crosscheck']],'sha256':record['executable_sha256']},indent=2))
