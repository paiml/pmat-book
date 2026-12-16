#!/usr/bin/env bash
# Equivalence and fail-closed verification for the pmat-book poka-yoke gates.
#
# What this asserts, and what it deliberately does not:
#
#   ASSERTED   exit codes and counts that are DERIVED at run time from the
#              corpus actually being measured, never from a constant baked into
#              this file. A hard-coded "246 paths" fails the moment a chapter
#              gains a command, which is the gate working, not the test.
#   ASSERTED   JOBS=1 and JOBS=4 produce identical FULL per-path verdicts (every
#              resolved and unresolved path, not only the summary count) for the
#              commands gate, and identical per-command verdicts and failure counts
#              for the flags gate, over corpora that fan out to several workers.
#   ASSERTED   a lost or failed batch worker makes the gate exit 2 (fail closed),
#              for both gates, including a flags worker that exits nonzero.
#   ASSERTED   --compare-report names only the NEW failures, never a pre-existing one.
#   ASSERTED   a missing, empty, or non-regular (e.g. a directory) --compare-report
#              makes the gate exit 2.
#   ASSERTED   flags --jobs 0 and --jobs 08 match --jobs 1 (0 is unlimited, 08 is
#              decimal), and --jobs abc or an empty value exits 2 with a named diagnostic.
#   ASSERTED   exit 2 with a non-clap application message is UNMEASURED: the gate
#              exits 2 and names the case, and it is never a parse failure.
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

SCRATCH_BASE="${TMPDIR:-/tmp}"
WORK=$(mktemp -d "$SCRATCH_BASE/pmat-book-speed-test.XXXXXXXX") || exit 2
cleanup() {
    # Remove only the directory this run made, under the base it was made in.
    [[ -n "$WORK" && "$WORK" == "$SCRATCH_BASE"/pmat-book-speed-test.* ]] && rm -rf "$WORK"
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

# 2b. A DIRECTORY is not a comparison report. It passes -s and -r, and awk then
# reads nothing from it, so the gate would compare against an empty set and
# report every failure as new. It must refuse with exit 2 instead.
mkdir -p "$WORK/cr-dir"
bash scripts/verify-documented-flags.sh --src "$WORK/mut-src" --baseline "$WORK/zero.baseline" \
    --compare-report "$WORK/cr-dir" >"$WORK/cr-dir.log" 2>&1; st_dir=$?
if [ "$st_dir" -eq 2 ] && grep -qF -- "--compare-report" "$WORK/cr-dir.log"; then
    pass "compare-report-directory" "a directory passed as --compare-report exits 2 with a named diagnostic"
else
    fail "compare-report-directory" "directory as --compare-report: expected exit 2, got $st_dir"
fi

# 3. exit 2 with an APPLICATION message is UNMEASURED, not a parse failure (main's
# #126 rule). The stub answers the canary the way clap does, so the gate's own
# self-check passes and the exit 2 below can only come from the documented command.
# The stub answers every other invocation with a NON-clap message and exit 2. The
# assertion pins the exit to the diagnostic: exit 2, the UNMEASURED case named, the
# probe count of 1, the message shown, and no canary failure anywhere in the log.
mkdir -p "$WORK/exit2-src" "$WORK/stub-bin"
cat > "$WORK/exit2-src/ch.md" <<'EOF'
```bash
pmat analyze complexity --path .
```
EOF
cat > "$WORK/stub-bin/pmat" <<'EOF'
#!/usr/bin/env bash
# Stub pmat: --version succeeds, the canary flag gets clap's own usage error, and
# every other invocation exits 2 with a NON-clap application message.
case "$*" in
    --version) exit 0 ;;
    *--canary-*) echo "error: unexpected argument '--canary-no-such-flag' found" >&2; exit 2 ;;
esac
echo "error: database is locked" >&2
exit 2
EOF
chmod +x "$WORK/stub-bin/pmat"
PMAT="$WORK/stub-bin/pmat" bash scripts/verify-documented-flags.sh --src "$WORK/exit2-src" --no-ratchet >"$WORK/exit2.log" 2>&1; st_e2=$?
if [ "$st_e2" -eq 2 ] \
    && grep -qF -- "NOT MEASURED (exit2-app-error)" "$WORK/exit2.log" \
    && grep -qF -- "FAIL: 1 probe(s) not measured" "$WORK/exit2.log" \
    && grep -qF -- "database is locked" "$WORK/exit2.log" \
    && ! grep -qF -- "canary" "$WORK/exit2.log"; then
    pass "exit2-app-error" "exit 2 with a non-clap message is UNMEASURED (exit2-app-error), the gate exits 2, and the canary passed"
