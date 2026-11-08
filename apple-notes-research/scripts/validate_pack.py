#!/usr/bin/env python3
"""Structural/traceability check, not a truth verifier. --final checks declared completion."""
import argparse,csv,json,re,datetime,hashlib
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--final',action='store_true');args=p.parse_args()
root=Path(__file__).resolve().parents[1]; errors=[]; regs={}
for name in ['evidence','findings','sources','questions','runs']:
 try:
  data=json.loads((root/'registers'/f'{name}.json').read_text()); rows=data['records']; regs[name]=rows
  ids=[r['id'] for r in rows]
  if len(ids)!=len(set(ids)): errors.append(f'{name}: duplicate IDs')
  for r in rows:
   missing=set(data['schema'])-set(r)
   if missing: errors.append(f'{name}/{r["id"]}: missing {sorted(missing)}')
 except (ValueError,KeyError,OSError) as e: errors.append(f'{name}: {e}');regs[name]=[]
for r in regs['runs']:
 if r.get('status') not in {'COMPLETE','BLOCKED','IN_PROGRESS'}: errors.append(f'{r.get("id")}: invalid run status')
known={k:{r.get('id') for r in v} for k,v in regs.items()}
for r in regs['evidence']:
 raw=r.get('raw_path',''); path=(root/raw).resolve()
 if not raw or not path.is_relative_to(root) or not path.is_file(): errors.append(f'{r.get("id")}: missing/unsafe raw path')
 else:
  try:
   datetime.datetime.fromisoformat(r['timestamp'].replace('Z','+00:00'))
   if path.suffix=='.json':
    captured=json.loads(path.read_text())
    timestamp=captured.get('timestamp_utc',captured.get('timestamp'))
    if timestamp and timestamp!=r['timestamp']:errors.append(f'{r.get("id")}: raw/register timestamp mismatch')
  except (ValueError,TypeError,KeyError,OSError) as e:errors.append(f'{r.get("id")}: raw evidence/timestamp: {e}')
 for companion in r.get('companion_paths',[]):
  path=(root/companion).resolve()
  if not path.is_relative_to(root) or not path.is_file():errors.append(f'{r.get("id")}: missing/unsafe companion')
for r in regs['sources']:
 if not str(r.get('url','')).startswith(('https://','http://')):errors.append(f'{r.get("id")}: invalid source URL')
for r in regs['findings']:
 cls=r.get('classification'); eid=r.get('evidence_ids',[]);sid=r.get('source_ids',[])
 if cls not in {'observed','static-supported','documented','inferred','unknown'}:errors.append(f'{r.get("id")}: classification')
 if not eid and not sid:errors.append(f'{r.get("id")}: unsupported claim')
 if cls=='inferred' and (not r.get('alternatives') or not r.get('next_probe')):errors.append(f'{r.get("id")}: inference lacks alternatives/probe')
for name in ['findings','runs']:
 for r in regs[name]:
  for field,target in [('evidence_ids','evidence'),('source_ids','sources'),('finding_ids','findings')]:
   values=r.get(field,[])
   if not isinstance(values,list):errors.append(f'{r.get("id")}: {field} must be array');continue
   for value in values:
    if value not in known[target]:errors.append(f'{r.get("id")}: broken {field} {value}')
features=list(csv.DictReader((root/'experiments/coverage.csv').open()))
if len({r['feature_id'] for r in features})!=len(features):errors.append('duplicate feature IDs')
for r in features:
 for eid in filter(None,re.split(r'[;, ]+',r.get('evidence_ids',''))):
  if eid not in known['evidence']:errors.append(f'{r["feature_id"]}: unknown evidence {eid}')
if args.final:
 if not regs['findings']:errors.append('final report has no recorded findings')
 for r in regs['runs']:
  if r.get('status')=='IN_PROGRESS':errors.append(f'{r.get("id")}: unresolved final run')
 for r in features:
  if r['status'] not in {'COMPLETE','BLOCKED','NOT_APPLICABLE'}:errors.append(f'{r["feature_id"]}: unresolved final status')
  if r['status'] in {'BLOCKED','NOT_APPLICABLE'} and not r['reason']:errors.append(f'{r["feature_id"]}: reason required')
  if r['status']=='COMPLETE' and not r['evidence_ids']:errors.append(f'{r["feature_id"]}: evidence required')
 for doc in sorted((root/'docs').glob('*.md')):
  match=re.search(r'^Status: (\S+)',doc.read_text(),re.M)
  if not match or match[1] not in {'COMPLETE','BLOCKED','NOT_APPLICABLE'}:errors.append(f'{doc.name}: unresolved final status')
 for doc in sorted((root/'experiments').glob('EXP-*.md')):
  match=re.search(r'^Status: (\S+)',doc.read_text(),re.M)
  if not match or match[1] not in {'COMPLETE','BLOCKED','NOT_APPLICABLE'}:errors.append(f'{doc.name}: unresolved experiment status')
  if match and match[1]=='BLOCKED' and 'Blocker:' not in doc.read_text():errors.append(f'{doc.name}: blocker required')
 try:
  manifest=json.loads((root/'MANIFEST.json').read_text())
  actual={str(path.relative_to(root)) for path in root.rglob('*') if path.is_file() and path.name!='.DS_Store' and '__pycache__' not in path.parts and path!=root/'MANIFEST.json'}
  if set(manifest)!=actual:errors.append('manifest file coverage differs from payload')
  for name,digest in manifest.items():
   path=(root/name).resolve()
   if not path.is_relative_to(root) or not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest()!=digest:errors.append(f'manifest hash/path mismatch: {name}')
 except (ValueError,OSError,TypeError) as e:errors.append(f'manifest: {e}')
print(f'{len(features)} baseline features; '+', '.join(f'{len(v)} {k}' for k,v in regs.items()))
if errors:
 print('\n'.join(errors));raise SystemExit(1)
print('Structural checks passed. This does not certify research completeness or claim accuracy.')
