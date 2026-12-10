#!/usr/bin/env python3
"""Render docs/assets from the production mark and cover code; --check detects stale or edited images.

docs/assets/SOURCES.sha256 pins the renderer inputs and the images they produced. Fonts and
antialiasing differ between macOS releases, so --check compares those pins, then renders into a
temporary directory to prove the renderer still builds and produces images of the right size.
Pass --preview DIR to also write secondary-display, verifying-state, and small-size samples there.
"""
import argparse
import hashlib
from pathlib import Path
import struct
import subprocess
import tempfile

repo = Path(__file__).resolve().parents[1]
inputs = ['Sources/sparekey/SparekeyMark.swift', 'Sources/sparekey/CoverLayout.swift', 'scripts/render-assets/main.swift']
images = {'banner.png': (1280, 640), 'icon.png': (1024, 1024), 'cover.png': (1440, 900)}
assets = repo / 'docs/assets'
stamp = assets / 'SOURCES.sha256'

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
mode = parser.add_mutually_exclusive_group()
mode.add_argument('--check', action='store_true')
mode.add_argument('--preview', metavar='DIR')
args = parser.parse_args()


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def size(path):
    data = path.read_bytes()
    if data[:8] != b'\x89PNG\r\n\x1a\n' or data[12:16] != b'IHDR':
        raise SystemExit(f'{path} is not a PNG')
    return struct.unpack('>II', data[16:24])


def render(output, preview=False):
    with tempfile.TemporaryDirectory(prefix='sparekey-render-') as build:
        binary = Path(build) / 'render-assets'
        subprocess.run(['swiftc', '-o', str(binary), *inputs], cwd=repo, check=True, capture_output=True)
        subprocess.run([str(binary), str(output), *(['--preview'] if preview else [])], check=True)
    for name, expected in images.items():
        if size(Path(output) / name) != expected:
            raise SystemExit(f'Rendered {name} is {size(Path(output) / name)}, expected {expected}')


def pins():
    lines = [f'{digest(repo / name)}  {name}' for name in inputs]
    return '\n'.join(lines + [f'{digest(assets / name)}  docs/assets/{name}' for name in images]) + '\n'


if args.check:
    if not stamp.exists() or stamp.read_text() != pins():
        raise SystemExit('docs/assets are stale or edited by hand; run scripts/render-assets.py')
    with tempfile.TemporaryDirectory(prefix='sparekey-assets-') as temp:
        render(temp)
    print('Rendered assets are current.')
elif args.preview:
    render(Path(args.preview).resolve(), preview=True)
    print(f'Rendered assets and previews in {args.preview}.')
else:
    render(assets)
    stamp.write_text(pins())
    print('Rendered docs/assets.')