else
    fail "exit2-app-error" "expected exit 2 with NOT MEASURED (exit2-app-error) and no canary failure, got exit $st_e2"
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
    JOBS=1 bash scripts/verify-documented-commands.sh --src "$WORK/cmd-src" --baseline "$WORK/cmd.baseline" \
        --report "$WORK/cmd-j1.tsv" >"$WORK/cmd-j1.log" 2>&1; st1=$?
    JOBS=4 bash scripts/verify-documented-commands.sh --src "$WORK/cmd-src" --baseline "$WORK/cmd.baseline" \
        --report "$WORK/cmd-j4.tsv" >"$WORK/cmd-j4.log" 2>&1; st4=$?
    info "commands-equivalence" "JOBS=1 and JOBS=4 sweeps took $((SECONDS - t0))s together (informational)"
    if [ "$expected_cmd" -gt 16 ]; then
        pass "commands-multi-worker" "fixture has $expected_cmd distinct paths, more than one -n 16 batch"
    else
        fail "commands-multi-worker" "fixture has only $expected_cmd paths; JOBS=4 would not fan out"
    fi
    # The FULL sorted verdict, line for line: one VERDICT<TAB>path per path. The
    # summary count alone can match while two paths swap verdicts.
    if [ "$st1" -eq "$st4" ] \
        && [ -s "$WORK/cmd-j1.tsv" ] \
        && cmp -s "$WORK/cmd-j1.tsv" "$WORK/cmd-j4.tsv" \
        && [ "$(wc -l < "$WORK/cmd-j4.tsv" | tr -d ' ')" -eq "$expected_cmd" ] \
        && grep -qF -- "checked $expected_cmd distinct" "$WORK/cmd-j1.log" \
        && grep -qF -- "checked $expected_cmd distinct" "$WORK/cmd-j4.log"; then
        pass "commands-equivalence" "JOBS=1 and JOBS=4 agree (exit $st1) on every verdict over $expected_cmd derived path(s)"
    else
        fail "commands-equivalence" "JOBS=1 exit $st1, JOBS=4 exit $st4, or the per-path verdicts differ (derived $expected_cmd)"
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

# Shared synthetic corpus for sections 7 and 8: 28 clean and 8 parse-failing commands,
# 36 in all. The flags sweep packs up to 32 commands per worker and never more than
# ceil(n/JOBS), so at --jobs 1 this is two batches (32 + 4) and at --jobs 4 it is four
# batches of 9: more than one batch at both settings. Application errors (exit 2 with a
# non-clap message) are NOT in this corpus: main's #126 rule makes them UNMEASURED, which
# exits 2 and would end the comparison. They have their own run in section 7b. The stub
# pmat is deterministic: --version succeeds, the canary and --bogus-* get clap's own
# `unexpected argument`, and `app-fail` gets an application exit 2. Every verdict class
# is exercised and none depends on the machine's real pmat.
flags_eq="$WORK/flags-eq"
mkdir -p "$flags_eq/src" "$flags_eq/bin"
cat > "$flags_eq/bin/pmat" <<'EOF'
#!/usr/bin/env bash
# Deterministic stand-in for pmat, used only by this selftest.
case "$*" in
    --version) exit 0 ;;
    *--canary-*|*--bogus-*) echo "error: unexpected argument '--bogus' found" >&2; exit 2 ;;
    *app-fail*) echo "error: database is locked" >&2; exit 2 ;;
esac
exit 0
EOF
chmod +x "$flags_eq/bin/pmat"
{
    echo '```bash'
    for i in $(seq 1 28); do echo "pmat analyze complexity --path . --top $i"; done
    for i in $(seq 1 8);  do echo "pmat analyze complexity --path . --bogus-$i"; done
    echo '```'
} > "$flags_eq/src/ch.md"
flags_n=$(PMAT="$flags_eq/bin/pmat" bash scripts/verify-documented-flags.sh --src "$flags_eq/src" --list \
    | wc -l | tr -d ' ')

