#!/bin/bash
# TDD Check: every tests/ch*/*.sh script is named by at least one Makefile target.
# A script that no target names can never run under `make`. Fails (exit 1) and
# prints each unnamed path. Issue #6.
#
# `--selftest`: in a scratch copy, a comment-only mention must not count.

set -euo pipefail

cd "$(dirname "$0")/.."

if [ "${1:-}" = "--selftest" ]; then
    work=$(mktemp -d "${TMPDIR:-/tmp}/named-check.XXXXXX")
    cp Makefile "$work/"
    cp -r tests "$work/"
    mkdir -p "$work/tests/ch99"
    printf '#!/bin/bash\nexit 0\n' > "$work/tests/ch99/test_y.sh"

    # Case 1: a comment-only mention must NOT count as naming the script.
    printf '# tests/ch99/test_y.sh\n' >> "$work/Makefile"
    rc=0
    out=$(cd "$work" && bash tests/test_makefile_names_every_script.sh 2>&1) || rc=$?
    if [ "$rc" -ne 1 ] || ! grep -qF "UNNAMED: tests/ch99/test_y.sh" <<<"$out"; then
        echo "SELFTEST FAIL: comment-only mention accepted (rc=$rc)"
        echo "$out"
        exit 1
    fi

    # Case 2: restore the Makefile, add a real target line; the check must pass.
    cp Makefile "$work/"
    printf 'test-ch99-y:\n\t@bash tests/ch99/test_y.sh\n' >> "$work/Makefile"
    rc=0
    out=$(cd "$work" && bash tests/test_makefile_names_every_script.sh 2>&1) || rc=$?
    if [ "$rc" -ne 0 ]; then
        echo "SELFTEST FAIL: real target line not accepted (rc=$rc)"
        echo "$out"
        exit 1
    fi
    echo "SELFTEST PASS: comment-only mention rejected, real target accepted"
    exit 0
fi

echo "=== Checking that every chapter test script is named by a Makefile target ==="

# Whole-line comments cannot name a script (the Makefile has no trailing ` #`).
named_lines=$(grep -v '^[[:space:]]*#' Makefile || true)

total=0
unnamed=0
for script in tests/ch*/*.sh; do
    total=$((total + 1))
    # Whole-token match: a path must not be a prefix of a longer file name.
    if ! grep -qwF -- "$script" <<<"$named_lines"; then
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
