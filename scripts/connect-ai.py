#!/usr/bin/env python3
"""Register the installed app with local Codex / Claude clients. Preserve existing servers."""
import argparse
from datetime import datetime
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--app', type=Path, default=Path('/Applications/Studi0Disk.app'))
parser.add_argument('--clients', default='codex,claude-desktop,claude-code')
args = parser.parse_args()
binary = args.app.resolve() / 'Contents/MacOS/diskctl'
if not os.access(binary, os.X_OK):
    parser.error(f'No installed CLI at {binary}')
clients = args.clients.split(',')
if set(clients) - {'codex', 'claude-desktop', 'claude-code'}:
    parser.error('Unknown client')
backups = Path.home() / 'Library/Application Support/Studi0Disk/setup-backups'
backups.mkdir(parents=True, exist_ok=True, mode=0o700)
stamp = datetime.now().strftime('%Y%m%d-%H%M%S-%f')
for client in clients:
    if client == 'codex':
        config = Path.home() / '.codex/config.toml'
        if config.exists():
            backup = backups / f'codex-{stamp}.toml'
            shutil.copy2(config, backup)
            backup.chmod(0o600)
        subprocess.run(['codex', 'mcp', 'add', 'studi0disk', '--', str(binary), 'mcp'], check=True)
    else:
        config = Path.home() / ('Library/Application Support/Claude/claude_desktop_config.json' if client == 'claude-desktop' else '.claude.json')
        if not config.exists():
            print(f'Skipped {client}: no existing configuration')
            continue
        data = json.loads(config.read_text())
        if not isinstance(data, dict) or not isinstance(data.get('mcpServers', {}), dict):
            raise ValueError(f'Unexpected structure: {config}')
        backup = backups / f'{client}-{stamp}.json'
        shutil.copy2(config, backup)
        backup.chmod(0o600)
        data.setdefault('mcpServers', {})['studi0disk'] = {'command': str(binary), 'args': ['mcp']}
        fd, temporary = tempfile.mkstemp(prefix='.studi0disk-setup-', dir=config.parent)
        try:
            with os.fdopen(fd, 'w') as output:
                json.dump(data, output, indent=2, ensure_ascii=False)
                output.write('\n')
            os.chmod(temporary, 0o600)
            os.replace(temporary, config)
        finally:
            if os.path.exists(temporary):
                os.unlink(temporary)
        print(f'Added Studi0Disk to {client}; existing servers preserved')
print('Local configuration backups:', backups)
print('Restart clients or start a new chat to load the tools.')