# 7. flags-jobs-equivalence: the flags sweep must reach the same per-command
# verdicts and the same failure count whatever the fan-out. Compared: the FULL
# sorted --report, line for line, and the PARSE_FAILURES count. The expected
# counts are the fixture's own: 28 clean, 8 parse failures, 36 commands.
expected_clean=28; expected_parse=8
PMAT="$flags_eq/bin/pmat" bash scripts/verify-documented-flags.sh --src "$flags_eq/src" --no-ratchet \
    --jobs 1 --report "$flags_eq/j1.tsv" >"$flags_eq/j1.log" 2>&1; sf1=$?
PMAT="$flags_eq/bin/pmat" bash scripts/verify-documented-flags.sh --src "$flags_eq/src" --no-ratchet \
    --jobs 4 --report "$flags_eq/j4.tsv" >"$flags_eq/j4.log" 2>&1; sf4=$?
sort "$flags_eq/j1.tsv" > "$flags_eq/j1.sorted" 2>/dev/null
sort "$flags_eq/j4.tsv" > "$flags_eq/j4.sorted" 2>/dev/null
pf1=$(awk -F= '/^PARSE_FAILURES=/ { split($2, a, " "); print a[1] }' "$flags_eq/j1.log")
pf4=$(awk -F= '/^PARSE_FAILURES=/ { split($2, a, " "); print a[1] }' "$flags_eq/j4.log")
if [ "$flags_n" -eq $((expected_clean + expected_parse)) ] && [ "$flags_n" -gt 32 ]; then
    pass "flags-multi-batch" "flags fixture has $flags_n commands: more than one batch at --jobs 1 (32 per worker) and at --jobs 4 (ceil(n/4) per worker)"
else
    fail "flags-multi-batch" "flags fixture has $flags_n commands, expected $((expected_clean + expected_parse)) and more than 32; --jobs 1 would not split into two batches"
fi
if [ "$sf1" -eq 0 ] && [ "$sf4" -eq 0 ] && [ -s "$flags_eq/j1.sorted" ] \
    && cmp -s "$flags_eq/j1.sorted" "$flags_eq/j4.sorted" \
    && [ "$pf1" = "$expected_parse" ] && [ "$pf4" = "$expected_parse" ] \
    && [ "$(wc -l < "$flags_eq/j4.sorted" | tr -d ' ')" -eq "$flags_n" ]; then
    pass "flags-jobs-equivalence" "--jobs 1 and --jobs 4 agree on every verdict and on PARSE_FAILURES=$pf4 over $flags_n commands"
else
    fail "flags-jobs-equivalence" "--jobs 1 exit $sf1, --jobs 4 exit $sf4, PARSE_FAILURES $pf1/$pf4 (want $expected_parse), or verdicts differ"
fi
# Every verdict class in this corpus must occur with its exact count, and the PARSE
# count must equal the PARSE lines actually reported.
n_ok=$(awk -F'\t' '$1 == "OK" { c++ } END { print c + 0 }' "$flags_eq/j4.sorted")
n_parse=$(awk -F'\t' '$1 == "PARSE" { c++ } END { print c + 0 }' "$flags_eq/j4.sorted")
if [ "$n_ok" -eq "$expected_clean" ] && [ "$n_parse" -eq "$expected_parse" ] && [ "$n_parse" = "$pf4" ]; then
    pass "flags-mixed-verdicts" "clean $n_ok and parse failure $n_parse at --jobs 4; PARSE lines match PARSE_FAILURES"
else
    fail "flags-mixed-verdicts" "expected clean $expected_clean and parse $expected_parse with PARSE lines = PARSE_FAILURES; got ok=$n_ok parse=$n_parse pf=$pf4"
fi

# 7b. Application errors are UNMEASURED at every fan-out. The four commands below each
# exit 2 with a non-clap message. The gate must exit 2 and list all four as NOT MEASURED,
# at --jobs 1 and at --jobs 4. With four commands, --jobs 4 gives four batches of one, so
# every worker really runs. No PARSE_FAILURES line is printed: the sweep never reaches
# its count, so nothing is counted, not even as a parse failure.
app_dir="$WORK/flags-app"
mkdir -p "$app_dir/src"
{
    echo '```bash'
    for i in 1 2 3 4; do echo "pmat report-app-fail --path . --run $i"; done
    echo '```'
} > "$app_dir/src/ch.md"
PMAT="$flags_eq/bin/pmat" bash scripts/verify-documented-flags.sh --src "$app_dir/src" --no-ratchet \
    --jobs 1 >"$app_dir/j1.log" 2>&1; sa1=$?
