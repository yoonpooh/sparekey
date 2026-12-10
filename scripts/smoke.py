#!/usr/bin/env python3
"""Safe CLI smoke check: never initializes, unlocks, locks, or touches the real install."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

repo = Path(__file__).resolve().parents[1]
binary = str(Path(sys.argv[1] if len(sys.argv) > 1 else '.build/debug/sparekey').resolve())
# Only a debug build honors the SPAREKEY_TEST_* overrides; a release build would reach the installed helper.
if 'requires isolated paths' not in subprocess.run([binary, 'test-import'], capture_output=True, text=True, timeout=10).stderr:
    raise SystemExit(f'{binary} is not a debug build; smoke.py runs only debug builds so it never reaches the installed helper')
# Sources/SparekeyCore/Version.swift is the only place the version is written by hand.
version = re.search(r'version = "([0-9]+\.[0-9]+\.[0-9]+)"', (repo / 'Sources/SparekeyCore/Version.swift').read_text()).group(1)
formula = (repo / 'packaging/homebrew/sparekey.rb').read_text()
assert f'/archive/refs/tags/v{version}.tar.gz"' in formula, 'formula url must name the release tag'
assert 'assert_match "sparekey #{version}"' in formula, 'formula test must follow the tag version'
assert f'## [{version}]' in (repo / 'CHANGELOG.md').read_text(), 'CHANGELOG needs a section for this version'
with tempfile.TemporaryDirectory(prefix='sparekey-smoke-', dir='.build') as temp:
    (Path(temp) / 'home').mkdir()
    env = dict(os.environ, SPAREKEY_TEST_RUNTIME_DIR=str(Path(temp) / 'runtime'), SPAREKEY_TEST_HOME=str(Path(temp) / 'home'))
    def run(args, expected=0):
        result = subprocess.run([binary, *args], env=env, text=True, capture_output=True, timeout=10)
        assert result.returncode == expected, (args, result.returncode, result.stdout, result.stderr)
        return result
    for args in [[], ['help'], ['--help'], ['-h'], ['help', 'setup'], ['lock', '--help']]:
        assert 'Usage:' in run(args).stdout
    assert run(['version']).stdout == f'sparekey {version}\n'
    assert run(['--help']).stdout.startswith(f'sparekey {version} ')
    assert run(['--version']).stdout == run(['version']).stdout
    bad = json.loads(run(['unlock', '--json', '--skill', 'codex'], 2).stdout)
    assert bad['error']['code'] == 'usage'
    assert run(['setup', '--skill', 'codex', '--no-skill'], 2).returncode == 2
    assert 'Enter' not in run(['skill', 'install'], 2).stdout
    token = '1b4e28ba-2fa1-11d2-883f-0016d3cca427'
    # Option contract: --json only on helper and doctor commands, --force only on lock and skill install,
    # tokenless or mixed lock authority is refused before the helper is contacted.
    for args in [['setup', '--json'], ['skill', 'install', '--json'], ['uninstall', '--json'],
                 ['setup', '--force'], ['status', '--force'], ['probe', '--force'], ['doctor', '--force'],
                 ['status', '--no-cover'], ['unlock', '--lock-token', token],
                 ['lock', '--lock-token', 'not-a-uuid'], ['lock', '--force', '--lock-token', token]]:
        run(args, 2)
    for args in [['unlock', '--json'], ['unlock', '--json', '--no-cover'], ['status', '--json'], ['probe', '--json'],
                 ['lock', '--json', '--force'], ['lock', '--json', '--lock-token', token]]:
        assert json.loads(run(args, 1).stdout)['error']['code'] == 'not_set_up', args
    missing = json.loads(run(['status', '--json'], 1).stdout)
    assert missing['error']['code'] == 'not_set_up'
    assert not (Path(temp) / 'runtime').exists()
    for agent, folder in [('codex', '.agents'), ('claude', '.claude')]:
        skill = Path(temp) / ('home/' + folder + '/skills/sparekey/SKILL.md')
        run(['skill', 'install', '--agent', agent])
        assert skill.exists() and 'sparekey unlock --json' in skill.read_text()
        content = skill.read_text()
        assert 'A later locked state alone is not evidence of user takeover.' in content
        assert 'discard the previous lock token and repeat the steps above once for this lock' in content
        assert 'If the Mac relocks later in the task, stop and report it.' not in content
        assert 'Never retry a failed unlock' in content
        assert 'unless the user explicitly authorizes resuming desktop work' in content
        assert 'A failed probe is not a failed unlock' in content
        assert 'close only that dialog using its standard close button' in content
        assert 'rerun `sparekey probe --json` once' in content
        assert 'Never terminate an application or dismiss an authentication or security dialog' in content
        assert content == (repo / 'skills/sparekey/SKILL.md').read_text()
        run(['skill', 'install', '--agent', agent])
        skill.write_text('custom skill\n')
        run(['skill', 'install', '--agent', agent, '--force'])
        assert skill.with_name('SKILL.md.bak').read_text() == 'custom skill\n'
        assert 'sparekey unlock --json' in skill.read_text()
        skill.write_text('changed again\n')
        assert 'Backup already exists' in run(['skill', 'install', '--agent', agent, '--force'], 1).stderr
        assert skill.read_text() == 'changed again\n'
        skill.unlink()
        skill.symlink_to(skill.with_name('SKILL.md.bak').resolve())
        assert 'symlink' in run(['skill', 'install', '--agent', agent], 1).stderr
    print('Safe CLI, JSON usage errors, no-TTY skill choice, missing helper, and temp skill install checks passed.')
