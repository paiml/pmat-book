#!/bin/bash
# Chapter 4.2: TDG Enforcement System. Runs the commands of the chapter and checks what the
# chapter says about them. An older pmat than 3.75.1 skips what is new in 3.75.1.
set -u

PASS_COUNT=0
FAIL_COUNT=0
SKIP_COUNT=0

test_pass() { echo "✅ PASS: $1"; PASS_COUNT=$((PASS_COUNT + 1)); }
test_fail() { echo "❌ FAIL: $1"; FAIL_COUNT=$((FAIL_COUNT + 1)); }
test_skip() { echo "⚠️  SKIPPED: $1"; SKIP_COUNT=$((SKIP_COUNT + 1)); }

# check NAME WANTED_EXIT_CODE WANTED_TEXT COMMAND…
check() {
    local name=$1 want=$2 text=$3 out rc
    shift 3
    out=$("$@" 2>&1)
    rc=$?
    if [ "$rc" -eq "$want" ] && grep -qF -- "$text" <<< "$out"; then
        test_pass "$name"
    else
        test_fail "$name: exit code $rc (wanted $want), wanted the text '$text' in:"
        printf '%s\n' "$out" | tail -n 25
    fi
}

if ! type -P pmat > /dev/null 2>&1; then
    test_skip "pmat is not on PATH: nothing was verified"
    exit 0
fi

VERSION=$(pmat --version | head -n 1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
echo "=== Chapter 4.2 (TDG enforcement) with pmat $VERSION ==="
since_3_75_1() {
    local major minor patch
    IFS=. read -r major minor patch <<< "$VERSION"
    [ $((major * 1000000 + minor * 1000 + patch)) -ge 3075001 ]
}

export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT
cd "$TEST_DIR" || exit 1
mkdir -p project/src empty
cd project || exit 1
git init -q --template=
git config commit.gpgsign false
git config core.hooksPath .git/hooks
mkdir -p .git/hooks
printf '[package]\nname = "shapes"\nversion = "0.1.0"\nedition = "2021"\n' > Cargo.toml
good() { printf '/// The area of a rectangle.\npub fn area(w: u32, h: u32) -> u32 {\n    w * h\n}\n'; }
bad() {
    echo '/// The area of a rectangle.'
    echo 'pub fn area(w: u32, h: u32, a: bool, b: bool) -> u32 {'
    for i in $(seq 1 40); do
        printf '    if a && w > %s {\n        if b {\n            return h + %s;\n        }\n    }\n' "$i" "$i"
    done
    printf '    w * h\n}\n'
}
good > src/lib.rs
git add -A && git commit -qm "first commit"

BASELINE=.pmat/tdg-baseline.json
echo "--- Record a baseline, and compare with it"
check "create writes the baseline" 0 "Baseline saved to: $BASELINE" \
    pmat tdg baseline create --output "$BASELINE" --path . --name before-refactoring
check "list finds it" 0 "tdg-baseline.json" pmat tdg baseline list
check "nothing has changed yet" 0 "No quality regressions detected" \
    pmat tdg check-regression --baseline "$BASELINE" --path . --fail-on-regression
bad > src/lib.rs
check "compare shows the regression and exits 0" 0 "Regressed: 1 files" \
    pmat tdg baseline compare --baseline "$BASELINE" --path .

echo "--- Fail on a regression"
check "check-regression alone exits 0" 0 "1 quality regression(s) detected" \
    pmat tdg check-regression --baseline "$BASELINE" --path .
check "--fail-on-regression exits 1" 1 "Quality regression detected" \
    pmat tdg check-regression --baseline "$BASELINE" --path . --fail-on-regression
check "both limits can be raised" 0 "No quality regressions detected" \
    pmat tdg check-regression --baseline "$BASELINE" --path . --max-score-drop 90 --allow-grade-drop \
    --fail-on-regression
check "a missing baseline is an error" 1 "os error 2" \
    pmat tdg check-regression --baseline nope.json --path . --fail-on-regression

echo "--- Ask for a minimum grade"
check "check-quality exits 1 below the grade" 1 "below minimum grade" \
    pmat tdg check-quality --path . --min-grade A
check "--fail-on-violation false makes it a report" 0 "below minimum grade" \
    pmat tdg check-quality --path . --min-grade A --fail-on-violation false
check "--new-files-only leaves old files alone" 0 "No new files added" \
    pmat tdg check-quality --path . --min-grade A --new-files-only --baseline "$BASELINE"
if since_3_75_1; then
    check "nothing to grade is no pass" 5 "no gradable source files" \
        pmat tdg check-quality --path ../empty --min-grade A
else
    test_skip "a folder without source files passes before 3.75.1"
fi

echo "--- Accept a new state"
check "update records it" 0 "Baseline updated successfully" \
    pmat tdg baseline update --baseline "$BASELINE" --path .
check "and there is no regression any more" 0 "No quality regressions detected" \
    pmat tdg check-regression --baseline "$BASELINE" --path . --fail-on-regression

echo "--- Check each commit"
good > src/lib.rs
check "install names both hooks" 0 "post-commit (baseline auto-update)" \
    pmat hooks install --tdg-enforcement
if since_3_75_1; then
    awk 'BEGIN { while (n++ < 501) print "// a line" }' > src/long.rs
    git add -A
    check "the first commit is checked, too" 1 "New file exceeds 500 lines" git commit -m "add a long file"
    git rm -q -f src/long.rs
    rm -f .pmat/baseline.json
else
    test_skip "the first commit is not checked before 3.75.1"
fi
echo "# Shapes" > README.md
git add -A
check "the first commit records a baseline" 0 "Initial baseline created" git commit -m "add a readme"
bad > src/lib.rs
git add -A
check "a regression stops the commit" 1 "commit blocked" git commit -m "make it worse"
mkdir -p .pmat
printf '[quality_gates]\nmode = "warning"\n' > .pmat/tdg-rules.toml
if since_3_75_1; then
    check "install again after a change of the settings" 0 "pre-commit.pmat-backup" \
        pmat hooks install --tdg-enforcement
    check "warning mode says what it found" 0 "Commit allowed, but 1 check(s) above found something" \
        git commit -m "make it worse"
    check "uninstall removes both hooks" 0 "pre-commit, post-commit" pmat hooks uninstall
else
    test_skip "warning mode calls a regression passed before 3.75.1"
fi

echo ""
echo "Passed: $PASS_COUNT, failed: $FAIL_COUNT, skipped: $SKIP_COUNT"
[ "$FAIL_COUNT" -eq 0 ]
