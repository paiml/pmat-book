#!/bin/bash
# Chapter 27: Quality-Driven Development. Runs the commands of the chapter and checks what the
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
        printf '%s\n' "$out" | head -n 20
    fi
}

if ! type -P pmat > /dev/null 2>&1; then
    test_skip "pmat is not on PATH: nothing was verified"
    exit 0
fi

VERSION=$(pmat --version | head -n 1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
echo "=== Chapter 27 (QDD) with pmat $VERSION ==="
since_3_75_1() {
    local major minor patch
    IFS=. read -r major minor patch <<< "$VERSION"
    [ $((major * 1000000 + minor * 1000 + patch)) -ge 3075001 ]
}

TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT
cd "$TEST_DIR" || exit 1
mkdir -p clean/src deep/src
printf 'pub fn area(w: u32) -> u32 {\n    w * 2\n}\n' > clean/src/lib.rs
# One function with a cyclomatic complexity above 10
{
    echo 'pub fn deep(n: u32) -> u32 {'
    for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
        echo "    if n == $i { return $i; }"
    done
    printf '    0\n}\n'
} > deep/src/lib.rs

echo "--- Check code against a profile"
check "validate names a function over the limit" 0 "over the limit of 10" \
    pmat qdd validate --path deep --profile standard
check "the relaxed profile accepts it" 0 "INCOMPLETE" pmat qdd validate --path deep --profile relaxed
check "clean code is incomplete, not passed" 0 "INCOMPLETE" pmat qdd validate --path clean
check "coverage is not measured" 0 "which this command does not perform" pmat qdd validate --path clean
check "--strict refuses what was not measured" 1 "did not pass (strict mode)" \
    pmat qdd validate --path clean --strict
for format in summary detailed json markdown; do
    check "the format $format" 0 "coverage" pmat qdd validate --path clean --format "$format"
done
check "there is no profile enterprise" 2 "[possible values: extreme, standard, relaxed]" \
    pmat qdd validate --path clean --profile enterprise

echo "--- In a script"
for project in clean deep; do
    pmat qdd validate --path "$project" --format json --output "$project.json" > /dev/null 2>&1
done
if ! type -P jq > /dev/null 2>&1; then
    test_skip "jq is not on PATH: the JSON was not read"
elif jq -e '.violations == []' clean.json > /dev/null && ! jq -e '.violations == []' deep.json > /dev/null; then
    test_pass "the JSON tells clean code from code over a limit"
else
    test_fail "the violations in clean.json and deep.json are not as the chapter says"
fi

echo "--- Create a template"
create=(pmat qdd create --name add_numbers --purpose "Add two numbers"
    --input "i32:a" --input "i32:b" --output i32)
check "create prints the function" 0 "pub fn add_numbers(a: i32, b: i32) -> Result<i32> {" "${create[@]}"
check "create says that it is a template" 0 "nothing is implemented yet" "${create[@]}"
for kind in module service test; do
    check "the code type $kind" 0 "Generated Code:" \
        pmat qdd create --code-type "$kind" --name thing --purpose "Do a thing"
done
check "--output-file writes the code and its documentation" 0 "Generated documentation written to: add.md" \
    "${create[@]}" --output-file add.rs
if grep -q 'pub fn add_numbers' add.rs && grep -q '# add_numbers' add.md; then
    test_pass "both files are there"
else
    test_fail "add.rs or add.md is missing or empty"
fi

echo "--- New in 3.75.1"
if since_3_75_1; then
    echo 'my notes' > add.md
    check "the documentation gets a free name" 0 "add.doc1.md" "${create[@]}" --output-file add.rs
    if [ "$(cat add.md)" = "my notes" ]; then
        test_pass "an existing add.md is kept"
    else
        test_fail "add.md was replaced"
    fi
    before=$(cksum deep/src/lib.rs)
    check "refactor refuses" 2 "is not implemented: deep/src/lib.rs was not read or changed" \
        pmat qdd refactor --file deep/src/lib.rs
    if [ "$(cksum deep/src/lib.rs)" = "$before" ]; then
        test_pass "refactor changes no file"
    else
        test_fail "refactor changed deep/src/lib.rs"
    fi
else
    test_skip "the refusal of refactor and the free name for add.md: they exist since 3.75.1, this is $VERSION"
fi

echo ""
echo "Passed: $PASS_COUNT, failed: $FAIL_COUNT, skipped: $SKIP_COUNT"
[ "$FAIL_COUNT" -eq 0 ] && [ "$PASS_COUNT" -gt 0 ]
