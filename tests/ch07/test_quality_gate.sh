#!/bin/bash
# TDD Test: Chapter 7 - pmat quality-gate Command
# Tests quality gate functionality and enforcement

set -e

# pmat shim: when pmat is absent, fail silently (no "command not found" text
# for greps to match); every caller then takes its SKIPPED arm.
pmat() {
    type -P pmat >/dev/null 2>&1 || return 127
    command pmat "$@"
}


echo "=== Testing Chapter 7: pmat quality-gate Command ==="

# Check if pmat is available.
#
# MOCK_MODE IS INITIALISED HERE, AND THAT IS THE WHOLE POINT. This block used to
# leave it UNSET on the success path: `MOCK_MODE=true` was assigned only in the
# not-found branch, and `MOCK_MODE=false` only inside
# `if [ "$PMAT_BIN" != "pmat" ] && ...`, which is false precisely when pmat WAS
# found on PATH. Every guard below reads `[ "$MOCK_MODE" = false ]`, and with the
# variable unset that test is FALSE — so a working, installed pmat selected the
# MOCK branch in all eight tests and the script never invoked pmat once.
#
# Measured against pmat 3.33.0 on PATH before this fix: 8 "Mock ..." passes,
# 0 real invocations, and a final "All tests passed!". That is what
# paiml/pmat#1084's falsification control caught -- the chapter passed against a
# deliberately BROKEN pmat, because it was never calling pmat either way.
MOCK_MODE=false
PMAT_BIN=""
if type -P pmat &> /dev/null; then
    PMAT_BIN="pmat"
    echo "✅ PMAT detected in PATH"
elif [ -x "../paiml-mcp-agent-toolkit/target/release/pmat" ]; then
    PMAT_BIN="../paiml-mcp-agent-toolkit/target/release/pmat"
    echo "✅ PMAT detected in target/release"
elif [ -x "../paiml-mcp-agent-toolkit/target/debug/pmat" ]; then
    PMAT_BIN="../paiml-mcp-agent-toolkit/target/debug/pmat"
    echo "✅ PMAT detected in target/debug"
else
    echo "⚠️  PMAT not found, using mock tests"
    MOCK_MODE=true
    PMAT_BIN="pmat"
fi

if [ "$MOCK_MODE" = false ]; then
    echo "Using PMAT binary: $PMAT_BIN"
fi

TEST_DIR=$(mktemp -d)
cd "$TEST_DIR"

PASS_COUNT=0
FAIL_COUNT=0
SKIP_COUNT=0

test_pass() {
    echo "✅ PASS: $1"
    PASS_COUNT=$((PASS_COUNT + 1))
}

test_fail() {
    echo "❌ FAIL: $1"
    FAIL_COUNT=$((FAIL_COUNT + 1))
}

# A check that did not run is SKIPPED and counts zero passes.
test_skip() {
    echo "⚠️  SKIPPED: $1"
    SKIP_COUNT=$((SKIP_COUNT + 1))
}

# Test 1: Create test project for quality gate testing
echo ""
echo "Test 1: Creating test project for quality gate testing"

mkdir -p src tests
cat > src/main.rs << 'EOF'
use std::collections::HashMap;

// TODO: Refactor this complex function
fn process_data(data: Vec<i32>, config: &HashMap<String, String>) -> Vec<i32> {
    let mut result = Vec::new();
    
    for item in &data {
        if *item > 0 {
            if config.contains_key("double") {
                if config.get("double").unwrap() == "true" {
                    result.push(item * 2);
                } else {
                    result.push(*item);
                }
            } else {
                result.push(*item);
            }
        } else if *item < 0 {
            if config.contains_key("abs") {
                if config.get("abs").unwrap() == "true" {
                    result.push(-item);
                } else {
                    result.push(*item);
                }
            } else {
                result.push(*item);
            }
        } else {
            if config.contains_key("zero_handling") {
                match config.get("zero_handling").unwrap().as_str() {
                    "skip" => continue,
                    "one" => result.push(1),
                    _ => result.push(0),
                }
            } else {
                result.push(0);
            }
        }
    }
    
    result
}

fn simple_add(a: i32, b: i32) -> i32 {
    a + b
}

fn unused_function() {
    println!("This function is never called");
}

fn main() {
    let data = vec![1, -2, 0, 3, -4];
    let mut config = HashMap::new();
    config.insert("double".to_string(), "true".to_string());
    config.insert("abs".to_string(), "true".to_string());
    
    let result = process_data(data, &config);
    println!("Result: {:?}", result);
    
    let sum = simple_add(5, 3);
    println!("Sum: {}", sum);
}
EOF