PMAT="$flags_eq/bin/pmat" bash scripts/verify-documented-flags.sh --src "$app_dir/src" --no-ratchet \
    --jobs 4 >"$app_dir/j4.log" 2>&1; sa4=$?
na1=$(grep -cF -- "NOT MEASURED (exit2-app-error)" "$app_dir/j1.log")
na4=$(grep -cF -- "NOT MEASURED (exit2-app-error)" "$app_dir/j4.log")
if [ "$sa1" -eq 2 ] && [ "$na1" -eq 4 ] && grep -qF -- "FAIL: 4 probe(s) not measured" "$app_dir/j1.log" \
    && ! grep -qF -- "PARSE_FAILURES=" "$app_dir/j1.log"; then
    pass "flags-app-error-jobs1" "--jobs 1: 4 application errors exit 2 as NOT MEASURED (exit2-app-error), none counted"
else
    fail "flags-app-error-jobs1" "--jobs 1: expected exit 2 with 4 NOT MEASURED lines, got exit $sa1 and $na1 lines"
fi
if [ "$sa4" -eq 2 ] && [ "$na4" -eq 4 ] && grep -qF -- "FAIL: 4 probe(s) not measured" "$app_dir/j4.log" \
    && ! grep -qF -- "PARSE_FAILURES=" "$app_dir/j4.log"; then
    pass "flags-app-error-jobs4" "--jobs 4: 4 application errors exit 2 as NOT MEASURED (exit2-app-error), none counted"
else
    fail "flags-app-error-jobs4" "--jobs 4: expected exit 2 with 4 NOT MEASURED lines, got exit $sa4 and $na4 lines"
fi

# 8. flags probe-worker failure is a measurement failure. Two mutants of the real
# flags script, one per way a worker can fail: the worker process exits 1 (xargs
# then exits 123), or it silently drops one command's result (the completeness
# check must catch the short count). Both must exit 2 and never report a count.
fl="$WORK/flags-lost"
mkdir -p "$fl/scripts" "$fl/src"
cp scripts/extract-documented-commands.awk "$fl/scripts/"
cp "$flags_eq/src/ch.md" "$fl/src/ch.md"
fl_orig=$(<scripts/verify-documented-flags.sh)

# Mutant C: the batch worker exits 1 before probing anything.
died=${fl_orig/'"--probe-batch" ]; then'/'"--probe-batch" ]; then exit 1;'}
printf '%s\n' "$died" > "$fl/scripts/verify-documented-flags.sh"
# xargs execs the script directly, so the mutant must be executable. Without this
# the sweep exits 126 (permission denied) and the assertion below would pass for
# the wrong reason.
chmod +x "$fl/scripts/verify-documented-flags.sh"
PMAT="$flags_eq/bin/pmat" bash "$fl/scripts/verify-documented-flags.sh" --src "$fl/src" --no-ratchet \
    >"$WORK/fl-died.log" 2>&1; st_fd=$?
if [ "$st_fd" -eq 2 ] && grep -qF -- "xargs exited 123" "$WORK/fl-died.log"; then
    pass "flags-worker-died" "a flags worker that exits 1 makes the gate exit 2 with an xargs exited 123 diagnostic"
else
    fail "flags-worker-died" "failed flags worker: expected exit 2 + 'xargs exited 123', got exit $st_fd"
fi

# Mutant D: the batch worker drops the result for one command. The sweep must
# notice the short count (35 probed of 36) rather than certify it. The single
# quotes are deliberate: the pattern is the script's literal text, not an expansion.
# shellcheck disable=SC2016
drop=${fl_orig/'for cmd in "$@"; do'/'for cmd in "$@"; do [ "$cmd" != "pmat analyze complexity --path . --top 1" ] || continue;'}
printf '%s\n' "$drop" > "$fl/scripts/verify-documented-flags.sh"
chmod +x "$fl/scripts/verify-documented-flags.sh"
PMAT="$flags_eq/bin/pmat" bash "$fl/scripts/verify-documented-flags.sh" --src "$fl/src" --no-ratchet \
    >"$WORK/fl-drop.log" 2>&1; st_fdrop=$?
