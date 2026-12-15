#!/usr/bin/env bash
# Self-test for documented-commands gate, missing-value flag classification,
# and fail-closed Makefile quality targets.
#
# Proves the gates fail closed on:
#   1. Empty chapter corpus (anti-vacuity: must exit 2, never 0)
#   2. Commented baseline file ("0 # pmat 3.44.0" must NOT inflate to 3440)
#   3. Nonexistent subcommand path (must exit 1 and name the path)
#   4. Valid subcommand path (control: must stay exit 0)
#   5. Clap missing-value error ("a value is required for") in flag gate
#   6. Fail-closed Makefile lint-markdown (missing mdbook-linkcheck exits != 0)
#      and dogfood-pmat (no "|| echo ... skipped" silent fallbacks)
#   8. Unreadable chapter must fail closed (exit 2, file named), not be
#      silently skipped while the readable chapters pass
#   9. A chapter containing a NUL byte must be measured (exit 1, command named),
#      not silently dropped by grep's "binary file matches" path
#  10. An unreadable file under a directory named *.md must fail closed (exit 2,
#      file named), not be silently dropped while the other chapters pass
#  11. A probe result lost in the parallel workers must fail closed (exit 2)
#  12. A dead worker pool (xargs exits nonzero) must fail closed (exit 2)

set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || { echo "FAIL: cannot cd to the book root" >&2; exit 2; }

CMD_GATE="scripts/verify-documented-commands.sh"
FLAG_GATE="scripts/verify-documented-flags.sh"
PMAT="${PMAT:-pmat}"

if ! command -v "$PMAT" >/dev/null 2>&1; then
    echo "FAIL: '$PMAT' is not on PATH." >&2
    exit 2
fi

