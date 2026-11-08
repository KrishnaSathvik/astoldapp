"""Final static-only signature inspection; refuses to overwrite evidence."""
import datetime, hashlib, json, pathlib

workspace = pathlib.Path(__file__).resolve().parents[2]
root = pathlib.Path('/opt/homebrew/lib/node_modules/rea-agents')
destination = workspace/'evidence/session-005/rea-signature-path.json'
destination.parent.mkdir(parents=True, exist_ok=True)
paths = [
    'dist/native/NativeMacOSProvider.js',
    'dist/native/CommandRunner.js',
    'dist/process/DarwinProcessRunTokenReader.js',
    'dist/cli-runtime/lipo-DPQ6qurH.js',
    'dist/cli-runtime/native__NativeMacOSProvider-DTcRhuGA.js',
]
needles = ['inspectSignature', 'inspectBoundSignature', 'captureSignature', 'withSignatureTarget', 'verifySignatureTarget', 'NATIVE_COMMAND_TIMEOUT_MS', 'resolveXcrunTool', 'captureProcess', '"/usr/bin/xcrun"', '--entitlements', 'Inspected a digest-verified', 'compiler = options.compiler', 'resolveSwiftcCompileTimeoutMs', 'process ownership inspection requires']
with destination.open('x') as output:
    record = {'timestamp_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'operation': 'Read package files as text and retain line-numbered excerpts surrounding exact tokens; no JavaScript evaluation or subprocess execution', 'files': []}
    for relative in paths:
        path = root/relative
        data = path.read_bytes()
        lines = data.decode().splitlines()
        selected = set()
        for index,line in enumerate(lines):
            if any(needle in line for needle in needles):
                selected.update(range(max(0,index-2), min(len(lines),index+9)))
        record['files'].append({'path': str(path), 'sha256': hashlib.sha256(data).hexdigest(), 'excerpts': [{'line': i+1, 'text': lines[i]} for i in sorted(selected)]})
    json.dump(record, output, indent=2)
    output.write('\n')
print(destination.relative_to(workspace))
