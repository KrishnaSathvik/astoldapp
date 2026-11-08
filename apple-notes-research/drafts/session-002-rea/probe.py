raise SystemExit("Historical capture is sealed. Use a new session and output path; retained evidence must not be overwritten.")
"""Two bounded readiness probes; no REA launch or personal configuration reads."""
import datetime, hashlib, json, pathlib, re, subprocess, time

root = pathlib.Path('/opt/homebrew/lib/node_modules/rea-agents')
out = pathlib.Path(__file__).resolve().parents[2] / 'evidence/session-002'
out.mkdir(parents=True, exist_ok=True)
record = {'timestamp_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'package_root': str(root), 'operation': 'read selected package metadata, dispatcher and command declarations', 'files': []}
paths = ['package.json', 'scripts/rea.mjs', 'dist/cli-runtime/cli.js', 'dist/cli/applicationCommands.js', 'dist/cliCommandNames.js']
for rel in paths:
    p = root / rel
    data = p.read_bytes()
    lines = data.decode().splitlines()
    entry = {'path': str(p), 'sha256': hashlib.sha256(data).hexdigest(), 'bytes': len(data), 'line_count': len(lines)}
    if rel == 'package.json':
        metadata = json.loads(data)
        entry['metadata'] = {k: metadata[k] for k in ('name', 'version', 'bin', 'engines')}
    elif rel == 'scripts/rea.mjs':
        entry['text'] = data.decode()
    elif rel == 'dist/cli-runtime/cli.js':
        entry['static_import_count'] = sum(line.startswith('import ') for line in lines)
        entry['import_specifiers'] = [m.group(1) for line in lines if line.startswith('import ') for m in [re.search(r'from "([^"]+)"', line)] if m]
    else:
        entry['selected_lines'] = [{'line': i+1, 'text': line} for i,line in enumerate(lines) if any(x in line.lower() for x in ('desktop', 'binary_session', 'apple', 'inventory'))]
    record['files'].append(entry)
(out/'rea-package-static.json').write_text(json.dumps(record, indent=2)+'\n')

command = ['/opt/homebrew/bin/node', '-e', 'console.log(JSON.stringify({version:process.version,arch:process.arch,platform:process.platform}))']
start = time.monotonic()
runtime = {'timestamp_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'command': command, 'timeout_seconds': 5, 'environment': {'PATH': '/opt/homebrew/bin:/usr/bin:/bin'}, 'hypothesis': 'Distinguish a basic Node runtime startup failure from REA-specific startup; no package imports.'}
try:
    result = subprocess.run(command, capture_output=True, text=True, timeout=5, env=runtime['environment'])
    runtime.update(returncode=result.returncode, stdout=result.stdout[:4096], stderr=result.stderr[:4096], timed_out=False)
except subprocess.TimeoutExpired as e:
    runtime.update(timed_out=True, stdout=str(e.stdout or '')[:4096], stderr=str(e.stderr or '')[:4096])
runtime['elapsed_seconds'] = round(time.monotonic()-start, 3)
(out/'rea-node-baseline.json').write_text(json.dumps(runtime, indent=2)+'\n')
print(json.dumps({'static_files': len(record['files']), 'cli_bytes': record['files'][2]['bytes'], 'cli_static_imports': record['files'][2]['static_import_count'], 'runtime': runtime}, indent=2))
