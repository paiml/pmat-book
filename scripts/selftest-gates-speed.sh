#!/usr/bin/env bash
# Equivalence and fail-closed verification for the pmat-book poka-yoke gates.
#
# What this asserts, and what it deliberately does not:
#
#   ASSERTED   exit codes and counts that are DERIVED at run time from the
#              corpus actually being measured, never from a constant baked into
#              this file. A hard-coded "246 paths" fails the moment a chapter
#              gains a command, which is the gate working, not the test.
#   ASSERTED   JOBS=1 and JOBS=4 produce identical verdicts and counts, over a
#              corpus large enough that xargs fans out to several workers.
#   ASSERTED   a lost or failed batch worker makes the gate exit 2 (fail closed).
#   ASSERTED   --compare-report names only the NEW failures, never a pre-existing one.
#   ASSERTED   a missing or empty --compare-report makes the gate exit 2.
#   ASSERTED   exit 2 with a non-clap application message is not a parse failure.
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
PASS_COUNT=0
# pass() is the ONLY place the assertion count grows, so the summary line below
# always reports exactly how many assertions ran and passed.
pass() { PASS_COUNT=$((PASS_COUNT + 1)); echo "  PASS [$1]: $2"; }
fail() { echo "  FAIL [$1]: $2" >&2; fails=$((fails + 1)); }
info() { echo "  info [$1]: $2"; }