if [ "$st_fdrop" -eq 2 ] && grep -qF -- "FAIL: probed" "$WORK/fl-drop.log"; then
    pass "flags-lost-result" "a flags worker that drops a result makes the gate exit 2 with a probed-count diagnostic"
else
    fail "flags-lost-result" "dropped flags result: expected exit 2 + 'FAIL: probed', got exit $st_fdrop"
fi

# 9. flags --jobs values, each with main's verdict. 0 is main's "unlimited" (xargs -P 0):
# it must not divide by zero, and must give the same verdicts as --jobs 1. 08 is
# decimal 8, not octal: same verdicts as --jobs 1. abc and an empty value are
# configuration errors: exit 2 with a named diagnostic, and no probe runs. All four use
# the stub pmat, so the installed pmat is not consulted.
PMAT="$flags_eq/bin/pmat" bash scripts/verify-documented-flags.sh --src "$flags_eq/src" --no-ratchet \
    --jobs 0 --report "$flags_eq/j0.tsv" >"$flags_eq/j0.log" 2>&1; sj0=$?
PMAT="$flags_eq/bin/pmat" bash scripts/verify-documented-flags.sh --src "$flags_eq/src" --no-ratchet \
    --jobs 08 --report "$flags_eq/j08.tsv" >"$flags_eq/j08.log" 2>&1; sj08=$?
PMAT="$flags_eq/bin/pmat" bash scripts/verify-documented-flags.sh --src "$flags_eq/src" --no-ratchet \
    --jobs abc >"$flags_eq/jabc.log" 2>&1; sjabc=$?
PMAT="$flags_eq/bin/pmat" bash scripts/verify-documented-flags.sh --src "$flags_eq/src" --no-ratchet \
    --jobs "" >"$flags_eq/jempty.log" 2>&1; sjempty=$?
sort "$flags_eq/j0.tsv" > "$flags_eq/j0.sorted" 2>/dev/null
sort "$flags_eq/j08.tsv" > "$flags_eq/j08.sorted" 2>/dev/null
if [ "$sj0" -eq 0 ] && [ -s "$flags_eq/j0.sorted" ] \
    && cmp -s "$flags_eq/j0.sorted" "$flags_eq/j1.sorted" \
    && grep -qF -- "PROBED=$flags_n MODE=" "$flags_eq/j0.log"; then
    pass "flags-jobs-zero" "--jobs 0 exits 0 and matches --jobs 1 on every verdict over $flags_n commands"
else
    fail "flags-jobs-zero" "--jobs 0: expected exit 0 with verdicts equal to --jobs 1, got exit $sj0"
fi
if [ "$sj08" -eq 0 ] && [ -s "$flags_eq/j08.sorted" ] \
    && cmp -s "$flags_eq/j08.sorted" "$flags_eq/j1.sorted" \
    && grep -qF -- "PROBED=$flags_n MODE=" "$flags_eq/j08.log"; then
    pass "flags-jobs-leading-zero" "--jobs 08 is read as decimal 8: exits 0 and matches --jobs 1 on every verdict"
else
    fail "flags-jobs-leading-zero" "--jobs 08: expected exit 0 with verdicts equal to --jobs 1, got exit $sj08"
fi
if [ "$sjabc" -eq 2 ] && grep -qF -- "FAIL: --jobs needs a whole number, got 'abc'" "$flags_eq/jabc.log" \
    && ! grep -qF -- "PROBED=" "$flags_eq/jabc.log"; then
    pass "flags-jobs-nonnumeric" "--jobs abc exits 2 with a named diagnostic and probes nothing"
else
    fail "flags-jobs-nonnumeric" "--jobs abc: expected exit 2 with the --jobs diagnostic, got exit $sjabc"
fi
if [ "$sjempty" -eq 2 ] && grep -qF -- "FAIL: --jobs needs a whole number, got ''" "$flags_eq/jempty.log"; then
    pass "flags-jobs-empty" "--jobs with an empty value exits 2 with a named diagnostic"
else
    fail "flags-jobs-empty" "--jobs '': expected exit 2 with the --jobs diagnostic, got exit $sjempty"
fi

echo ""
if [ "$fails" -ne 0 ]; then
    echo "FAIL: $fails of $((PASS_COUNT + fails)) assertion(s) failed." >&2
    exit 1
fi
echo "PASS: all $PASS_COUNT assertions passed."