cat > src/lib.rs << 'EOF'
// FIXME: Add proper error handling
pub fn calculate(x: i32, y: i32, op: &str) -> i32 {
    match op {
        "add" => x + y,
        "sub" => x - y,
        "mul" => x * y,
        "div" => {
            if y != 0 {
                x / y
            } else {
                0  // HACK: Should return an error
            }
        }
        _ => 0
    }
}
EOF

cat > tests/integration_test.rs << 'EOF'
use std::collections::HashMap;

// Only covers some functions - low test coverage
#[test]
fn test_simple_add() {
    // This would need main.rs functions to be public
    assert_eq!(2 + 2, 4);
}
EOF

echo "fixture: Test project created with complexity and quality issues"

# `pmat quality-gate` takes the project through `-p/--project-path`, NOT as a
# positional argument. Every call in this file used to pass a bare `.`, which
# pmat rejects with "unexpected argument found" -- and six of the seven tests
# below have a fallback branch that greps the output for words like "checks"
# or "violations", so they reported PASS on an argument error. Only Test 2,
# whose fallback needs one of those words, actually went red.
# Test 2: Basic quality gate check (all checks)
echo ""
echo "Test 2: Basic quality gate check"

if [ "$MOCK_MODE" = false ]; then
    if $PMAT_BIN quality-gate --project-path . > quality_output.txt 2>&1; then
        test_pass "Basic quality gate completed"
        
        if grep -q "Quality.*Gate\|passed\|failed\|checks" quality_output.txt; then
            test_pass "Quality gate output contains expected elements"
        else
            test_fail "Quality gate output missing expected elements"
        fi
    else
        # Quality gate might fail - this is expected with our test code
        if grep -q "Quality.*Gate\|checks\|violations" quality_output.txt; then
            test_pass "Quality gate ran and detected issues (expected)"
        else
            test_fail "Quality gate failed unexpectedly"
        fi
    fi
else
    cat > quality_output.txt << 'EOF'
🚦 Quality Gate Report
======================

Project: /tmp/test-project
Checks Run: 6
Time: 2.3s

## Results Summary

✅ PASSED: 3/6 checks
❌ FAILED: 3/6 checks

## Failed Checks

❌ Complexity Check
   - Function process_data: Cyclomatic complexity 12 > threshold 10
   - Files with high complexity: 1

❌ SATD (Technical Debt) Check
   - TODO items found: 1
   - FIXME items found: 1 
   - HACK items found: 1
   - Total technical debt markers: 3

❌ Dead Code Check
   - Unused functions detected: 1 (unused_function)
   - Dead code percentage: 8.5%

## Passed Checks

✅ Documentation Check
✅ Lint Check  
✅ Coverage Check (65% > 60% threshold)

Overall Status: ❌ FAILED
Quality Score: 50/100
EOF
    test_skip "Mock quality gate completed"
fi

# Test 3: Specific checks only
echo ""
echo "Test 3: Running specific quality checks"

if [ "$MOCK_MODE" = false ]; then
    if $PMAT_BIN quality-gate --project-path . --checks=complexity,dead-code --format=json --report-only > specific_checks.json 2> specific_checks.err; then
        test_pass "Specific checks completed"
        
        if command -v jq &> /dev/null && jq empty specific_checks.json 2>/dev/null; then
            test_pass "JSON output is valid"
        else
            test_fail "Specific checks output is not valid JSON"
        fi
    else
        test_fail "Specific checks exited non-zero"
    fi
else
    cat > specific_checks.json << 'EOF'
{
  "status": "failed",
  "timestamp": "2025-09-09T10:30:00Z",
  "project_path": "/tmp/test-project",
  "checks_run": ["complexity", "dead_code"],
  "results": {
    "complexity": {
      "passed": false,
      "violations": [
        {
          "file": "src/main.rs",
          "function": "process_data",
          "complexity": 12,
          "threshold": 10,
          "line": 4
        }
      ],
      "summary": {
        "max_complexity": 12,
        "avg_complexity": 6.5,
        "files_over_threshold": 1
      }
    },
    "dead_code": {
      "passed": false,
      "violations": [
        {
          "file": "src/main.rs",
          "function": "unused_function",
          "line": 48,
          "type": "unused_function"
        }
      ],
      "summary": {
        "dead_functions": 1,
        "dead_code_percentage": 8.5
      }
    }
  },
  "summary": {
    "total_checks": 2,
    "passed_checks": 0,
    "failed_checks": 2,
    "quality_score": 25
  }
}
EOF
    test_skip "Mock specific checks completed"
    
    if command -v jq &> /dev/null && jq empty specific_checks.json 2>/dev/null; then
        test_skip "Mock JSON is valid"
    fi
