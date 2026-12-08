#!/usr/bin/env bash
# Equivalence and fail-closed verification for the pmat-book poka-yoke gates.
#
# What this asserts, and what it deliberately does not:
#
#   ASSERTED   exit codes and counts that are DERIVED at run time from the
#              corpus actually being measured, never from a constant baked into
#              this file. A hard-coded "246 paths" fails the moment a chapter
#              gains a command, which is the gate working, not the test.
#   ASSERTED   JOBS=1 and JOBS=4 produce identical verdicts and counts.
#   ASSERTED   a lost or failed batch worker makes the gate exit 2 (fail closed).
#   NOT ASSERTED  wall-clock time. Elapsed seconds are logged for information
#              only. Timing budgets on a shared CI runner are noise, and a test
#              that goes red on a slow machine teaches people to ignore it.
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
info() { echo "  info [$1]: $2"; }

# 1. verify-documented-flags.sh --compare-report names a planted regression.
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

# 2. commands-equivalence: JOBS=1 and JOBS=4 must agree exactly.
# The fixture is deterministic. The expected distinct-path count is derived from
# the fixture's own text by an independent extraction, not typed in as a constant.
mkdir -p "$WORK/cmd-src"
cat > "$WORK/cmd-src/ch.md" <<'EOF'
```bash
pmat analyze complexity --path .
pmat analyze tdg .
pmat analyze complexity --path . --bogus-speed-flag
```
EOF
expected_cmd=$(grep -ohE '(^|\$ |[[:space:]])pmat +[a-z][a-z0-9-]*( +[a-z][a-z0-9-]*)?' "$WORK"/cmd-src/*.md \
    | sed -E 's/^.*pmat +//' | sort -u | wc -l | tr -d ' ')

# Pass 1 measures the bad count with a permissive baseline; pass 2 ratchets to it.
printf '999\n' > "$WORK/cmd.baseline"
JOBS=1 bash scripts/verify-documented-commands.sh --src "$WORK/cmd-src" --baseline "$WORK/cmd.baseline" >"$WORK/cmd-probe.log" 2>&1
bad_now=$(awk '/checked/ { print $8 }' "$WORK/cmd-probe.log")
if [ -z "$bad_now" ]; then
    fail "commands-equivalence" "could not read the unresolved count from the probe run"
else
    printf '%s\n' "$bad_now" > "$WORK/cmd.baseline"
    t0=$SECONDS
    JOBS=1 bash scripts/verify-documented-commands.sh --src "$WORK/cmd-src" --baseline "$WORK/cmd.baseline" >"$WORK/cmd-j1.log" 2>&1; st1=$?
    JOBS=4 bash scripts/verify-documented-commands.sh --src "$WORK/cmd-src" --baseline "$WORK/cmd.baseline" >"$WORK/cmd-j4.log" 2>&1; st4=$?
    info "commands-equivalence" "JOBS=1 and JOBS=4 sweeps took $((SECONDS - t0))s together (informational)"
    if [ "$st1" -eq "$st4" ] \
        && [ "$(awk '/checked/' "$WORK/cmd-j1.log")" = "$(awk '/checked/' "$WORK/cmd-j4.log")" ] \
        && grep -qF -- "checked $expected_cmd distinct" "$WORK/cmd-j1.log" \
        && grep -qF -- "checked $expected_cmd distinct" "$WORK/cmd-j4.log"; then
        pass "commands-equivalence" "JOBS=1 and JOBS=4 agree (exit $st1) over $expected_cmd derived path(s)"
    else
        fail "commands-equivalence" "JOBS=1 exit $st1, JOBS=4 exit $st4, or counts differ from derived $expected_cmd"
    fi
fi

# 3. flags-equivalence: the sweep must probe exactly the corpus --list reports.
# The expected count is derived from --list at run time, not typed in.
expected_flags=$(bash scripts/verify-documented-flags.sh --list | wc -l | tr -d ' ')
t0=$SECONDS
bash scripts/verify-documented-flags.sh --no-ratchet >"$WORK/t3.log" 2>&1; st3=$?
info "flags-equivalence" "parse sweep took $((SECONDS - t0))s (informational)"
if [ "$st3" -eq 0 ] && grep -qF -- "PROBED=$expected_flags MODE=" "$WORK/t3.log"; then
    pass "flags-equivalence" "PROBED=$expected_flags matches the derived corpus"
else
    fail "flags-equivalence" "exit $st3, or PROBED differs from derived $expected_flags"
fi

# 4. commands-lost-result-fail-closed: a worker that loses a result, or dies,
# must make the gate exit 2. Each mutant is a copy of the real script with one
# targeted change, built by bash string substitution on the copy.
lost="$WORK/lost"
mkdir -p "$lost/scripts" "$lost/src"
cat > "$lost/src/ch.md" <<'EOF'
```bash
pmat analyze complexity --path .
pmat analyze tdg .
```
EOF
printf '0\n' > "$lost/baseline"
orig=$(<scripts/verify-documented-commands.sh)

# Mutant A: the worker silently drops the result for one path. The replacement
# deliberately avoids '&', which bash 5.2 expands inside ${var/pat/rep}.
drop=${orig/'for p in "$@"; do'/'for p in "$@"; do [ "$p" != "analyze complexity" ] || continue;'}
printf '%s\n' "$drop" > "$lost/scripts/verify-documented-commands.sh"
chmod +x "$lost/scripts/verify-documented-commands.sh"
bash "$lost/scripts/verify-documented-commands.sh" --src "$lost/src" --baseline "$lost/baseline" >"$WORK/lost-a.log" 2>&1; sta=$?
if [ "$sta" -eq 2 ] && grep -qF -- "lost worker result" "$WORK/lost-a.log"; then
    pass "commands-lost-result" "dropped worker result exits 2 with a lost-result diagnostic"
else
    fail "commands-lost-result" "dropped worker result: expected exit 2 + 'lost worker result', got exit $sta"
fi

# Mutant B: the worker process itself exits nonzero (1), so xargs exits 123.
died=${orig/'"--probe-batch" ]; then'/'"--probe-batch" ]; then exit 1;'}
printf '%s\n' "$died" > "$lost/scripts/verify-documented-commands.sh"
chmod +x "$lost/scripts/verify-documented-commands.sh"
bash "$lost/scripts/verify-documented-commands.sh" --src "$lost/src" --baseline "$lost/baseline" >"$WORK/lost-b.log" 2>&1; stb=$?
if [ "$stb" -eq 2 ] && grep -qF -- "xargs exited 123" "$WORK/lost-b.log"; then
    pass "commands-lost-result" "failed batch worker exits 2 with xargs exited 123 diagnostic"
else
    fail "commands-lost-result" "failed worker: expected exit 2 + 'xargs exited 123', got exit $stb"
fi

echo ""
if [ "$fails" -ne 0 ]; then
    echo "FAIL: $fails equivalence/fail-closed assertion(s) failed." >&2
    exit 1
fi
echo "PASS: all 4 equivalence/fail-closed assertions passed."
