#!/usr/bin/env python3
"""Exercise final-package validation in temporary copies; never mutate evidence."""
import hashlib,json,shutil,subprocess,sys,tempfile
from pathlib import Path
root=Path(__file__).resolve().parents[1]
def manifest(target):
 files=[p for p in target.rglob('*') if p.is_file() and p.name!='.DS_Store' and '__pycache__' not in p.parts and p!=target/'MANIFEST.json']
 (target/'MANIFEST.json').write_text(json.dumps({str(p.relative_to(target)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(files)},indent=2)+'\n')
with tempfile.TemporaryDirectory(prefix='notes-validator-') as tmp:
 for case in ['valid','in_progress_run','timestamp_mismatch','missing_companion','manifest_tamper']:
  target=Path(tmp)/case;shutil.copytree(root,target)
  if case=='in_progress_run':
   p=target/'registers/runs.json';d=json.loads(p.read_text());d['records'][0]['status']='IN_PROGRESS';p.write_text(json.dumps(d))
  if case in ['timestamp_mismatch','missing_companion']:
   p=target/'registers/evidence.json';d=json.loads(p.read_text())
   if case=='timestamp_mismatch':d['records'][0]['timestamp']='2000-01-01T00:00:00+00:00'
   else:d['records'][0]['companion_paths']=['evidence/nonexistent.json']
   p.write_text(json.dumps(d))
  manifest(target)
  if case=='manifest_tamper':(target/'README.md').write_text('deliberate test-only corruption')
  result=subprocess.run([sys.executable,str(target/'scripts/validate_pack.py'),'--final'],capture_output=True,text=True,timeout=15)
  expected={'valid':None,'in_progress_run':'unresolved final run','timestamp_mismatch':'timestamp mismatch','missing_companion':'missing/unsafe companion','manifest_tamper':'manifest hash/path mismatch'}[case]
  if expected is None:assert result.returncode==0,result.stdout+result.stderr
  else:assert result.returncode!=0 and expected in result.stdout,(case,result.stdout,result.stderr)
  print(case+': PASS')
print('Five validator checks passed. These are package checks, not Notes experiments.')
