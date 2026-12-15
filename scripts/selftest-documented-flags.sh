#!/usr/bin/env bash
# Does the flag gate actually fail?
#
# A gate nobody has watched fail is a gate nobody has tested. This project has
# already shipped one: eight chapter tests that ran in MOCK_MODE whenever pmat
# was on PATH — 88 assertions, green, measuring nothing. The gate was not
# broken in some subtle way. It simply could not go red, and no one had checked.
#
# So this asserts the property directly, by NAMED MUTATION. It copies the whole
# book into a throwaway directory, measures the pristine count, then plants one
# defect at a time and demands that verify-documented-flags.sh:
#
#   1. exits non-zero, and
#   2. prints the planted command, so a human is told WHAT broke, not just that
#      the number moved.
#
# THE CONTROL IS THE POINT
#
# Mutations alone would be satisfied by a gate that fails on everything, which
# is just as useless as one that fails on nothing. The last case plants a
# command that is CORRECT and demands the gate stay GREEN. Without that, this
# script would certify a `exit 1` one-liner.
#
# Every case restores the chapter and re-measures, so a mutation that failed to
# clean up cannot be mistaken for the next one's signal.

set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || { echo "FAIL: cannot cd to the book root" >&2; exit 2; }

GATE="scripts/verify-documented-flags.sh"
PMAT="${PMAT:-pmat}"
command -v "$PMAT" >/dev/null 2>&1 || {
    echo "FAIL: '$PMAT' is not on PATH. This self-test cannot run without the" >&2
    echo "  tool the gate probes, and a skip here would certify nothing." >&2
    exit 2
}