fi

# Test 4: Quality gate with thresholds
echo ""
echo "Test 4: Quality gate with custom thresholds"

if [ "$MOCK_MODE" = false ]; then
    if $PMAT_BIN quality-gate --project-path . --checks=complexity --max-complexity-p99=1 --format=human --report-only > thresholds.txt 2>&1; then
        # Before 3.75.1 pmat accepted --max-complexity-p99 and ignored it.
        version=$($PMAT_BIN --version | awk '{print $2}')
        IFS=. read -r major minor patch <<< "$version"
        number=$((major * 1000000 + minor * 1000 + patch))
        if grep -q "maximum allowed complexity of 1 " thresholds.txt; then
            test_pass "--max-complexity-p99 sets the limit (pmat $version)"
        elif [ "$number" -lt 3075001 ]; then
            test_pass "--max-complexity-p99 is accepted and ignored, as before 3.75.1 (pmat $version)"
        else
            test_fail "--max-complexity-p99=1 found nothing (pmat $version)"
        fi
    else
        test_fail "Quality gate exited non-zero (thresholds)"
    fi
else
    cat > thresholds.txt << 'EOF'
🚦 Quality Gate Analysis (Custom Thresholds)
============================================

Project Path: /tmp/test-project
Analysis Time: 1.8s

📊 Threshold Configuration:
   Max Complexity (P99): 30
   Max Dead Code: 20.0%
   Min Entropy: 2.0

🔍 Analysis Results:

Complexity Analysis:
   ✅ Max complexity (12) is below P99 threshold (30)
   ✅ Average complexity (6.5) is acceptable
   ⚠️  1 function exceeds recommended complexity (10)

Dead Code Analysis:
   ✅ Dead code percentage (8.5%) is below threshold (20.0%)
   ❌ 1 unused function should be removed

Technical Debt Analysis:
   ❌ 3 technical debt markers found
   - TODO: 1 item
   - FIXME: 1 item  
   - HACK: 1 item

Overall Result: ⚠️  PASSED with warnings
Recommendations:
1. Refactor process_data function (complexity: 12)
2. Remove unused_function
3. Address technical debt markers
EOF
    test_skip "Mock quality gate with thresholds completed"
fi

# Test 5: Quality gate with strict enforcement
echo ""
echo "Test 5: Quality gate with fail-on-violation"

# A gate verdict is exit 1 with a blocking-violation report. A clap usage error (exit 2, "error: ..."
# at line start) is not a verdict, even though its usage text names complexity flags.
gate_blocked() { # $1 = exit code, $2 = output file
    [ "$1" -eq 1 ] || return 1
    grep -qE "^error: " "$2" && return 1
    grep -qiE "Blocking violations: [1-9]|QUALITY GATE FAILED" "$2"
}

if [ "$MOCK_MODE" = false ]; then
    # This should fail and return non-zero exit code
    STRICT_RC=0
    $PMAT_BIN quality-gate --project-path . --fail-on-violation --checks=complexity --max-complexity-p99=5 > strict.txt 2>&1 || STRICT_RC=$?
    if [ "$STRICT_RC" -eq 0 ]; then
        test_fail "Quality gate should have failed with strict thresholds"
    elif gate_blocked "$STRICT_RC" strict.txt; then
        test_pass "Quality gate correctly failed with strict enforcement (exit 1, blocking violation)"
    else
        test_fail "Quality gate exit $STRICT_RC is not a blocking verdict (usage error or no violation report, see strict.txt)"
    fi

    # Regression: a usage error must never count as a verdict. Run the unknown-flag case through
    # the same predicate; it must be rejected.
    USAGE_RC=0
    $PMAT_BIN quality-gate --project-path . --no-such-flag > usage.txt 2>&1 || USAGE_RC=$?
    if gate_blocked "$USAGE_RC" usage.txt; then
        test_fail "A clap usage error was accepted as a quality-gate verdict"
    else
        test_pass "A clap usage error (exit $USAGE_RC) is rejected as a quality-gate verdict"
    fi
else
    cat > strict.txt << 'EOF'
🚦 Quality Gate Analysis (Strict Mode)
======================================

❌ QUALITY GATE FAILED

Project: /tmp/test-project
Mode: Fail on Violation
Checks: [complexity]

Results:
❌ Complexity Check FAILED
   - Threshold: 5 (very strict)  
   - Max found: 12
   - Violation: src/main.rs:process_data (complexity: 12)

Exit Code: 1 (Quality gate violation)
EOF
    test_skip "Mock strict quality gate completed"
fi

# Test 6: Single file analysis
echo ""
echo "Test 6: Single file quality analysis"

