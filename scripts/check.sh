#!/bin/sh
# Every check CI runs. None of them contacts the installed helper or changes the lock state.
set -eu
cd "$(dirname "$0")/.."
swift build
swift test
python3 scripts/embed-agent-assets.py --check
python3 scripts/render-assets.py --check
python3 scripts/check-docs.py
python3 scripts/smoke.py
python3 scripts/test_codex_plugin.py
python3 scripts/test_key_import.py
git diff --check
