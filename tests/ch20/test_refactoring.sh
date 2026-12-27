#!/bin/bash
# Chapter 20: Refactoring with pmat. Runs the commands of the chapter on its sample file and checks
# what the chapter says about them. An older pmat than 3.75.1 skips what is new in 3.75.1.
set -u

PASS_COUNT=0
FAIL_COUNT=0
SKIP_COUNT=0

test_pass() { echo "✅ PASS: $1"; PASS_COUNT=$((PASS_COUNT + 1)); }
test_fail() { echo "❌ FAIL: $1"; FAIL_COUNT=$((FAIL_COUNT + 1)); }
test_skip() { echo "⚠️  SKIPPED: $1"; SKIP_COUNT=$((SKIP_COUNT + 1)); }

# check NAME WANTED_EXIT_CODE WANTED_TEXT COMMAND… — "any" accepts every exit code
check() {
    local name=$1 want=$2 text=$3 out rc
    shift 3
    out=$("$@" 2>&1)
    rc=$?
    if { [ "$want" = any ] || [ "$rc" -eq "$want" ]; } && grep -qF -- "$text" <<< "$out"; then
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
echo "=== Chapter 20 with pmat $VERSION ==="
since_3_75_1() {
    local major minor patch
    IFS=. read -r major minor patch <<< "$VERSION"
    [ $((major * 1000000 + minor * 1000 + patch)) -ge 3075001 ]
}
since_3_76_0() {
    local major minor patch
    IFS=. read -r major minor patch <<< "$VERSION"
    [ $((major * 1000000 + minor * 1000 + patch)) -ge 3076000 ]
}

TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT
cd "$TEST_DIR" || exit 1
mkdir src
cat > Cargo.toml << 'TOML'
[package]
name = "discounts"
version = "0.1.0"
edition = "2021"
TOML
# The file of the chapter, word for word
cat > src/lib.rs << 'RUST'
/// A discount in percent.
pub fn discount(total: u32, member: bool, coupon: u32) -> u32 {
    if total > 100 {
        if member {
            if coupon > 0 {
                if coupon > 20 {
                    return 30;
                } else {
                    return 10 + coupon;
                }
            } else {
                return 10;
            }
        } else if coupon > 0 {
            if coupon > 20 {
                return 20;
            } else {
                return coupon;
            }
        }
    } else if member {
        if coupon > 5 {
            return 5;
        }
    }
    0
}
RUST
printf '# Notes\n\nText.\n' > README.md

echo "--- Find the function"
check "analyze complexity names the function" any "discount (src/lib.rs:2) - Cyclomatic 9 > 8" \
    pmat analyze complexity --max-cyclomatic 8
check "the JSON has the violations" any '"violations"' \
    pmat analyze complexity --max-cyclomatic 8 --format json

echo "--- Split a long file"
before=$(cksum src/lib.rs)
check "split --auto shows a plan" 0 "src/lib.rs" pmat split --auto --max-lines 20
if [ "$(cksum src/lib.rs)" = "$before" ] && [ "$(ls src)" = lib.rs ]; then
    test_pass "the plan changes no file"
else
    test_fail "split --auto without --execute changed src/"
fi

echo "--- Leftover files"
touch fix-auth-TEMP.sh optimization_state.json
check "refactor docs finds both leftover files" 0 "**Cruft Files Found**: 2" pmat refactor docs --dry-run
if [ -e fix-auth-TEMP.sh ] && [ -e optimization_state.json ]; then
    test_pass "--dry-run deletes nothing"
else
    test_fail "refactor docs --dry-run deleted a file"
fi

echo "--- Commands that are gone"
if since_3_76_0; then
    for command in auto serve interactive status resume; do
        check "refactor $command is gone" 2 "unrecognized subcommand" pmat refactor "$command"
    done
else
    test_skip "refactor auto, serve, interactive, status and resume are gone since 3.76.0, this is $VERSION"
fi

echo "--- Leftover files"
if since_3_75_1; then
    check "refactor docs --dry-run names the files" 0 "fix-auth-TEMP.sh" pmat refactor docs --dry-run
    check "refactor docs --auto-remove keeps a backup" 0 ".refactor-docs-backup/" \
        pmat refactor docs --auto-remove
    if [ ! -e fix-auth-TEMP.sh ] && find .refactor-docs-backup -name fix-auth-TEMP.sh | grep -q .; then
        test_pass "the deleted file is in the backup"
    else
        test_fail "fix-auth-TEMP.sh was not moved to the backup"
    fi
else
    test_skip "the refusals, the file names and the backup: they exist since 3.75.1, this is $VERSION"
fi

echo ""
echo "Passed: $PASS_COUNT, failed: $FAIL_COUNT, skipped: $SKIP_COUNT"
[ "$FAIL_COUNT" -eq 0 ] && [ "$PASS_COUNT" -gt 0 ]
