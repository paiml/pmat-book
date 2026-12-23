#!/bin/bash
# Chapter 6: pmat scaffold. Runs the commands of the chapter and checks what the chapter says
# about them. An older pmat than 3.75.1 skips what is new in 3.75.1. The generated projects are
# not built here, because that needs the network.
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

# created NAME PATH…: every path exists
created() {
    local name=$1 path missing=""
    shift
    for path in "$@"; do
        [ -e "$path" ] || missing="$missing $path"
    done
    if [ -z "$missing" ]; then test_pass "$name"; else test_fail "$name: missing$missing"; fi
}

# absent NAME PATH: nothing was written there
absent() {
    if [ -e "$2" ]; then test_fail "$1: $2 exists"; else test_pass "$1"; fi
}

if ! type -P pmat > /dev/null 2>&1; then
    test_skip "pmat is not on PATH: nothing was verified"
    exit 0
fi

VERSION=$(pmat --version | head -n 1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
echo "=== Chapter 6 (scaffold) with pmat $VERSION ==="
since_3_75_1() {
    local major minor patch
    IFS=. read -r major minor patch <<< "$VERSION"
    [ $((major * 1000000 + minor * 1000 + patch)) -ge 3075001 ]
}

TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT
cd "$TEST_DIR" || exit 1

echo "--- Project files"
check "a project for Rust" 0 "Project scaffolded successfully" \
    pmat scaffold project rust --templates makefile,readme,gitignore \
    -p project_name=my_tool -p description="My tool"
created "it has the three files" my_tool/README.md my_tool/Makefile my_tool/.gitignore
absent "and no Cargo.toml" my_tool/Cargo.toml
for toolchain in deno python-uv; do
    check "a project for $toolchain" 0 "Project scaffolded successfully" \
        pmat scaffold project "$toolchain" --templates makefile,readme,gitignore \
        -p project_name="my_$toolchain" -p description="My tool"
    created "it has the three files" "my_$toolchain/README.md" "my_$toolchain/Makefile" "my_$toolchain/.gitignore"
done
if since_3_75_1; then
    check "a missing parameter is named, exit code 1" 1 "project_name - required parameter(s) missing" \
        pmat scaffold project rust --templates makefile
else
    test_skip "a missing parameter exits with 0 before 3.75.1"
fi

echo "--- Agents"
for template in calculator hybrid mcp-server state-machine; do
    check "the list has $template" 0 "$template" pmat scaffold list-templates
done
check "an MCP server" 0 "" pmat scaffold agent --name my_agent --template mcp-server
created "it has the files that the chapter shows" my_agent/.pmat/agent.toml \
    my_agent/.pmat/quality-gates.toml my_agent/Cargo.toml my_agent/README.md my_agent/src/main.rs \
    my_agent/src/agent/core.rs my_agent/src/mcp/tools.rs my_agent/src/mcp/server.rs \
    my_agent/src/quality my_agent/tests/deterministic.rs my_agent/tests/integration.rs
check "a state machine" 0 "" pmat scaffold agent --name my_machine --template state-machine
check "a calculator" 0 "" pmat scaffold agent --name my_calculator --template calculator
check "a hybrid agent" 0 "" pmat scaffold agent --name my_hybrid --template hybrid \
    --deterministic-core rules --probabilistic-wrapper llm
created "each has its main.rs" my_machine/src/main.rs my_calculator/src/main.rs my_hybrid/src/main.rs
check "a hybrid agent needs both options" 1 "" \
    pmat scaffold agent --name half --template hybrid --deterministic-core rules
check "a dry run says what it would do" 0 "Dry run mode - would generate the following" \
    pmat scaffold agent --name not_yet --template mcp-server --dry-run
absent "and writes nothing" not_yet

echo "--- An existing folder"
echo "mine" > my_agent/README.md
check "is left alone" 1 "" pmat scaffold agent --name my_agent --template mcp-server
if [ "$(cat my_agent/README.md)" = mine ]; then test_pass "my file is unchanged"; else test_fail "my file was replaced"; fi
if since_3_75_1; then
    check "--force writes into it" 0 "" pmat scaffold agent --name my_agent --template mcp-server --force
    if [ "$(cat my_agent/README.md.pmat-backup)" = mine ]; then test_pass "and keeps my file"; else test_fail "my file is lost"; fi
else
    test_skip "--force keeps no copy before 3.75.1"
fi

echo "--- WebAssembly and sub-agents"
check "a WebAssembly library" 0 "" pmat scaffold wasm --name my_wasm
created "it has a Makefile and a git repository" my_wasm/Makefile my_wasm/Cargo.toml my_wasm/src/lib.rs my_wasm/.git
check "a sub-agent" 0 "" pmat scaffold create-subagent complexity-analyst
created "its definition is in .claude/subagents" .claude/subagents
if since_3_75_1; then
    echo "my own line" >> .claude/subagents/complexity-analyst.md
    check "a definition that you changed is not replaced" 1 "complexity-analyst.md" \
        pmat scaffold create-subagent complexity-analyst
    check "my line is still there" 0 "my own line" tail -n 1 .claude/subagents/complexity-analyst.md
else
    test_skip "an existing definition is replaced before 3.75.1"
fi

echo "--- What PMAT refuses"
if since_3_75_1; then
    check "--features for an agent" 2 "--features" \
        pmat scaffold agent --name no_agent --template mcp-server --features tracing
    check "--quality for another template" 2 "--quality" \
        pmat scaffold agent --name no_agent --template calculator --quality extreme
    check "an unknown template" 2 "no_such_template" \
        pmat scaffold agent --name no_agent --template no_such_template
    absent "nothing was created" no_agent
    check "--features for WebAssembly" 2 "--features" pmat scaffold wasm --name no_wasm --features simd
    check "another framework" 2 "--framework pure-wasm" pmat scaffold wasm --name no_wasm --framework pure-wasm
    absent "nothing was created" no_wasm
    check "validate-template" 2 "not implemented" pmat scaffold validate-template my_agent/Cargo.toml
else
    test_skip "options without effect are accepted before 3.75.1"
fi

echo ""
echo "Passed: $PASS_COUNT, failed: $FAIL_COUNT, skipped: $SKIP_COUNT"
[ "$FAIL_COUNT" -eq 0 ]