# 1. --compare-report names ONLY the planted regression. The base report carries
# a PRE-EXISTING failure; the candidate adds one NEW failure. The gate must report
# exactly one new command, and must not name the pre-existing one.
mkdir -p "$WORK/base-src" "$WORK/mut-src"
cat > "$WORK/base-src/ch.md" <<'EOF'
```bash
pmat analyze complexity --path .
pmat analyze complexity --path . --preexisting-bogus-flag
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
    bash scripts/verify-documented-flags.sh --src "$WORK/mut-src" --baseline "$WORK/zero.baseline" --compare-report "$WORK/base.tsv" >"$WORK/t1b.log" 2>&1; st=$?
    if [ "$st" -eq 1 ] && grep -qF -- "--bogus-speed-flag" "$WORK/t1b.log"; then
        pass "compare-report" "exited 1 and named --bogus-speed-flag using precomputed report"
    else
        fail "compare-report" "expected exit 1 naming --bogus-speed-flag, got exit $st"
    fi
    if grep -qF -- "1 command(s) fail here that did NOT fail in the comparison tree" "$WORK/t1b.log" \
        && ! grep -qF -- "--preexisting-bogus-flag" "$WORK/t1b.log"; then
        pass "compare-report-new-only" "reported exactly 1 new failure and did not name the pre-existing one"
    else
        fail "compare-report-new-only" "pre-existing failure was reported as new, or the new count is not 1"
    fi
else
    fail "compare-report" "baseline sweep failed"
fi

# 2. --compare-report fails CLOSED. An explicit report that is missing or empty
# must exit 2, even on a run that is a regression. No silent fallback to a derived
# comparison tree.
bash scripts/verify-documented-flags.sh --src "$WORK/mut-src" --baseline "$WORK/zero.baseline" \
    --compare-report "$WORK/does-not-exist.tsv" >"$WORK/cr-missing.log" 2>&1; st_missing=$?
: > "$WORK/empty.tsv"
bash scripts/verify-documented-flags.sh --src "$WORK/mut-src" --baseline "$WORK/zero.baseline" \
    --compare-report "$WORK/empty.tsv" >"$WORK/cr-empty.log" 2>&1; st_empty=$?
if [ "$st_missing" -eq 2 ] && grep -qF -- "--compare-report" "$WORK/cr-missing.log"; then
    pass "compare-report-missing" "missing --compare-report exits 2 with a named diagnostic"
else
    fail "compare-report-missing" "missing --compare-report: expected exit 2, got $st_missing"
fi
if [ "$st_empty" -eq 2 ] && grep -qF -- "--compare-report" "$WORK/cr-empty.log"; then
    pass "compare-report-empty" "empty --compare-report exits 2 with a named diagnostic"
else
    fail "compare-report-empty" "empty --compare-report: expected exit 2, got $st_empty"
fi

# 3. exit 2 with an APPLICATION message is not a parse failure. The stub exits 2
# and prints `error:` with no clap wording. It must be classified RAN (exit2-app-error),
# so PARSE_FAILURES stays 0, and it must be shown in the NOTICE rather than dropped.
mkdir -p "$WORK/exit2-src" "$WORK/stub-bin"
cat > "$WORK/exit2-src/ch.md" <<'EOF'
```bash
pmat analyze complexity --path .
```
EOF
cat > "$WORK/stub-bin/pmat" <<'EOF'
#!/usr/bin/env bash
# Stub pmat: every invocation exits 2 with a NON-clap application message.
echo "error: database is locked" >&2
exit 2
EOF
chmod +x "$WORK/stub-bin/pmat"
PMAT="$WORK/stub-bin/pmat" bash scripts/verify-documented-flags.sh --src "$WORK/exit2-src" --no-ratchet >"$WORK/exit2.log" 2>&1; st_e2=$?
if [ "$st_e2" -eq 0 ] && grep -qF -- "PARSE_FAILURES=0 PROBED=1 " "$WORK/exit2.log" \
    && grep -qF -- "database is locked" "$WORK/exit2.log"; then
    pass "exit2-app-error" "exit 2 with a non-clap message is RAN, not PARSE (PARSE_FAILURES=0) and is listed"
else
    fail "exit2-app-error" "non-clap exit 2 was counted as a parse failure, or was not listed (exit $st_e2)"
fi

# 4. commands-equivalence: JOBS=1 and JOBS=4 must agree exactly, over a corpus
# that needs MORE THAN ONE xargs batch (-n 16). With 24 distinct paths, JOBS=4
# runs two workers at once. Several paths do not resolve, so the bad count is
# non-trivial. The expected count is derived from the fixture's text, not typed in.
mkdir -p "$WORK/cmd-src"
cat > "$WORK/cmd-src/ch.md" <<'EOF'
```bash
pmat context
pmat analyze complexity --path .
pmat analyze tdg .
pmat analyze satd --path .
pmat analyze dead-code --path .
pmat analyze comprehensive -p .
pmat analyze duplicates -p .
pmat analyze churn --path .
pmat analyze graph-metrics --path .
pmat analyze cohesion --path .
pmat analyze coupling --path .
pmat analyze defect-prediction --path .
pmat analyze deep-context --path .
pmat analyze sub-agents --path .
pmat analyze bogus-alpha --path .
pmat analyze bogus-beta --path .
pmat bogus-gamma --path .
pmat bogus-delta
pmat bogus-epsilon sub
pmat architecture
pmat rules
pmat mutate
pmat tdg-bogus .
pmat report
pmat demo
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
    if [ "$expected_cmd" -gt 16 ]; then
        pass "commands-multi-worker" "fixture has $expected_cmd distinct paths, more than one -n 16 batch"
    else
        fail "commands-multi-worker" "fixture has only $expected_cmd paths; JOBS=4 would not fan out"
    fi
    if [ "$st1" -eq "$st4" ] \
        && [ "$(awk '/checked/' "$WORK/cmd-j1.log")" = "$(awk '/checked/' "$WORK/cmd-j4.log")" ] \
        && grep -qF -- "checked $expected_cmd distinct" "$WORK/cmd-j1.log" \
        && grep -qF -- "checked $expected_cmd distinct" "$WORK/cmd-j4.log"; then
        pass "commands-equivalence" "JOBS=1 and JOBS=4 agree (exit $st1) over $expected_cmd derived path(s)"
    else
        fail "commands-equivalence" "JOBS=1 exit $st1, JOBS=4 exit $st4, or counts differ from derived $expected_cmd"
    fi
    # Both verdicts must occur, or the equivalence above compares two empty sets.
    ok_j4=$(awk '/checked/ { print $6 }' "$WORK/cmd-j4.log")
    bad_j4=$(awk '/checked/ { print $8 }' "$WORK/cmd-j4.log")
    if [ "${ok_j4:-0}" -gt 0 ] && [ "${bad_j4:-0}" -gt 0 ]; then
        pass "commands-mixed-verdicts" "JOBS=4 resolved $ok_j4 and left $bad_j4 unresolved, so both verdicts were compared"
    else
        fail "commands-mixed-verdicts" "expected both resolving and unresolved paths, got ok=$ok_j4 bad=$bad_j4"
    fi
fi

# 5. flags-equivalence: the sweep must probe exactly the corpus --list reports.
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

# 6. commands-lost-result-fail-closed: a worker that loses a result, or dies,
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
# shellcheck disable=SC2016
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
    echo "FAIL: $fails of $((PASS_COUNT + fails)) assertion(s) failed." >&2
    exit 1
fi
echo "PASS: all $PASS_COUNT assertions passed."
