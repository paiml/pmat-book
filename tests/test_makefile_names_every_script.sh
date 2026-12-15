#!/bin/bash
# TDD Check: every tests/ch*/*.sh script is named by at least one Makefile target.
# A script that no target names can never run under `make`. Fails (exit 1) and
# prints each unnamed path. Issue #6.
#
# `--selftest`: in a scratch copy, a comment-only mention must not count.

set -euo pipefail

cd "$(dirname "$0")/.."

scratch_count() { local d=("${TMPDIR:-/tmp}"/named-check.*); if [ -e "${d[0]}" ]; then echo "${#d[@]}"; else echo 0; fi; }
if [ "${1:-}" = "--selftest" ]; then
    before=$(scratch_count)
    (   # subshell: its EXIT trap removes the scratch dir before the count below
        work=$(mktemp -d "${TMPDIR:-/tmp}/named-check.XXXXXX")
        trap 'case "$work" in "${TMPDIR:-/tmp}"/named-check.*) rm -rf -- "$work";; esac' EXIT
        cp Makefile "$work/Makefile.orig"
        cp -r tests "$work/"
        mkdir -p "$work/tests/ch99"
        printf '#!/bin/bash\nexit 0\n' > "$work/tests/ch99/test_y.sh"
        while IFS='|' read -r want text; do
            cp "$work/Makefile.orig" "$work/Makefile"
            printf '%b' "$text" >> "$work/Makefile"
            rc=0
            out=$(cd "$work" && bash tests/test_makefile_names_every_script.sh 2>&1 </dev/null) || rc=$?
            if [ "$want" = reject ] && { [ "$rc" -ne 1 ] || ! grep -qF "UNNAMED: tests/ch99/test_y.sh" <<<"$out"; }; then
                echo "SELFTEST FAIL: comment mention accepted (rc=$rc): $text"; echo "$out"; exit 1
            fi
            if [ "$want" = accept ] && [ "$rc" -ne 0 ]; then
                echo "SELFTEST FAIL: real target not accepted (rc=$rc): $text"; echo "$out"; exit 1
            fi
        done <<'CASES'
reject|# tests/ch99/test_y.sh\n
reject|foo:\n\t@echo hi # tests/ch99/test_y.sh\n
reject|foo: # tests/ch99/test_y.sh\n
reject|# note \\\ntests/ch99/test_y.sh\n
accept|test-ch99-y:\n\t@bash tests/ch99/test_y.sh\n
accept|foo:\n\techo "x#y"; bash tests/ch99/test_y.sh\n
accept|foo:\n\techo $$#; bash tests/ch99/test_y.sh\n
accept|foo:\n\tbash tests/ch99/test_y.sh # run\n
CASES
    ) || exit 1
    after=$(scratch_count)
    [ "$after" -eq "$before" ] || { echo "SELFTEST FAIL: scratch dir left behind ($before -> $after named-check dirs)"; exit 1; }
    echo "SELFTEST PASS: comment mentions rejected, real targets accepted, scratch dir removed"
    exit 0
fi

echo "=== Checking that every chapter test script is named by a Makefile target ==="

# Comments cannot name a script: join backslash continuations (a comment line
# ending in \ swallows the next line), drop whole-line comments, then trailing ones.
named_lines=$(sed -e ':a' -e '/\\$/{N;s/\\\n//;ba' -e '}' Makefile | grep -v '^[[:space:]]*#' | sed 's/[[:space:]]#.*$//' || true)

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
