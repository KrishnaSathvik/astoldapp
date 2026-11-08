#!/usr/bin/env python3
"""Refresh payload hashes, validate, and create a new local ZIP without uploads."""
import argparse,hashlib,json,subprocess,sys,zipfile
from pathlib import Path
root=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('output',type=Path);args=p.parse_args();output=args.output.resolve()
if output.is_relative_to(root):raise SystemExit('ZIP must be outside the research payload')
if output.exists() or Path(str(output)+'.sha256').exists():raise SystemExit('Refusing to overwrite an existing delivery')
files=[]
for path in sorted(root.rglob('*')):
 if path.is_symlink():raise SystemExit('Unexpected symlink: '+str(path))
 if path.is_file() and path.name!='.DS_Store' and '__pycache__' not in path.parts and path!=root/'MANIFEST.json':files.append(path)
manifest={str(path.relative_to(root)):hashlib.sha256(path.read_bytes()).hexdigest() for path in files}
(root/'MANIFEST.json').write_text(json.dumps(manifest,indent=2)+'\n')
subprocess.run([sys.executable,str(root/'scripts/validate_pack.py'),'--final'],check=True)
files.append(root/'MANIFEST.json')
with zipfile.ZipFile(output,'x',compression=zipfile.ZIP_DEFLATED) as archive:
 for path in sorted(files):archive.write(path,arcname='apple-notes-research/'+str(path.relative_to(root)))
with zipfile.ZipFile(output) as archive:
 assert archive.testzip() is None,'CRC failure'
 expected={'apple-notes-research/'+name for name in manifest}|{'apple-notes-research/MANIFEST.json'}
 assert set(archive.namelist())==expected,'ZIP coverage mismatch'
 assert json.loads(archive.read('apple-notes-research/MANIFEST.json'))==manifest
 for name,digest in manifest.items():assert hashlib.sha256(archive.read('apple-notes-research/'+name)).hexdigest()==digest,name
checksum=hashlib.sha256(output.read_bytes()).hexdigest()
with Path(str(output)+'.sha256').open('x') as f:f.write(checksum+'  '+output.name+'\n')
print(f'ZIP CRC, member coverage and {len(manifest)} payload hashes verified.')
print(f'Archive: {output.name}; bytes: {output.stat().st_size}; SHA256: {checksum}')