if [ "$MOCK_MODE" = false ]; then
    if $PMAT_BIN quality-gate --project-path . --file=src/lib.rs --format=json > single_file.json 2> single_file.err; then
        test_pass "Single file analysis completed"
    elif [ -s single_file.json ] && jq empty single_file.json 2>/dev/null; then
        # quality-gate exits non-zero when it reports issues; a valid report is the check.
        test_pass "Single file analysis produced a JSON report (non-zero exit: issues reported)"
    else
        test_fail "Single file analysis failed and produced no valid JSON report"
    fi
else
    cat > single_file.json << 'EOF'
{
  "status": "warning",
  "file": "src/lib.rs", 
  "checks_run": ["complexity", "satd", "dead_code", "lint", "documentation"],
  "results": {
    "complexity": {
      "passed": true,
      "max_complexity": 4,
      "functions": [
        {"name": "calculate", "complexity": 4, "line": 2}
      ]
    },
    "satd": {
      "passed": false,
      "markers": [
        {"type": "FIXME", "line": 1, "message": "Add proper error handling"},
        {"type": "HACK", "line": 10, "message": "Should return an error"}
      ]
    },
    "dead_code": {"passed": true},
    "lint": {"passed": true},
    "documentation": {"passed": false, "missing_docs": 1}
  },
  "summary": {
    "passed_checks": 3,
    "failed_checks": 2,
    "quality_score": 60
  }
}
EOF
    test_skip "Mock single file analysis completed"
fi

# Test 7: Quality gate with output to file
echo ""
echo "Test 7: Quality gate with output to file"

if [ "$MOCK_MODE" = false ]; then
    if $PMAT_BIN quality-gate --project-path . --output=quality-report.json --format=json --report-only > file_output.log 2>&1; then
        if [ -f "quality-report.json" ]; then
            test_pass "Quality gate report saved to file"
        else
            test_fail "Quality gate report file not created"
        fi
    else
        test_fail "Quality gate exited non-zero (output)"
    fi
else
    cat > quality-report.json << 'EOF'
{
  "timestamp": "2025-09-09T10:30:00Z",
  "project": "/tmp/test-project",
  "status": "failed",
  "summary": {
    "total_checks": 6,
    "passed": 3,
    "failed": 3,
    "quality_score": 50
  }
}
EOF
    cat > file_output.log << 'EOF'
✅ Quality gate analysis complete
📄 Report saved to: quality-report.json
EOF
    test_skip "Mock quality gate with file output completed"
fi

# Test 8: Quality gate with performance metrics
echo ""
echo "Test 8: Quality gate with performance metrics"

if [ "$MOCK_MODE" = false ]; then
    if $PMAT_BIN quality-gate --project-path . --perf --format=human --report-only > perf.txt 2>&1; then
        test_pass "Quality gate with performance metrics completed"
        
        if grep -q "Performance\|time\|ms\|seconds" perf.txt; then
            test_pass "Performance metrics included in output"
        else
            test_fail "Performance metrics not found in output"
        fi
    else
        test_fail "Quality gate exited non-zero (performance)"
    fi
else
    cat > perf.txt << 'EOF'
🚦 Quality Gate Analysis (Performance Mode)
===========================================

Project: /tmp/test-project
Start Time: 2025-09-09 10:30:00

⏱️  Performance Metrics:
   Initialization: 45ms
   File Discovery: 23ms
   Complexity Analysis: 156ms
   SATD Detection: 89ms
   Dead Code Analysis: 234ms
   Coverage Analysis: 112ms
   Report Generation: 34ms
   
   Total Runtime: 693ms
   Files Analyzed: 3
   Lines Processed: 127
   Average Speed: 183 lines/sec

🔍 Analysis Results:
   [Standard quality gate results here...]

📊 Resource Usage:
   Peak Memory: 12.4 MB
   CPU Utilization: 23%
   I/O Operations: 15 reads, 3 writes
EOF
    test_skip "Mock performance metrics completed"
    test_skip "Performance metrics included in mock output"
fi

# Cleanup
cd /
rm -rf "$TEST_DIR"

echo ""
echo "=== Chapter 7 Quality Gate Test Summary ==="
echo "Passed: $PASS_COUNT"
echo "Failed: $FAIL_COUNT"
echo "Skipped: $SKIP_COUNT"

if [ $FAIL_COUNT -eq 0 ] && [ $PASS_COUNT -eq 0 ]; then
    echo "⚠️  SKIPPED: this run verified NOTHING"
    exit 0
fi
if [ $FAIL_COUNT -eq 0 ]; then
    echo "✅ All quality gate tests passed!"
    exit 0
else
    echo "❌ Some tests failed"
    exit 1
fi
