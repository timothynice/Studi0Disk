#!/usr/bin/env python3
"""Exercise the real CLI / MCP process in isolated task-owned state."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

binary = Path(sys.argv[1] if len(sys.argv) > 1 else '.build/debug/diskctl').resolve()
with tempfile.TemporaryDirectory(prefix='.studi0disk-smoke-', dir=Path.home()) as task_dir:
    task = Path(task_dir)
    folder = task / 'Project'
    folder.mkdir()
    (folder / 'sample.bin').write_bytes(b'x' * 8192)
    env = dict(os.environ, STUDI0DISK_STATE_DIR=str(task / 'State'))
    process = subprocess.Popen([str(binary), 'mcp'], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)
    counter = 0
    def request(method, params=None):
        global counter
        counter += 1
        process.stdin.write(json.dumps({'jsonrpc': '2.0', 'id': counter, 'method': method, 'params': params or {}}) + '\n')
        process.stdin.flush()
        response = json.loads(process.stdout.readline())
        assert response['id'] == counter, response
        return response
    def call(name, args=None):
        response = request('tools/call', {'name': name, 'arguments': args or {}})['result']
        assert not response['isError'], response
        return json.loads(response['content'][0]['text'])
    try:
        init = request('initialize', {'protocolVersion': '2025-11-25', 'capabilities': {}, 'clientInfo': {'name': 'smoke', 'version': '1'}})
        assert init['result']['protocolVersion'] == '2025-11-25'
        process.stdin.write(json.dumps({'jsonrpc': '2.0', 'method': 'notifications/initialized'}) + '\n')
        process.stdin.flush()
        tools = request('tools/list')['result']['tools']
        names = {t['name'] for t in tools}
        assert len(names) == 11
        assert not any(name in names for name in ['cleanup_execute', 'cleanup_enable', 'delete'])
        assert call('disk_status')['settings']['paused'] is True
        scan = call('disk_scan', {'path': str(folder)})
        assert scan['complete'] is True and scan['root']['logicalBytes'] == 8192
        assert call('disk_inspect', {'path': str(folder)})['node']['files'] == 1
        assert call('disk_scope', {'scope': 'custom'})['scope'] == 'custom'
        assert call('disk_select', {'path': str(folder / 'sample.bin')})['node']['logicalBytes'] == 8192
        preview = call('cleanup_preview', {'path': str(folder)})
        assert preview['candidates'] == []
        assert call('cleanup_request', {'planID': preview['id']})['status'] == 'awaiting local review'
        assert call('cleanup_run_rules')['status'] == 'checked enabled due rules'
        assert call('cleanup_pause')['paused'] is True
        assert call('disk_activity')
        bad = request('tools/call', {'name': 'disk_inspect', 'arguments': {'path': '/does/not/exist'}})
        assert bad['result']['isError'] is True
        assert request('unknown')['error']['code'] == -32601
        process.stdin.write('not json\n'); process.stdin.flush()
        assert json.loads(process.stdout.readline())['error']['code'] == -32700
        result = subprocess.run([str(binary), 'status'], env=env, capture_output=True, text=True, check=True)
        assert json.loads(result.stdout)['settings']['paused'] is True
        print('PASS: 11 MCP tools, lifecycle, scan/inspect/select, preview/review, rule pause, journal, errors, CLI, and clean EOF shutdown')
    finally:
        process.stdin.close()
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            process.terminate()
            process.wait(timeout=10)
        assert process.returncode == 0, process.stderr.read()
