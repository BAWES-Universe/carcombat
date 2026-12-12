#!/usr/bin/env bash
# Linux user:// lives under XDG_DATA_HOME. Give the four separate launches
# one disposable profile so neither the developer nor later tests see edits.
set -euo pipefail
if [[ $(uname -s) != Linux ]]; then
    echo 'Skipping the isolated Linux profile test on this platform.'
    exit 0
fi
cd "$(dirname "$0")/.."
profile=$(mktemp -d)
export XDG_DATA_HOME="$profile"
trap 'rm -rf -- "$profile"' EXIT
for step in set check reset migrate; do
    "${GODOT:-godot}" --headless --path . -s tools/settings_persist_test.gd -- "$step"
done