WORK=$(mktemp -d "${TMPDIR:-/tmp}/pmat-book-selftest.XXXXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT INT TERM

SRC="$WORK/src"
BASE="$WORK/baseline"
LOG="$WORK/gate.log"
cp -R src "$SRC"

# The chapter the mutations are planted in. A copy, never the checkout.
VICTIM="$SRC/ch05-00-analyze-suite.md"
[ -f "$VICTIM" ] || { echo "FAIL: no $VICTIM to mutate." >&2; exit 2; }
cp "$VICTIM" "$WORK/victim.pristine"

# --compare-to points at the pristine copy, so the gate reports only what the
# mutation ADDED — the same path CI takes, where the comparison tree is derived
# from git HEAD. Exercising the real naming path is the point; a self-test that
# only ever hits the fallback would not test what CI runs.
PRISTINE_TREE="$WORK/pristine-src"
PRISTINE_REPORT="$WORK/pristine.tsv"
cp -R src "$PRISTINE_TREE"
run_gate() {
    bash "$GATE" --src "$SRC" --baseline "$BASE" "$@" \
                 --jobs "${JOBS:-8}" > "$LOG" 2>&1
}

# A planted command that the book ALREADY prints proves nothing: the gate
# deduplicates by command text, so the count does not move and the case passes
# green whatever the gate does. The first draft of this script had two such
# cases and reported 4/5 — one of the survivors was the CONTROL, which would
# have certified a gate that could not fail at all. Assert uniqueness instead of
# hoping for it.
assert_absent() {
    local cmd="$1" hits
    # Counted with awk, not `grep -c`: grep -c PRINTS 0 and EXITS 1 when there
    # are no matches, and under `set -o pipefail` that turns "the command is
    # absent" — the case we WANT — into a failed pipeline.
    hits=$(bash "$GATE" --src "$SRC" --list 2>/dev/null | awk -v c="$cmd" '$0 == c { n++ } END { print n + 0 }')
    if [ "${hits:-0}" -ne 0 ]; then
        echo "FAIL: '$cmd' already appears in the book, so planting it is a no-op" >&2
        echo "  after deduplication. This case would pass vacuously. Pick a" >&2
        echo "  command the book does not already contain." >&2
        exit 1
    fi
}

plant() {
    cp "$WORK/victim.pristine" "$VICTIM"
    # shellcheck disable=SC2016  # the backticks are a markdown fence, not a
    # command substitution; the format string must stay literal.
    printf '\n## Planted by selftest-documented-flags.sh\n\n```bash\n%s\n```\n' "$1" >> "$VICTIM"
}
restore() { cp "$WORK/victim.pristine" "$VICTIM"; }

# ------------------------------------------------------- pristine measurement
restore
run_gate --report "$PRISTINE_REPORT"; status=$?
if [ "$status" -ne 2 ]; then
    echo "FAIL: expected exit 2 (no baseline yet), got $status." >&2; cat "$LOG" >&2; exit 1
fi
PRISTINE=$(awk -F'PARSE_FAILURES=' '/^PARSE_FAILURES=/ { split($2, a, " "); print a[1] }' "$LOG")
[ -n "$PRISTINE" ] || { echo "FAIL: could not read the pristine count." >&2; cat "$LOG" >&2; exit 1; }
[ -s "$PRISTINE_REPORT" ] || { echo "FAIL: pristine report was not written." >&2; exit 1; }
echo "$PRISTINE" > "$BASE"
echo "pristine copy of the book: $PRISTINE parse failure(s) — that is the scratch baseline"

run_gate --compare-report "$PRISTINE_REPORT"; status=$?
if [ "$status" -ne 0 ]; then
    echo "FAIL: the pristine copy is not green at its own baseline (exit $status)." >&2
    cat "$LOG" >&2; exit 1
fi
echo "  control A: unmutated copy is GREEN"

# --------------------------------------------------------------- the mutations
fails=0
used_live_compare=0

expect_red() {
    local label="$1" cmd="$2"
    assert_absent "$cmd"
    plant "$cmd"
    # Exercise the live --compare-to DIR path on the first mutation so CI's
    # derivation/re-sweep path stays directly verified; reuse the precomputed
    # pristine report on subsequent mutations to avoid redundant identical sweeps.
    if [ "$used_live_compare" -eq 0 ]; then
        used_live_compare=1
        run_gate --compare-to "$PRISTINE_TREE"
    else
        run_gate --compare-report "$PRISTINE_REPORT"
    fi
    local st=$?
    restore
    if [ "$st" -eq 0 ]; then
        echo "  MUTATION SURVIVED [$label]: gate stayed green after planting: $cmd" >&2
        fails=$((fails + 1)); return
    fi
    if ! grep -qF -- "$cmd" "$LOG"; then
        echo "  MUTATION UNNAMED [$label]: gate went red (exit $st) but never printed: $cmd" >&2
        echo "    A count that moves without naming the cause makes the reader" >&2
        echo "    re-do the whole audit by hand." >&2
        fails=$((fails + 1)); return
    fi
    echo "  killed [$label]: exit $st, and the gate named it"
}

expect_green() {
    local label="$1" cmd="$2"
    assert_absent "$cmd"
    plant "$cmd"
    run_gate --compare-report "$PRISTINE_REPORT"; local st=$?
    restore
    if [ "$st" -ne 0 ]; then
        echo "  FALSE POSITIVE [$label]: a VALID command turned the gate red (exit $st): $cmd" >&2
        sed -n '1,20p' "$LOG" >&2
        fails=$((fails + 1)); return
    fi
    echo "  control B [$label]: a valid command keeps the gate GREEN"
}

# One per class the classifier distinguishes, so a regression in any single
# branch of it is caught rather than masked by the others.
expect_red  "unknown-flag"          "pmat analyze complexity --path . --bogus-flag"
expect_red  "renamed-enum-value"    "pmat analyze graph-metrics --metrics pagerank"
expect_red  "positional-not-flag"   "pmat analyze tdg ./selftest-planted-path"
expect_red  "nonexistent-subcmd"    "pmat architecture --detect-patterns"
expect_red  "missing-flag-value"    "pmat analyze complexity --top-files"

# The control. If this one goes red, every result above is meaningless.
expect_green "valid-command"        "pmat analyze complexity --path . --top-files 7 --format json"

# A probe killed by a signal or exiting 126/127 (not the deadline) is NOT MEASURED (exit 2, baseline untouched); a command past its deadline stays TIMEOUT. The wrapper misbehaves for planted commands, else execs pmat.
export REAL_PMAT; REAL_PMAT=$(command -v "$PMAT")
WRAP="$WORK/pmat-wrapper"
# shellcheck disable=SC2016  # the wrapper's $-expansions are for its own shell, not ours
printf '%s\n' '#!/usr/bin/env bash' 'case " $* " in *" --selftest-kill9 "*) echo "sending signal KILL to command" >&2; kill -9 $$ ;; *" --selftest-term "*) kill -TERM $$ ;; *" --selftest-segv "*) kill -SEGV $$ ;; *" --selftest-hang "*) exec sleep 120 ;; *" --selftest-exit1 "*) exit 1 ;; *" --selftest-exit126 "*) exit 126 ;; *" --selftest-exit127 "*) exit 127 ;; *" --selftest-exit101 "*) exit 101 ;; *" --selftest-cfgerr "*) echo "Error: failed to load configuration" >&2; exit 2 ;; *" --selftest-cfgusage "*) echo "Error: invalid value '\''x'\'' for '\''--y <Y>'\''" >&2; echo "Usage: pmat [OPTIONS]" >&2; exit 2 ;; *" --selftest-reqmsg "*) echo "error: the following required arguments were not provided:" >&2; exit 2 ;; *" --selftest-ignore "*) trap "" TERM; exec sleep 120 ;; esac' 'exec "$REAL_PMAT" "$@"' > "$WRAP"
chmod +x "$WRAP"
KB="$WORK/baseline-kill"; echo $((PRISTINE + 1)) > "$KB"; cp "$KB" "$WORK/kb.before"
KILL="pmat analyze complexity --path . --selftest-kill9"
assert_absent "$KILL"; plant "$KILL"
PMAT="$WRAP" bash "$GATE" --src "$SRC" --baseline "$KB" --lower --jobs "${JOBS:-8}" > "$LOG" 2>&1; st=$?; restore
if [ "$st" -eq 2 ] && cmp -s "$KB" "$WORK/kb.before" && grep -qF -- "$KILL" "$LOG"; then
    echo "  killed-not-measured [kill -9]: exit 2, command named, baseline byte-identical"
else
    echo "  KILLED PROBE COUNTED [kill -9]: expected exit 2, got $st" >&2; kf=1
fi
HANG="pmat analyze complexity --path . --selftest-hang"
assert_absent "$HANG"; plant "$HANG"
HB="$WORK/baseline-hang"; echo $((PRISTINE + 1)) > "$HB"; cp "$HB" "$WORK/hb.before"
PMAT="$WRAP" bash "$GATE" --src "$SRC" --baseline "$HB" --jobs "${JOBS:-8}" > "$LOG" 2>&1; st=$?
if [ "$st" -eq 2 ] && grep -qF -- "1 probe(s) timed out" "$LOG" && ! grep -q '^IMPROVED' "$LOG" && cmp -s "$HB" "$WORK/hb.before"; then echo "  deadline-timeout [hang]: exit 2, counted as timed out, no IMPROVED, baseline untouched"; else echo "  DEADLINE NOT TIMEOUT [hang]: expected exit 2, '1 probe(s) timed out', no IMPROVED, got $st" >&2; kf=1; fi
PMAT="$WRAP" bash "$GATE" --src "$SRC" --baseline "$HB" --lower --jobs "${JOBS:-8}" > "$LOG" 2>&1; st=$?; restore
if [ "$st" -eq 2 ] && grep -qF -- "1 probe(s) timed out" "$LOG" && ! grep -q '^IMPROVED' "$LOG" && cmp -s "$HB" "$WORK/hb.before"; then echo "  timeout-blocks-lower [hang]: exit 2, baseline byte-identical"; else echo "  TIMEOUT LOWERED BASELINE [hang]: expected exit 2 and an untouched baseline, got $st" >&2; kf=1; fi
# Unrunnable PMAT (absent, or present but not executable) is exit 2 before any count or baseline write.
MB="$WORK/baseline-pmat"; echo $((PRISTINE + 1)) > "$MB"; cp "$MB" "$WORK/mb.before"; printf '#!/bin/sh\nexit 0\n' > "$WORK/not-exec"  # mode 644
for p in "$WORK/no-such-pmat" "$WORK/not-exec" /bin/false; do
    PMAT="$p" bash "$GATE" --src "$SRC" --baseline "$MB" --lower --jobs "${JOBS:-8}" > "$LOG" 2>&1; st=$?
    if [ "$st" -eq 2 ] && cmp -s "$MB" "$WORK/mb.before"; then echo "  unrunnable-pmat [$(basename "$p")]: exit 2, baseline untouched"; else echo "  UNRUNNABLE PMAT ACCEPTED [$p]: expected exit 2, got $st" >&2; kf=1; fi
done
for sig in term segv exit126 exit127 exit101 cfgerr; do kb2="$WORK/kb-$sig"; cmd="pmat analyze complexity --path . --selftest-$sig"; assert_absent "$cmd"; plant "$cmd"; echo $((PRISTINE + 1)) > "$kb2"; cp "$kb2" "$WORK/kb2.before"; PMAT="$WRAP" bash "$GATE" --src "$SRC" --baseline "$kb2" --lower --jobs "${JOBS:-8}" > "$LOG" 2>&1; st=$?; restore; if [ "$st" -eq 2 ] && cmp -s "$kb2" "$WORK/kb2.before" && grep -qF -- "$cmd" "$LOG"; then echo "  killed-not-measured [$sig]: exit 2, command named, baseline byte-identical"; else echo "  SIGNAL DEATH COUNTED [$sig]: expected exit 2, got $st" >&2; kf=1; fi; done
RQ="pmat analyze complexity --path . --selftest-reqmsg"; assert_absent "$RQ"; plant "$RQ"; echo "$PRISTINE" > "$WORK/rq-base"; PMAT="$WRAP" bash "$GATE" --src "$SRC" --baseline "$WORK/rq-base" --jobs "${JOBS:-8}" > "$LOG" 2>&1; st=$?; restore; if [ "$st" -eq 1 ] && grep -qF -- "$RQ" "$LOG"; then echo "  missing-required-message [reqmsg]: exit 1, command named (clap's current wording)"; else echo "  REQUIRED MESSAGE NOT COUNTED [reqmsg]: expected exit 1 with the command named, got $st" >&2; kf=1; fi
PMAT="$WRAP" bash "$GATE" --src "$SRC" --baseline "$MB" --timeout abc --lower > "$LOG" 2>&1; st=$?; if [ "$st" -eq 2 ] && cmp -s "$MB" "$WORK/mb.before" && grep -qF -- "--timeout needs whole seconds" "$LOG"; then echo "  timeout-abc: refused at argument parsing, baseline untouched"; else echo "  TIMEOUT ABC ACCEPTED: expected exit 2, got $st" >&2; kf=1; fi
SLOW="$WORK/slow"; mkdir -p "$SLOW"; echo 1 > "$WORK/slow-base"; { for i in $(seq 20); do printf '\x60\x60\x60bash\npmat analyze complexity --path . --top-files %s --selftest-ignore\n\x60\x60\x60\n\n' "$i"; done; } > "$SLOW/slow.md"
PMAT="$WRAP" bash "$GATE" --src "$SLOW" --baseline "$WORK/slow-base" --timeout 2 --budget 30 > "$LOG" 2>&1; st=$?; if [ "$st" -eq 2 ] && grep -qF -- "20 probe(s) timed out" "$LOG"; then echo "  20 SIGTERM-ignoring probes: exit 2, all counted timed out, a partial count is not a pass"; else echo "  SLOW CHAPTER: expected exit 2 and '20 probe(s) timed out', got $st" >&2; kf=1; fi
EX1="$WORK/ex1"; mkdir -p "$EX1"; echo 0 > "$WORK/ex1-base"
# shellcheck disable=SC2016  # the backticks are a markdown fence, not a command substitution
printf '```bash\npmat analyze complexity --path . --selftest-exit1\n```\n' > "$EX1/ex1.md"
PMAT="$WRAP" bash "$GATE" --execute --src "$EX1" --baseline "$WORK/ex1-base" --jobs 1 > "$LOG" 2>&1; st=$?
if [ "$st" -eq 0 ] && grep -qF -- "1 ran-and-exited-nonzero" "$LOG"; then echo "  execute-exit1 [--execute]: exit 0, counted as RAN (main's rule)"; else echo "  EXECUTE EXIT 1 NOT COUNTED AS MAIN DOES: expected exit 0 and RAN, got $st" >&2; kf=1; fi
EX2="$WORK/ex2"; mkdir -p "$EX2"; echo 0 > "$WORK/ex2-base"
printf '\x60\x60\x60bash\npmat analyze complexity --path . --selftest-cfgerr\n\x60\x60\x60\n' > "$EX2/ex2.md"
PMAT="$WRAP" bash "$GATE" --execute --src "$EX2" --baseline "$WORK/ex2-base" --jobs 1 > "$LOG" 2>&1; st=$?
if [ "$st" -eq 0 ] && grep -qF -- "NOTICE: 1 command(s) exited 2" "$LOG" && grep -qF -- "--selftest-cfgerr" "$LOG"; then echo "  execute-exit2-notice [--execute]: exit 0, counted as RAN, NOTICE names it (main's rule)"; else echo "  EXECUTE EXIT 2 SILENT [--execute]: expected exit 0 and a NOTICE naming the command, got $st" >&2; kf=1; fi
CA="$WORK/ca"; mkdir -p "$CA"; echo 0 > "$WORK/ca-base"; printf '\x60\x60\x60bash\npmat analyze complexity --path . --selftest-cfgusage\n\x60\x60\x60\n' > "$CA/ca.md"
PMAT="$WRAP" bash "$GATE" --src "$CA" --baseline "$WORK/ca-base" --jobs 1 > "$LOG" 2>&1; st=$?
if [ "$st" -eq 2 ] && grep -qF -- "--selftest-cfgusage" "$LOG"; then echo "  app-error-usage [parse]: exit 2 and named, not counted as a parse failure"; else echo "  APP ERROR COUNTED AS PARSE [parse]: expected exit 2 and the command named, got $st" >&2; kf=1; fi
[ "${kf:-0}" -eq 0 ] || { echo "FAIL: killed-probe case(s) failed." >&2; exit 1; }

echo
if [ "$fails" -ne 0 ]; then
    echo "FAIL: $fails of 6 mutation case(s) did not behave as required." >&2
    echo "  The flag gate cannot be trusted until every one of them does." >&2
    exit 1
fi
echo "PASS: 5 planted defects killed, 1 valid command left alone."
