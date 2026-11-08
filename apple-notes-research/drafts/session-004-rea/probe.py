"""Single authorized help probe. Never overwrite existing evidence."""
import datetime, hashlib, json, pathlib, subprocess, time

workspace = pathlib.Path(__file__).resolve().parents[2]
destination = workspace / 'evidence/session-004/rea-help-minimal.json'
destination.parent.mkdir(parents=True, exist_ok=True)
package = pathlib.Path('/opt/homebrew/lib/node_modules/rea-agents')
dispatcher = package / 'scripts/rea.mjs'
command = ['/opt/homebrew/bin/node', str(dispatcher), '--help']
environment = {'PATH': '/opt/homebrew/bin:/usr/bin:/bin'}
# Reserve before execution: a rerun refuses rather than repeating the probe.
with destination.open('x') as output:
    result = {
        'timestamp_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'command': command,
        'cwd': str(workspace),
        'environment': environment,
        'timeout_seconds': 12,
        'package_version': json.loads((package/'package.json').read_text())['version'],
        'dispatcher_sha256': hashlib.sha256(dispatcher.read_bytes()).hexdigest(),
        'prior_node_baseline': 'session-002 package-free probe reported v26.12.0 / arm64 / darwin; not rerun',
        'scope': 'Help only; explicit executable and minimal environment; no provider command',
        'limitations': 'Help success would not establish provider/MCP readiness. Environment difference alone cannot establish why prior attempts timed out. Imported dependency side effects were not exhaustively audited.',
    }
    start = time.monotonic()
    try:
        proc = subprocess.run(command, cwd=workspace, env=environment, stdin=subprocess.DEVNULL, capture_output=True, timeout=12)
        result.update(timed_out=False, exit_code=proc.returncode, stdout=proc.stdout.decode(errors='replace'), stderr=proc.stderr.decode(errors='replace'))
    except subprocess.TimeoutExpired as error:
        result.update(timed_out=True, exit_code=None, stdout=(error.stdout or b'').decode(errors='replace'), stderr=(error.stderr or b'').decode(errors='replace'))
    result['elapsed_seconds'] = round(time.monotonic()-start, 3)
    result['completed_utc'] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    json.dump(result, output, indent=2)
    output.write('\n')
print(json.dumps(result, indent=2))
