#!/usr/bin/env bash
# POKA-YOKE: a command this book prints must exist in the pmat it documents.
#
# WHY THIS EXISTS
#
# An audit on 2026-08-25 found whole chapters documenting subcommands that do
# not exist — `pmat architecture` (39 examples), `pmat rules` (29),
# `pmat mutate` (removed after 2.175.0, 28 examples), and an appendix listing 31
# top-level commands that were never real. The book's own tests were GREEN
# throughout, because eight of them ran in MOCK_MODE whenever pmat was on PATH:
# 88 assertions, 0 of them real.
#
# Detecting that after the fact is not enough. Toyota's answer is JIDOKA — the
# line stops itself the moment a defect appears — and POKA-YOKE: make the defect
# impossible to introduce rather than merely visible afterwards. A per-chapter
# test cannot do that, because a new chapter arrives with no test and nobody
# notices. This gate does not depend on anyone remembering: it EXTRACTS every
# `pmat` invocation the book prints, mechanically, and checks each against the
# real binary. A new chapter is covered the moment it is written.
#
# WHAT IT CHECKS, AND WHAT IT DELIBERATELY DOES NOT
#
# It verifies the SUBCOMMAND PATH resolves — `pmat <a> <b> --help` exits 0.
# `--help` short-circuits before argument validation, so this proves the command
# EXISTS without executing it. That is the unambiguous half, and it is the half
# that catches whole-chapter fiction.
#
# It does NOT validate flags. Running a command to check its flags would execute
# it, and the book documents commands that write files and start servers. Flag
# drift is real (the audit found ~500 instances) but it needs a different
# mechanism, and a gate that silently executed documented commands would be
# worse than the drift.
#
# THE RATCHET
#
# The book cannot be fixed in one commit, so this is a ratchet, not a wall: the
# count of unresolvable paths may only go DOWN. That is Kaizen — today's number
# is the ceiling, and every PR either holds it or improves it. Raising it
# requires editing the baseline deliberately, which is a reviewable act rather
# than an accident.
#
# FAILS CLOSED
#
# No pmat on PATH is a FAILURE, not a skip. A gate that passes when it cannot
# measure is the defect this book already shipped once: MOCK_MODE turned an
# absent tool into 88 green assertions.
set -uo pipefail

# Re-entrant batch worker: probes a chunk of subcommand paths in one shell.
if [ "${1:-}" = "--probe-batch" ]; then
    shift
    for p in "$@"; do
        # shellcheck disable=SC2086  # deliberate: $p is one or two bare words
        if timeout 20 "${DC_PMAT:?}" $p --help >/dev/null 2>&1; then
            printf 'OK\t%s\n' "$p"
        else
            printf 'BAD\t%s\n' "$p"
        fi
    done
    exit 0
fi

SELF=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")
cd "$(dirname "${BASH_SOURCE[0]}")/.." || { echo "FAIL: cannot cd to the book root" >&2; exit 2; }

SRC_DIR="src"
BASELINE_FILE="scripts/documented-commands.baseline"
REPORT=""
PMAT="${PMAT:-pmat}"
JOBS="${JOBS:-}"
if [ -z "$JOBS" ]; then
    JOBS=$(nproc 2>/dev/null || echo 4)
    [ "$JOBS" -gt 8 ] 2>/dev/null && JOBS=8
fi

while [ $# -gt 0 ]; do
    case "$1" in
        --src)       SRC_DIR="${2:?--src needs a directory}"; shift ;;
        --baseline)  BASELINE_FILE="${2:?--baseline needs a file}"; shift ;;
        --report)    REPORT="${2:?--report needs a file}"; shift ;;
        --self-test) exec bash scripts/selftest-documented-commands.sh ;;
        -h|--help)
            echo "usage: $0 [--src DIR] [--baseline FILE] [--report FILE] [--self-test]"
            exit 0 ;;
        *)
            echo "FAIL: unknown argument '$1'" >&2
            exit 2 ;;
    esac
    shift
done

if ! command -v "$PMAT" >/dev/null 2>&1; then
    echo "FAIL: '$PMAT' is not on PATH." >&2
    echo "  This is a FAILURE and not a skip. This book documents a tool; if the" >&2
    echo "  tool is absent, this run verified NOTHING about whether its commands" >&2
    echo "  exist. Install it (\`cargo install pmat\`) or set PMAT=/path/to/pmat." >&2
    exit 2
fi

if [ ! -d "$SRC_DIR" ]; then
    echo "FAIL: no chapter directory at '$SRC_DIR'." >&2
    exit 2
fi

echo "verifying documented commands against: $("$PMAT" --version 2>/dev/null | head -1)"