WORK=$(mktemp -d "${TMPDIR:-/tmp}/pmat-book-cmd-selftest.XXXXXXXX") || exit 2
cleanup() {
    [[ -n "$WORK" && "$WORK" == "${TMPDIR:-/tmp}"/* ]] && rm -rf "$WORK"
}
trap cleanup EXIT INT TERM

fails=0
pass() { echo "  PASS [$1]: $2"; }
fail() { echo "  FAIL [$1]: $2" >&2; fails=$((fails + 1)); }

# 1. Empty corpus must fail closed with exit 2 (anti-vacuity)
mkdir -p "$WORK/empty"
printf '0\n' > "$WORK/zero.baseline"
if bash "$CMD_GATE" --src "$WORK/empty" --baseline "$WORK/zero.baseline" >"$WORK/t1.log" 2>&1; then
    fail "empty-corpus" "verify-documented-commands.sh exited 0 on empty corpus"
else
    st=$?
    if [ "$st" -eq 2 ]; then
        pass "empty-corpus" "exited 2 on 0 extracted paths"
    else
        fail "empty-corpus" "expected exit 2, got exit $st"
    fi
fi

# 2. Commented baseline must not concatenate digits from comments (0 # pmat 3.44.0 -> NOT 3440)
mkdir -p "$WORK/comment-src"
cat > "$WORK/comment-src/ch.md" <<'EOF'
```bash
pmat nonexistent-comment-test
```
EOF
printf '0 # measured against pmat 3.44.0\n' > "$WORK/comment.baseline"
if bash "$CMD_GATE" --src "$WORK/comment-src" --baseline "$WORK/comment.baseline" >"$WORK/t2.log" 2>&1; then
    fail "commented-baseline" "gate passed on 1 bad command (comment digits inflated ceiling!)"
else
    st=$?
    if [ "$st" -eq 1 ]; then
        pass "commented-baseline" "rejected bad command without inflating baseline from comments"
    else
        fail "commented-baseline" "expected exit 1, got exit $st"
    fi
fi

# 3. Nonexistent subcommand must fail (exit 1) and print the path
if grep -qF "nonexistent-comment-test" "$WORK/t2.log"; then
    pass "names-bad-subcmd" "gate printed the unresolvable subcommand path"
else
    fail "names-bad-subcmd" "gate did not name nonexistent-comment-test"
fi

# 4. Control: valid subcommand stays green at baseline 0
mkdir -p "$WORK/valid-src"
cat > "$WORK/valid-src/ch.md" <<'EOF'
```bash
pmat analyze complexity --path .
```
EOF
if bash "$CMD_GATE" --src "$WORK/valid-src" --baseline "$WORK/zero.baseline" >"$WORK/t4.log" 2>&1; then
    pass "valid-control" "valid subcommand stayed green at baseline 0"
else
    fail "valid-control" "valid subcommand failed (exit $?)"
fi

# 5. Missing-value clap error must be classified as PARSE failure, not RAN
mkdir -p "$WORK/missing-val-src"
cat > "$WORK/missing-val-src/ch.md" <<'EOF'
```bash
pmat analyze complexity --top-files
```
EOF
if bash "$FLAG_GATE" --src "$WORK/missing-val-src" --baseline "$WORK/zero.baseline" >"$WORK/t5.log" 2>&1; then
    fail "missing-value-clap" "flag gate passed on missing flag value (--top-files with no arg)"
else
    st=$?
    if [ "$st" -eq 1 ] && grep -q "PARSE_FAILURES=1 " "$WORK/t5.log"; then
        pass "missing-value-clap" "flag gate classified missing-value clap error as PARSE_FAILURES=1"
    else
        fail "missing-value-clap" "expected exit 1 with PARSE_FAILURES=1, got exit $st"
    fi
fi

# 6. Makefile lint-markdown must fail closed when mdbook-linkcheck is absent
mkdir -p "$WORK/no-linkcheck-bin"
# Provide minimal POSIX utilities without mdbook-linkcheck
if env PATH="/usr/bin:/bin" make lint-markdown >"$WORK/t6.log" 2>&1; then
    # Only a failure if mdbook-linkcheck is actually absent from /usr/bin:/bin
    if ! env PATH="/usr/bin:/bin" command -v mdbook-linkcheck >/dev/null 2>&1; then
        fail "lint-markdown-fail-closed" "make lint-markdown exited 0 when mdbook-linkcheck was absent"
    else
        pass "lint-markdown-fail-closed" "mdbook-linkcheck present in system PATH"
    fi
else
    pass "lint-markdown-fail-closed" "make lint-markdown failed closed when mdbook-linkcheck absent"
fi

# 7. Makefile dogfood-pmat must not swallow pmat failures with "skipped" fallbacks
if awk '/^dogfood-pmat:/,/^$/' Makefile | grep -q 'skipped'; then
    fail "dogfood-pmat-fail-closed" "Makefile dogfood-pmat still masks command failures with skipped fallbacks"
else
    pass "dogfood-pmat-fail-closed" "Makefile dogfood-pmat fails closed without skipped fallbacks"
fi

# 8. An unreadable chapter is unmeasured, not clean. A readable chapter with a
#    valid command must not let the gate pass while the other chapter is skipped.
#    Mode 000 is unreadable to a non-root test user; under root it is readable,
#    and this case would then not exercise the fix.
mkdir -p "$WORK/unreadable-src"
cat > "$WORK/unreadable-src/ok.md" <<'EOF'
```bash
pmat analyze complexity --path .
```
EOF
cat > "$WORK/unreadable-src/locked.md" <<'EOF'
```bash
pmat nonexistent-unreadable-test
```
EOF
chmod 000 "$WORK/unreadable-src/locked.md"
bash "$CMD_GATE" --src "$WORK/unreadable-src" --baseline "$WORK/zero.baseline" >"$WORK/t8.log" 2>&1
st=$?
chmod 644 "$WORK/unreadable-src/locked.md"
if [ "$st" -eq 2 ] && grep -q "locked.md" "$WORK/t8.log"; then
    pass "unreadable-chapter" "exited 2 and named the unreadable chapter"
else
    fail "unreadable-chapter" "expected exit 2 naming locked.md, got exit $st"
fi

# 9. A chapter with a NUL byte must still be measured. GNU grep without -a prints
#    "binary file matches" in place of the lines and exits 0, so the bad command
#    vanished and the good chapter alone carried the gate to a green pass.
mkdir -p "$WORK/nul-src"
cat > "$WORK/nul-src/ok.md" <<'EOF'
```bash
pmat analyze complexity --path .
```
EOF
printf 'binary\0 chapter\n' > "$WORK/nul-src/nul.md"
cat >> "$WORK/nul-src/nul.md" <<'EOF'
```bash
pmat nonexistent-nul-chapter-test
```
EOF
bash "$CMD_GATE" --src "$WORK/nul-src" --baseline "$WORK/zero.baseline" >"$WORK/t9.log" 2>&1
st=$?
if [ "$st" -eq 1 ] && grep -qF "nonexistent-nul-chapter-test" "$WORK/t9.log"; then
    pass "nul-chapter" "measured the command in a NUL-byte chapter and named it (exit 1)"
else
    fail "nul-chapter" "expected exit 1 naming nonexistent-nul-chapter-test, got exit $st"
fi

# 10. A command in a file under a directory whose name ends in .md. The file is
#     unreadable, so it must be refused by name. The old grep -r error was
#     discarded and the readable chapter alone passed the gate.
#     Mode 000 is unreadable to a non-root test user; under root it is readable.
mkdir -p "$WORK/mddir-src/dir.md"
cat > "$WORK/mddir-src/ok.md" <<'EOF'
```bash
pmat analyze complexity --path .
```
EOF
cat > "$WORK/mddir-src/dir.md/locked.md" <<'EOF'
```bash
pmat nonexistent-under-md-dir-test
```
EOF
chmod 000 "$WORK/mddir-src/dir.md/locked.md"
bash "$CMD_GATE" --src "$WORK/mddir-src" --baseline "$WORK/zero.baseline" >"$WORK/t10.log" 2>&1
st=$?
chmod 644 "$WORK/mddir-src/dir.md/locked.md"
if [ "$st" -eq 2 ] && grep -q "locked.md" "$WORK/t10.log"; then
    pass "md-dir-unreadable" "exited 2 and named the unreadable file under dir.md"
else
    fail "md-dir-unreadable" "expected exit 2 naming locked.md, got exit $st"
fi

# 11 and 12. The probes run in parallel xargs workers. Plant the two faults by
#     putting a wrapper named xargs first on PATH; the gate itself is unmodified.
#     Lost result: the wrapper drops the first worker reply. Dead pool: the
#     wrapper runs the real xargs to completion, so every result is delivered,
#     and then exits 123, as a pool that reports failure after its work would.
#     Case 12 must fail on the xargs status check alone, not on the completeness
#     check, so no result may be lost in that case.
mkdir -p "$WORK/lost-bin" "$WORK/dead-bin" "$WORK/probe-src"
cat > "$WORK/probe-src/ch.md" <<'EOF'
```bash
pmat analyze complexity --path .
```
EOF
REAL_XARGS=$(command -v xargs)
cat > "$WORK/lost-bin/xargs" <<'EOF'
#!/usr/bin/env bash
"$REAL_XARGS" "$@" | tail -n +2
exit "${PIPESTATUS[0]}"
EOF
cat > "$WORK/dead-bin/xargs" <<'EOF'
#!/usr/bin/env bash
"$REAL_XARGS" "$@"
exit 123
EOF
chmod +x "$WORK/lost-bin/xargs" "$WORK/dead-bin/xargs"

env REAL_XARGS="$REAL_XARGS" PATH="$WORK/lost-bin:$PATH" \
    bash "$CMD_GATE" --src "$WORK/probe-src" --baseline "$WORK/zero.baseline" >"$WORK/t11.log" 2>&1
st=$?
if [ "$st" -eq 2 ] && grep -q "lost worker result" "$WORK/t11.log"; then
    pass "lost-probe-result" "a lost probe result exited 2 and was named"
else
    fail "lost-probe-result" "expected exit 2 naming a lost worker result, got exit $st"
fi

env REAL_XARGS="$REAL_XARGS" PATH="$WORK/dead-bin:$PATH" \
    bash "$CMD_GATE" --src "$WORK/probe-src" --baseline "$WORK/zero.baseline" >"$WORK/t12.log" 2>&1
st=$?
if [ "$st" -eq 2 ] && grep -q "xargs exited 123" "$WORK/t12.log"; then
    pass "dead-worker-pool" "a dead worker pool exited 2 and was named"
else
    fail "dead-worker-pool" "expected exit 2 naming xargs exit 123, got exit $st"
fi

echo ""
if [ "$fails" -ne 0 ]; then
    echo "FAIL: $fails self-test assertion(s) failed." >&2
    exit 1
fi
echo "PASS: all 12 documented-commands / gate-hardening assertions passed."
