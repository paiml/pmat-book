#!/usr/bin/env bash
# Speed + equivalence verification for pmat-book poka-yoke gates.
# Proves optimizations preserve exact failure counts and naming while meeting
# wall-clock targets (baseline on main: commands=3.84s, flags=11.04s, selftest=135.73s).

set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || { echo "FAIL: cannot cd to the book root" >&2; exit 2; }

PMAT="${PMAT:-pmat}"
if ! command -v "$PMAT" >/dev/null 2>&1; then
    echo "FAIL: '$PMAT' is not on PATH." >&2
    exit 2
fi

WORK=$(mktemp -d "/tmp/pmat-book-speed-test.XXXXXXXX") || exit 2
cleanup() {
    [[ -n "$WORK" && "$WORK" == /tmp/* ]] && rm -rf "$WORK"
}
trap cleanup EXIT INT TERM

fails=0
pass() { echo "  PASS [$1]: $2"; }
fail() { echo "  FAIL [$1]: $2" >&2; fails=$((fails + 1)); }

# 1. verify-documented-flags.sh supports --compare-report FILE and names planted regression
mkdir -p "$WORK/base-src" "$WORK/mut-src"
cat > "$WORK/base-src/ch.md" <<'EOF'
```bash
pmat analyze complexity --path .
```
EOF
cp "$WORK/base-src/ch.md" "$WORK/mut-src/ch.md"
cat >> "$WORK/mut-src/ch.md" <<'EOF'
```bash
pmat analyze complexity --path . --bogus-speed-flag
```
EOF
printf '0\n' > "$WORK/zero.baseline"
if bash scripts/verify-documented-flags.sh --src "$WORK/base-src" --no-ratchet --report "$WORK/base.tsv" >"$WORK/t1a.log" 2>&1; then
    if bash scripts/verify-documented-flags.sh --src "$WORK/mut-src" --baseline "$WORK/zero.baseline" --compare-report "$WORK/base.tsv" >"$WORK/t1b.log" 2>&1; then
        fail "compare-report" "gate exited 0 on planted regression with --compare-report"
    else
        st=$?
        if [ "$st" -eq 1 ] && grep -qF -- "--bogus-speed-flag" "$WORK/t1b.log"; then
            pass "compare-report" "exited 1 and named --bogus-speed-flag using precomputed report"
        else
            fail "compare-report" "expected exit 1 naming --bogus-speed-flag, got exit $st"
        fi
    fi
else
    fail "compare-report" "baseline sweep failed"
fi

# 2. verify-documented-commands.sh completes within 2s and checks all 246 paths
t0=$SECONDS
if bash scripts/verify-documented-commands.sh >"$WORK/t2.log" 2>&1; then
    dt=$((SECONDS - t0))
    if [ "$dt" -le 2 ] && grep -q "checked 246 distinct subcommand path(s)" "$WORK/t2.log"; then
        pass "commands-speed" "246 paths verified in ${dt}s (<= 2s budget)"
    else
        fail "commands-speed" "took ${dt}s (> 2s budget) or count mismatch"
    fi
else
    fail "commands-speed" "verify-documented-commands.sh failed"
fi

# 3. verify-documented-flags.sh completes within 4s and probes all 1012 commands
t0=$SECONDS
if bash scripts/verify-documented-flags.sh >"$WORK/t3.log" 2>&1; then
    dt=$((SECONDS - t0))
    if [ "$dt" -le 4 ] && grep -q "PROBED=1012 " "$WORK/t3.log"; then
        pass "flags-speed" "1012 commands probed in ${dt}s (<= 4s budget)"
    else
        fail "flags-speed" "took ${dt}s (> 4s budget) or PROBED mismatch"
    fi
else
    fail "flags-speed" "verify-documented-flags.sh failed"
fi

echo ""
if [ "$fails" -ne 0 ]; then
    echo "FAIL: $fails speed/equivalence assertion(s) failed." >&2
    exit 1
fi
echo "PASS: all 3 speed/equivalence assertions passed."