# Extract candidate subcommand paths. One or two words after `pmat`, lowercase
# and dash — enough to name a subcommand, short enough not to swallow arguments.
# A leading `$ ` prompt is stripped; flags terminate the path.
shopt -s nullglob
MD_FILES=("$SRC_DIR"/*.md)
shopt -u nullglob
if [ "${#MD_FILES[@]}" -eq 0 ]; then
    echo "FAIL: extracted 0 markdown files from $SRC_DIR/*.md." >&2
    echo "  An empty corpus is a measurement failure, not a clean book." >&2
    exit 2
fi
# An unreadable chapter is unmeasured, not clean. grep's stderr is discarded
# below and mapfile does not report its status, so refuse here, by name.
for f in "${MD_FILES[@]}"; do
    if [ ! -r "$f" ]; then
        echo "FAIL: cannot read chapter '$f'." >&2
        echo "  A chapter that cannot be read is not measured. Refusing to pass." >&2
        exit 2
    fi
done

# Extract with -a: without it, GNU grep treats a chapter containing a NUL byte
# (or an invalid UTF-8 byte) as binary and prints "binary file matches" INSTEAD
# of the matching lines. That message goes to stderr, which the old 2>/dev/null
# discarded, so every command in the chapter was dropped and the gate passed.
# -r keeps measuring anything under a directory whose name ends in .md, as it
# always has. stderr stays visible. Status 1 is "no match" and is fine; status 2
# is a read or other error, so the sweep is refused rather than shrunk.
extract_rc=0
extracted=$(grep -rahoE '(^|\$ |[[:space:]])pmat +[a-z][a-z0-9-]*( +[a-z][a-z0-9-]*)?' "${MD_FILES[@]}") || extract_rc=$?
if [ "$extract_rc" -gt 1 ]; then
    echo "FAIL: grep exited $extract_rc reading the chapters (its message is above)." >&2
    echo "  A chapter or file under a chapter directory that cannot be read is not" >&2
    echo "  measured. Refusing to pass." >&2
    exit 2
fi

mapfile -t PATHS < <(
    printf '%s\n' "$extracted" \
    | sed -E 's/^.*pmat +//' \
    | awk 'NF' | sort -u
)

if [ "${#PATHS[@]}" -eq 0 ]; then
    echo "FAIL: extracted 0 subcommand paths from $SRC_DIR/*.md." >&2
    echo "  An empty corpus is a measurement failure, not a clean book." >&2
    exit 2
fi

RESULTS=$(mktemp)
BAD_LIST=$(mktemp)
trap 'rm -f "$RESULTS" "$BAD_LIST"' EXIT

# JOBS must be a positive integer. Anything else is a configuration error, and
# xargs would reject it after the sweep had already started.
case "$JOBS" in
    ''|*[!0-9]*|0)
        echo "FAIL: JOBS must be a positive integer, got '$JOBS'." >&2
        exit 2 ;;
esac

export DC_PMAT="$PMAT"
# Capture xargs' own exit status. A worker that dies, or xargs refusing to run,
# must never be mistaken for a clean sweep that happened to probe nothing.
xrc=0
printf '%s\0' "${PATHS[@]}" \
    | xargs -0 -P "$JOBS" -n 16 "$SELF" --probe-batch > "$RESULTS" || xrc=$?
if [ "$xrc" -ne 0 ]; then
    echo "FAIL: xargs exited $xrc while probing subcommand paths." >&2
    echo "  A failed batch worker is a MEASUREMENT FAILURE, not a pass." >&2
    exit 2
fi

awk -F'\t' '$1 == "BAD" { print $2 }' "$RESULTS" | sort > "$BAD_LIST"
ok=$(awk -F'\t' '$1 == "OK" { c++ } END { print c + 0 }' "$RESULTS")
bad=$(awk -F'\t' '$1 == "BAD" { c++ } END { print c + 0 }' "$RESULTS")
total=$((ok + bad))

# Fail closed: every extracted path must come back exactly once. A lost worker
# result would otherwise shrink the denominator and let the ratchet pass.
if [ "$total" -ne "${#PATHS[@]}" ]; then
    echo "FAIL: probed $total of ${#PATHS[@]} path(s); lost worker result(s)" >&2
    exit 2
fi

echo "  checked $total distinct subcommand path(s): $ok resolve, $bad do not"

# The full per-path verdict, one `VERDICT<TAB>path` line each, sorted. Workers
# finish in whatever order xargs schedules them, so the sort is what makes two
# sweeps comparable line for line. Written only after the completeness check
# above, so a report never certifies a sweep that lost a result.
if [ -n "$REPORT" ]; then
    awk -F'\t' '{ printf "%s\t%s\n", $1, $2 }' "$RESULTS" | sort > "$REPORT" || exit 2
    echo "  report: $REPORT"
fi

if [ ! -f "$BASELINE_FILE" ]; then
    echo "FAIL: no baseline at $BASELINE_FILE." >&2
    echo "  Create it with the current count so the ratchet has a starting point:" >&2
    echo "    echo $bad > $BASELINE_FILE" >&2
    exit 2
fi
# Read the first bare number, ignoring '#' comments, and refuse malformed files.
BASELINE=$(awk '
    { sub(/#.*/, ""); gsub(/[[:space:]]/, "") }
    $0 == "" { next }
    /^[0-9]+$/ { print; exit }
    { print "NAN"; exit }
' "$BASELINE_FILE")
case "$BASELINE" in
    ""|NAN)
        echo "FAIL: $BASELINE_FILE does not begin with a bare number." >&2
        exit 2 ;;
esac

if [ "$bad" -gt "$BASELINE" ]; then
    echo >&2
    echo "FAIL: $bad unresolvable command path(s), baseline is $BASELINE." >&2
    echo "  The book gained a command that pmat does not have. The ratchet may" >&2
    echo "  only go DOWN." >&2
    echo >&2
    echo "  Paths that do not resolve:" >&2
    sed 's/^/    pmat /' "$BAD_LIST" >&2
    exit 1
fi

if [ "$bad" -lt "$BASELINE" ]; then
    echo
    echo "IMPROVED: $bad unresolvable, down from $BASELINE. Lower the baseline:"
    echo "    echo $bad > $BASELINE_FILE"
    echo "  Leaving it high would let the book drift back to where it is today."
    exit 1
fi

echo "  ratchet holds at $BASELINE."
