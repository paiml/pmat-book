#!/bin/bash
# TDD Check: every tests/ch*/*.sh script is named by at least one Makefile target.
# A script that no target names can never run under `make`. Fails (exit 1) and
# prints each unnamed path. Issue #6.

set -euo pipefail

cd "$(dirname "$0")/.."

echo "=== Checking that every chapter test script is named by a Makefile target ==="

total=0
unnamed=0
for script in tests/ch*/*.sh; do
    total=$((total + 1))
    # Whole-token match: a path must not be a prefix of a longer file name.
    if ! grep -qwF -- "$script" Makefile; then
        unnamed=$((unnamed + 1))
        echo "UNNAMED: $script"
    fi
done

echo "Scripts: $total, named by a target: $((total - unnamed)), unnamed: $unnamed"

if [ "$unnamed" -gt 0 ]; then
    echo "❌ $unnamed chapter test script(s) are named by no Makefile target"
    exit 1
fi

echo "✅ Every chapter test script is named by a Makefile target"
