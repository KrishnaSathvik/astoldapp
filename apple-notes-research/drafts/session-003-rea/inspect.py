raise SystemExit("Historical capture is sealed. Use a new session and output path; retained evidence must not be overwritten.")
"""Read package source as text only; never import/evaluate JavaScript."""
import datetime, hashlib, json, pathlib

root = pathlib.Path('/opt/homebrew/lib/node_modules/rea-agents')
workspace = pathlib.Path(__file__).resolve().parents[2]
out = workspace / 'evidence/session-003/rea-startup-static.json'
out.parent.mkdir(parents=True, exist_ok=True)
selections = {
    'scripts/rea.mjs': [(43, 105)],
    'dist/cli-runtime/cli.js': [(3186, 3246), (10361, 10409), (40205, 40230), (40809, 40842), (43356, 43360), (44344, 44469)],
}
result = {'timestamp_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'operation': 'Read explicit line ranges from installed JavaScript as text; no module execution', 'files': []}
for relative, ranges in selections.items():
    path = root / relative
    data = path.read_bytes()
    lines = data.decode().splitlines()
    result['files'].append({'path': str(path), 'sha256': hashlib.sha256(data).hexdigest(), 'excerpts': [{'start_line': start, 'end_line': end, 'text': '\n'.join(lines[start-1:end])} for start, end in ranges]})
out.write_text(json.dumps(result, indent=2)+'\n')
print(out.relative_to(workspace))
