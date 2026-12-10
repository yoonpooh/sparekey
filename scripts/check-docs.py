#!/usr/bin/env python3
"""Fail when Markdown names an error code or CLI flag the code no longer has, or links to a missing file."""
from pathlib import Path
import re

repo = Path(__file__).resolve().parents[1]
swift = [p for d in ('Sources', 'Tests') for p in (repo / d).rglob('*.swift') if p.name != 'EmbeddedSkill.swift']
sources = ''.join(p.read_text() for p in swift)
codes = set(re.findall(r'"([a-z]+(?:_[a-z]+)+)"', sources))
flags = set(re.findall(r'"(--[a-z][a-z-]*)"', (repo / 'Sources/SparekeyCore/Policy.swift').read_text()))
# Names the skill uses for its own bookkeeping, not codes the CLI emits.
codes |= {'initial_state', 'lock_token'}

problems = []
for doc in sorted(p for p in repo.rglob('*.md') if '.build' not in p.parts and '.audit' not in p.parts):
    text = doc.read_text()
    name = doc.relative_to(repo)
    for code in sorted(set(re.findall(r'`([a-z]+(?:_[a-z]+)+)`', text)) - codes):
        problems.append(f'{name}: `{code}` is not a code or key in Sources/ or Tests/')
    # Only flags written after `sparekey` on the same line are claims about this CLI.
    sparekey_flags = {f for line in text.splitlines() for use in re.findall(r'sparekey [^`|\n]*', line)
                      for f in re.findall(r'(?<![\w-])(--[a-z][a-z-]+)', use)}
    for flag in sorted(sparekey_flags - flags):
        problems.append(f'{name}: sparekey {flag} is not an option parsed in Sources/SparekeyCore/Policy.swift')
    for target in re.findall(r'\]\(([^)#\s]+)(?:#[^)]*)?\)', text):
        if not re.match(r'[a-z]+:', target) and not (doc.parent / target).exists():
            problems.append(f'{name}: link target {target} does not exist')

if problems:
    raise SystemExit('\n'.join(problems))
print('Docs reference only existing codes, options, and files.')
