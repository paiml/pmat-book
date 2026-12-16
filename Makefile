# PMAT Book Makefile
# Quality Gates and Development Commands

.PHONY: all build serve test clean lint validate help install-deps \
        test-commands test-commands-selftest test-flags test-flags-lower \
        test-flags-deep test-flags-selftest test-gates-speed test-gates lint-shell test-scripts-named

# Default target
all: validate build

# Help target
help:
	@echo "PMAT Book Development Commands:"
	@echo ""
	@echo "📚 BOOK OPERATIONS:"
	@echo "  make build             - Build the book with mdBook"
	@echo "  make serve             - Serve the book locally with auto-reload"
	@echo "  make clean             - Remove all build artifacts"
	@echo ""
	@echo "🧪 TESTING OPERATIONS:"
	@echo "  make test              - Test all code examples"
	@echo "  make test-ch01         - Test Chapter 1 examples"
	@echo "  make test-ch02         - Test Chapter 2 examples"
	@echo "  make test-ch03         - Test Chapter 3 examples"
	@echo "  make test-ch04         - Test Chapter 4 examples"
	@echo "  make test-ch25         - Test Chapter 25 Sub-Agents"
	@echo "  make test-ch26         - Test Chapter 26 Graph Statistics"
	@echo "  make test-ch30         - Test Chapter 30 File Exclusions"
	@echo "  make test-all-chapters - Run ALL chapter tests"
	@echo ""
	@echo "🚦 POKA-YOKE GATES (what CI enforces):"
	@echo "  make test-gates        - Run every gate below, in cost order"
	@echo "  make test-commands     - Every documented command must EXIST"
	@echo "  make test-flags        - Every documented command must PARSE (fast, hermetic)"
	@echo "  make test-flags-lower  - ...and write the improved count into the baseline"
	@echo "  make test-flags-deep   - ...by running each one for real (slower, finds"
	@echo "                           missing-required-argument, which --help hides)"
	@echo "  make test-flags-selftest - Prove the flag gate can go red (mutation test)"
	@echo "  make test-gates-speed  - Prove the speed gates' equivalence and fail-closed claims"
	@echo "  make lint-shell        - shellcheck every gate script"
	@echo ""
	@echo "🎨 CODE QUALITY:"
	@echo "  make lint              - Lint all code examples"
	@echo "  make lint-markdown     - Validate markdown links"
	@echo "  make dogfood-pmat      - Run PMAT analysis on book itself"
	@echo "  make quality-gate      - Check quality gates (Grade B+ minimum)"
	@echo "  make validate          - Run ALL quality checks"
	@echo ""
	@echo "⚙️  SETUP:"
	@echo "  make install-deps      - Install required dependencies"
	@echo ""

# Install dependencies
install-deps:
	@echo "Installing mdBook and required tools..."
	@command -v mdbook >/dev/null 2>&1 || cargo install mdbook
	@command -v mdbook-linkcheck >/dev/null 2>&1 || cargo install mdbook-linkcheck
	@echo "✅ Dependencies installed"

# Build the book
build: install-deps
	@echo "📚 Building PMAT book..."
	@mdbook build
	@echo "✅ Book built successfully"

# Serve the book locally
serve: install-deps
	@echo "🌐 Serving PMAT book on http://localhost:3000"
	@mdbook serve --open

# Clean build artifacts
clean:
	@echo "🧹 Cleaning build artifacts..."
	@rm -rf book
	@echo "✅ Clean complete"

# Test all code examples
test: test-all-chapters
	@echo "✅ All tests completed"

# Test specific chapters
test-ch01:
	@echo "🧪 Testing Chapter 1 examples..."
	@mkdir -p test-results/ch01
	@chmod +x tests/ch01/test_simple.sh
	@echo "Running Chapter 1 TDD validation..."
	@tests/ch01/test_simple.sh > test-results/ch01/test_simple.log 2>&1 || { cat test-results/ch01/test_simple.log; exit 1; }
	@echo "✅ Chapter 1 tests passed"

test-ch02:
	@echo "🧪 Testing Chapter 2: Getting Started (context command)..."
	@mkdir -p test-results/ch02
	@chmod +x tests/ch02/test_context.sh
	@echo "Running Chapter 2 context tests..."
	@tests/ch02/test_context.sh > test-results/ch02/test_context.log 2>&1 || { cat test-results/ch02/test_context.log; exit 1; }
	@echo "✅ Chapter 2 tests passed"

test-ch03:
	@echo "🧪 Testing Chapter 3 examples..."
	@mkdir -p test-results/ch03
	@chmod +x tests/ch03/test_simple.sh tests/ch03/test_04_mcp_transports.sh
	@echo "Running Chapter 3 MCP TDD validation..."
	@tests/ch03/test_simple.sh > test-results/ch03/test_simple.log 2>&1 || { cat test-results/ch03/test_simple.log; exit 1; }
	@echo "Running Chapter 3.4 MCP transport tests (CLI / stdio / HTTP)..."
	@tests/ch03/test_04_mcp_transports.sh > test-results/ch03/test_04_mcp_transports.log 2>&1 || { cat test-results/ch03/test_04_mcp_transports.log; exit 1; }
	@tail -4 test-results/ch03/test_04_mcp_transports.log
	@echo "✅ Chapter 3 tests passed"

test-ch04:
	@echo "🧪 Testing Chapter 4: Technical Debt Grading (TDG)..."
	@mkdir -p test-results/ch04
	@chmod +x tests/ch04/test_tdg.sh
	@echo "Running Chapter 4 TDG tests..."
	@tests/ch04/test_tdg.sh > test-results/ch04/test_tdg.log 2>&1 || { cat test-results/ch04/test_tdg.log; exit 1; }
	@echo "✅ Chapter 4 TDG tests passed"

test-ch05:
	@echo "🧪 Testing Chapter 5: Analyze Command Suite..."
	@mkdir -p test-results/ch05
	@chmod +x tests/ch05/test_analyze.sh
	@echo "Running Chapter 5 analyze tests..."
	@tests/ch05/test_analyze.sh > test-results/ch05/test_analyze.log 2>&1 || { cat test-results/ch05/test_analyze.log; exit 1; }
	@echo "✅ Chapter 5 tests passed"

test-ch06:
	@echo "🧪 Testing Chapter 6: Scaffold Command..."
	@mkdir -p test-results/ch06
	@chmod +x tests/ch06/test_scaffold.sh
	@echo "Running Chapter 6 scaffold tests..."
	@tests/ch06/test_scaffold.sh > test-results/ch06/test_scaffold.log 2>&1 || { cat test-results/ch06/test_scaffold.log; exit 1; }
	@echo "✅ Chapter 6 tests passed"

test-ch07:
	@echo "🧪 Testing Chapter 7: Quality Gate Command..."
	@mkdir -p test-results/ch07
	@chmod +x tests/ch07/test_quality_gate.sh
	@echo "Running Chapter 7 quality gate tests..."
	@tests/ch07/test_quality_gate.sh > test-results/ch07/test_quality_gate.log 2>&1 || { cat test-results/ch07/test_quality_gate.log; exit 1; }
	@echo "✅ Chapter 7 tests passed"

test-ch08:
	@echo "🧪 Testing Chapter 8: Demo Command..."
	@mkdir -p test-results/ch08
	@chmod +x tests/ch08/test_demo.sh
	@echo "Running Chapter 8 demo tests..."
	@tests/ch08/test_demo.sh > test-results/ch08/test_demo.log 2>&1 || { cat test-results/ch08/test_demo.log; exit 1; }
	@echo "✅ Chapter 8 tests passed"

test-ch09:
	@echo "🧪 Testing Chapter 9: Report Command..."
	@mkdir -p test-results/ch09
	@chmod +x tests/ch09/test_report.sh
	@echo "Running Chapter 9 report tests..."
	@tests/ch09/test_report.sh > test-results/ch09/test_report.log 2>&1 || { cat test-results/ch09/test_report.log; exit 1; }
	@echo "✅ Chapter 9 tests passed"

test-ch10:
	@echo "🧪 Testing Chapter 10: Auto-clippy Integration..."
	@mkdir -p test-results/ch10
	@chmod +x tests/ch10/test_auto_clippy.sh
	@echo "Running Chapter 10 auto-clippy tests..."
	@tests/ch10/test_auto_clippy.sh > test-results/ch10/test_auto_clippy.log 2>&1 || { cat test-results/ch10/test_auto_clippy.log; exit 1; }
	@echo "✅ Chapter 10 tests passed"

test-ch11:
	@echo "🧪 Testing Chapter 11: Custom Quality Rules..."
	@mkdir -p test-results/ch11
	@chmod +x tests/ch11/test_custom_rules.sh
	@echo "Running Chapter 11 custom rules tests..."
	@tests/ch11/test_custom_rules.sh > test-results/ch11/test_custom_rules.log 2>&1 || { cat test-results/ch11/test_custom_rules.log; exit 1; }
	@echo "✅ Chapter 11 tests passed"

test-ch12:
	@echo "🧪 Testing Chapter 12: Architecture Analysis..."
	@mkdir -p test-results/ch12
	@chmod +x tests/ch12/test_architecture.sh
	@echo "Running Chapter 12 architecture tests..."
	@tests/ch12/test_architecture.sh > test-results/ch12/test_architecture.log 2>&1 || { cat test-results/ch12/test_architecture.log; exit 1; }
	@echo "✅ Chapter 12 tests passed"

test-ch13:
	@echo "🧪 Testing Chapter 13: Multi-Language Project Examples..."
	@mkdir -p test-results/ch13
	@chmod +x tests/ch13/test_language_examples.sh
	@echo "Running Chapter 13 language examples tests..."
	@tests/ch13/test_language_examples.sh > test-results/ch13/test_language_examples.log 2>&1 || { cat test-results/ch13/test_language_examples.log; exit 1; }
	@echo "✅ Chapter 13 tests passed"

test-ch14:
	@echo "🧪 Testing Chapter 14: Multi-Language Project Examples..."
	@mkdir -p test-results/ch14
	@chmod +x tests/ch13/test_minimal.sh
	@echo "Running Chapter 14 language examples tests..."
	@tests/ch13/test_minimal.sh > test-results/ch14/test_minimal.log 2>&1 || { cat test-results/ch14/test_minimal.log; exit 1; }
	@echo "✅ Chapter 14 tests passed"

test-ch15:
	@echo "🧪 Testing Chapter 15: Complete MCP Tools Reference..."
	@mkdir -p test-results/ch15
	@chmod +x tests/ch15/test_mcp_minimal.sh
	@echo "Running Chapter 15 MCP tools tests..."
	@tests/ch15/test_mcp_minimal.sh > test-results/ch15/test_mcp_minimal.log 2>&1 || { cat test-results/ch15/test_mcp_minimal.log; exit 1; }
	@echo "✅ Chapter 15 tests passed"

test-ch16:
	@echo "🧪 Testing Chapter 16: Deep Context Analysis..."
	@mkdir -p test-results/ch16
	@chmod +x tests/ch16/test_deep_context_minimal.sh
	@echo "Running Chapter 16 deep context tests..."
	@tests/ch16/test_deep_context_minimal.sh > test-results/ch16/test_deep_context_minimal.log 2>&1 || { cat test-results/ch16/test_deep_context_minimal.log; exit 1; }
	@echo "✅ Chapter 16 tests passed"

test-ch17:
	@echo "🧪 Testing Chapter 17: WebAssembly Analysis and Security..."
	@mkdir -p test-results/ch17
	@chmod +x tests/ch17/test_wasm_minimal.sh
	@echo "Running Chapter 17 WASM analysis tests..."
	@tests/ch17/test_wasm_minimal.sh > test-results/ch17/test_wasm_minimal.log 2>&1 || { cat test-results/ch17/test_wasm_minimal.log; exit 1; }
	@echo "✅ Chapter 17 tests passed"

test-ch18:
	@echo "🧪 Testing Chapter 18: API Integration..."
	@mkdir -p test-results/ch18
	@chmod +x tests/ch18/test_api.sh
	@echo "Running Chapter 18 API tests..."
	@tests/ch18/test_api.sh > test-results/ch18/test_api.log 2>&1 || { cat test-results/ch18/test_api.log; exit 1; }
	@echo "✅ Chapter 18 tests passed"

test-ch25:
	@echo "🧪 Testing Chapter 25: Sub-Agents and Claude Code Integration..."
	@mkdir -p test-results/ch25
	@chmod +x tests/ch25/test_sub_agents.sh
	@echo "Running Chapter 25 Sub-Agents tests..."
	@tests/ch25/test_sub_agents.sh > test-results/ch25/test_sub_agents.log 2>&1 || { cat test-results/ch25/test_sub_agents.log; exit 1; }
	@echo "✅ Chapter 25 tests passed"

test-ch26:
	@echo "🧪 Testing Chapter 26: Graph Statistics and Network Analysis..."
	@mkdir -p test-results/ch26
	@chmod +x tests/ch26/test_graph_statistics.sh
	@echo "Running Chapter 26 Graph Statistics tests..."
	@tests/ch26/test_graph_statistics.sh > test-results/ch26/test_graph_statistics.log 2>&1 || { cat test-results/ch26/test_graph_statistics.log; exit 1; }
	@echo "✅ Chapter 26 tests passed"

test-ch30:
	@echo "🧪 Testing Chapter 30: File Exclusions (.pmatignore)..."
	@mkdir -p test-results/ch30
	@chmod +x tests/ch30/test_01_pmatignore.sh
	@echo "Running Chapter 30 file exclusion tests..."
	@tests/ch30/test_01_pmatignore.sh > test-results/ch30/test_01_pmatignore.log 2>&1 || { cat test-results/ch30/test_01_pmatignore.log; exit 1; }
	@echo "✅ Chapter 30 tests passed"

# Removed duplicate definitions - using ch17 and ch18 above

test-ch19:
	@echo "🧪 Testing Chapter 19: Agent Daemon Management..."
	@mkdir -p test-results/ch19
	@chmod +x tests/ch19/test_agent_daemon.sh
	@tests/ch19/test_agent_daemon.sh > test-results/ch19/test_agent_daemon.log 2>&1 || { cat test-results/ch19/test_agent_daemon.log; exit 1; }
	@echo "✅ Chapter 19 tests passed"

test-ch20:
	@echo "🧪 Testing Chapter 20: AI-Powered Automated Refactoring..."
	@mkdir -p test-results/ch20
	@chmod +x tests/ch20/test_refactor_auto.sh
	@tests/ch20/test_refactor_auto.sh > test-results/ch20/test_refactor_auto.log 2>&1 || { cat test-results/ch20/test_refactor_auto.log; exit 1; }
	@echo "✅ Chapter 20 tests passed"

test-ch21:
	@echo "🧪 Testing Chapter 21: Template Generation and Scaffolding..."
	@mkdir -p test-results/ch21
	@chmod +x tests/ch21/test_templates.sh
	@tests/ch21/test_templates.sh > test-results/ch21/test_templates.log 2>&1 || { cat test-results/ch21/test_templates.log; exit 1; }
	@echo "✅ Chapter 21 tests passed"

test-all-chapters: test-scripts-named test-ch01 test-ch02 test-ch03 test-ch04 test-ch05 test-ch06 test-ch07 test-ch08 test-ch09 test-ch10 test-ch11 test-ch12 test-ch13 test-ch14 test-ch15 test-ch16 test-ch17 test-ch18 test-ch25 test-ch26 test-ch30 test-ch01-01-installation test-ch01-02-first-analysis test-ch09-precommit-hooks test-ch10-precommit test-ch13-performance test-ch14-large-codebases test-ch14-qdd test-ch15-issue-053-batch2 test-ch15-issue-053-batch3 test-ch15-issue-053-batch4 test-ch15-team-workflows test-ch16-cicd test-ch17-plugins test-ch18-api-server test-ch18-tool-count test-ch19-agent-monitoring test-ch19-ai test-ch20-refactor-interactive test-ch21-scaffold test-ch22-diagnostics test-ch22-health-monitoring test-ch23-benchmarks test-ch24-cache test-ch24-memory

# Every chapter test script must be named by a target (see tests/test_makefile_names_every_script.sh).
test-scripts-named:
	@bash tests/test_makefile_names_every_script.sh
	@bash tests/test_makefile_names_every_script.sh --selftest

test-ch01-01-installation:
	@mkdir -p test-results/ch01 && tests/ch01/test_01_installation.sh > test-results/ch01/test_01_installation.log 2>&1 || { cat test-results/ch01/test_01_installation.log; exit 1; }

test-ch01-01-installation-simple:
	@mkdir -p test-results/ch01 && tests/ch01/test_01_installation_simple.sh > test-results/ch01/test_01_installation_simple.log 2>&1 || { cat test-results/ch01/test_01_installation_simple.log; exit 1; }

test-ch01-02-first-analysis:
	@mkdir -p test-results/ch01 && tests/ch01/test_02_first_analysis.sh > test-results/ch01/test_02_first_analysis.log 2>&1 || { cat test-results/ch01/test_02_first_analysis.log; exit 1; }

test-ch03-01-mcp-setup:
	@mkdir -p test-results/ch03 && tests/ch03/test_01_mcp_setup.sh > test-results/ch03/test_01_mcp_setup.log 2>&1 || { cat test-results/ch03/test_01_mcp_setup.log; exit 1; }

test-ch03-02-mcp-tools:
	@mkdir -p test-results/ch03 && tests/ch03/test_02_mcp_tools.sh > test-results/ch03/test_02_mcp_tools.log 2>&1 || { cat test-results/ch03/test_02_mcp_tools.log; exit 1; }

test-ch09-precommit-hooks:
	@mkdir -p test-results/ch09 && tests/ch09/test_precommit_hooks.sh > test-results/ch09/test_precommit_hooks.log 2>&1 || { cat test-results/ch09/test_precommit_hooks.log; exit 1; }

test-ch10-precommit:
	@mkdir -p test-results/ch10 && tests/ch10/test_precommit.sh > test-results/ch10/test_precommit.log 2>&1 || { cat test-results/ch10/test_precommit.log; exit 1; }

test-ch13-performance:
	@mkdir -p test-results/ch13 && tests/ch13/test_performance.sh > test-results/ch13/test_performance.log 2>&1 || { cat test-results/ch13/test_performance.log; exit 1; }

test-ch14-large-codebases:
	@mkdir -p test-results/ch14 && tests/ch14/test_large_codebases.sh > test-results/ch14/test_large_codebases.log 2>&1 || { cat test-results/ch14/test_large_codebases.log; exit 1; }

test-ch14-qdd:
	@mkdir -p test-results/ch14 && tests/ch14/test_qdd.sh > test-results/ch14/test_qdd.log 2>&1 || { cat test-results/ch14/test_qdd.log; exit 1; }

test-ch15-issue-053-batch2:
	@mkdir -p test-results/ch15 && tests/ch15/test_issue_053_batch2.sh > test-results/ch15/test_issue_053_batch2.log 2>&1 || { cat test-results/ch15/test_issue_053_batch2.log; exit 1; }

test-ch15-issue-053-batch3:
	@mkdir -p test-results/ch15 && tests/ch15/test_issue_053_batch3.sh > test-results/ch15/test_issue_053_batch3.log 2>&1 || { cat test-results/ch15/test_issue_053_batch3.log; exit 1; }

test-ch15-issue-053-batch4:
	@mkdir -p test-results/ch15 && tests/ch15/test_issue_053_batch4.sh > test-results/ch15/test_issue_053_batch4.log 2>&1 || { cat test-results/ch15/test_issue_053_batch4.log; exit 1; }

test-ch15-issue-053-batch5:
	@mkdir -p test-results/ch15 && tests/ch15/test_issue_053_batch5.sh > test-results/ch15/test_issue_053_batch5.log 2>&1 || { cat test-results/ch15/test_issue_053_batch5.log; exit 1; }

test-ch15-mcp-tools:
	@mkdir -p test-results/ch15 && tests/ch15/test_mcp_tools.sh > test-results/ch15/test_mcp_tools.log 2>&1 || { cat test-results/ch15/test_mcp_tools.log; exit 1; }

test-ch15-team-workflows:
	@mkdir -p test-results/ch15 && tests/ch15/test_team_workflows.sh > test-results/ch15/test_team_workflows.log 2>&1 || { cat test-results/ch15/test_team_workflows.log; exit 1; }

test-ch16-cicd:
	@mkdir -p test-results/ch16 && tests/ch16/test_cicd.sh > test-results/ch16/test_cicd.log 2>&1 || { cat test-results/ch16/test_cicd.log; exit 1; }

test-ch16-deep-context:
	@mkdir -p test-results/ch16 && tests/ch16/test_deep_context.sh > test-results/ch16/test_deep_context.log 2>&1 || { cat test-results/ch16/test_deep_context.log; exit 1; }

test-ch17-plugins:
	@mkdir -p test-results/ch17 && tests/ch17/test_plugins.sh > test-results/ch17/test_plugins.log 2>&1 || { cat test-results/ch17/test_plugins.log; exit 1; }

test-ch17-wasm-features:
	@mkdir -p test-results/ch17 && tests/ch17/test_wasm_features.sh > test-results/ch17/test_wasm_features.log 2>&1 || { cat test-results/ch17/test_wasm_features.log; exit 1; }

test-ch18-api-minimal:
	@mkdir -p test-results/ch18 && tests/ch18/test_api_minimal.sh > test-results/ch18/test_api_minimal.log 2>&1 || { cat test-results/ch18/test_api_minimal.log; exit 1; }

test-ch18-api-server:
	@mkdir -p test-results/ch18 && tests/ch18/test_api_server.sh > test-results/ch18/test_api_server.log 2>&1 || { cat test-results/ch18/test_api_server.log; exit 1; }

test-ch18-tool-count:
	@mkdir -p test-results/ch18 && tests/ch18/test_tool_count.sh > test-results/ch18/test_tool_count.log 2>&1 || { cat test-results/ch18/test_tool_count.log; exit 1; }

test-ch19-agent-monitoring:
	@mkdir -p test-results/ch19 && tests/ch19/test_agent_monitoring.sh > test-results/ch19/test_agent_monitoring.log 2>&1 || { cat test-results/ch19/test_agent_monitoring.log; exit 1; }

test-ch19-ai:
	@mkdir -p test-results/ch19 && tests/ch19/test_ai.sh > test-results/ch19/test_ai.log 2>&1 || { cat test-results/ch19/test_ai.log; exit 1; }

test-ch20-refactor-interactive:
	@mkdir -p test-results/ch20 && tests/ch20/test_refactor_interactive.sh > test-results/ch20/test_refactor_interactive.log 2>&1 || { cat test-results/ch20/test_refactor_interactive.log; exit 1; }

test-ch21-scaffold:
	@mkdir -p test-results/ch21 && tests/ch21/test_scaffold.sh > test-results/ch21/test_scaffold.log 2>&1 || { cat test-results/ch21/test_scaffold.log; exit 1; }

test-ch22-diagnostics:
	@mkdir -p test-results/ch22 && tests/ch22/test_diagnostics.sh > test-results/ch22/test_diagnostics.log 2>&1 || { cat test-results/ch22/test_diagnostics.log; exit 1; }

test-ch22-health-monitoring:
	@mkdir -p test-results/ch22 && tests/ch22/test_health_monitoring.sh > test-results/ch22/test_health_monitoring.log 2>&1 || { cat test-results/ch22/test_health_monitoring.log; exit 1; }

test-ch23-benchmarks:
	@mkdir -p test-results/ch23 && tests/ch23/test_benchmarks.sh > test-results/ch23/test_benchmarks.log 2>&1 || { cat test-results/ch23/test_benchmarks.log; exit 1; }

test-ch23-performance:
	@mkdir -p test-results/ch23 && tests/ch23/test_performance.sh > test-results/ch23/test_performance.log 2>&1 || { cat test-results/ch23/test_performance.log; exit 1; }

test-ch24-cache:
	@mkdir -p test-results/ch24 && tests/ch24/test_cache.sh > test-results/ch24/test_cache.log 2>&1 || { cat test-results/ch24/test_cache.log; exit 1; }

test-ch24-memory:
	@mkdir -p test-results/ch24 && tests/ch24/test_memory.sh > test-results/ch24/test_memory.log 2>&1 || { cat test-results/ch24/test_memory.log; exit 1; }

# Lint code examples
lint: lint-shell
	@echo "🎨 Linting code examples..."
	@# TODO: Add linting for bash and JSON examples

# Validate markdown links (fail-closed when mdbook-linkcheck is absent)
lint-markdown:
	@echo "🔗 Validating markdown links..."
	@command -v mdbook-linkcheck >/dev/null 2>&1 || { \
		echo "❌ mdbook-linkcheck is not installed, so markdown links were NOT validated."; \
		echo "   Install it (cargo install mdbook-linkcheck)."; \
		exit 1; }
	@mdbook-linkcheck --standalone .

# PMAT dogfooding - analyze our own codebase (fail-closed: never mask command errors)
dogfood-pmat:
	@echo "🐕 Running PMAT analysis on book codebase..."
	@command -v pmat >/dev/null 2>&1 || { echo "❌ PMAT not installed. Run: cargo install pmat"; exit 1; }
	@mkdir -p pmat-reports
	@echo "Running PMAT context generation..."
	@pmat context > pmat-reports/context.txt
	@echo "Running PMAT complexity analysis..."
	@pmat analyze complexity --project-path . > pmat-reports/complexity.txt
	@echo "Running PMAT dead code analysis..."
	@pmat analyze dead-code --path . > pmat-reports/dead-code.txt
	@echo "Running PMAT technical debt analysis..."
	@pmat analyze satd --path . --exclude "book/**" --format json > pmat-reports/technical-debt.json
	@echo "📊 PMAT reports generated in pmat-reports/"
	@ls -la pmat-reports/

# Check quality gates with PMAT (fail-closed on missing or empty reports)
quality-gate:
	@echo "🚪 Checking quality gates..."
	@if [ ! -s pmat-reports/context.txt ] || [ ! -s pmat-reports/technical-debt.json ]; then $(MAKE) dogfood-pmat; fi
	@echo "Checking PMAT analysis results..."
	@command -v jq >/dev/null 2>&1 || { echo "❌ jq is required to parse PMAT reports"; exit 1; }
	@for f in pmat-reports/context.txt pmat-reports/complexity.txt pmat-reports/dead-code.txt pmat-reports/technical-debt.json; do \
		[ -s "$$f" ] || { echo "❌ Quality gate failed: missing or empty report $$f"; exit 1; }; \
	done
	@SATD_COUNT=$$(jq -er '.total_violations' pmat-reports/technical-debt.json); \
	echo "Technical Debt Violations: $$SATD_COUNT"; \
	if [ "$$SATD_COUNT" -gt 10 ]; then \
		echo "❌ Quality gate failed: Too many technical debt violations ($$SATD_COUNT > 10)"; \
		exit 1; \
	fi
	@echo "✅ Complexity analysis completed"
	@CONTEXT_SIZE=$$(wc -c < pmat-reports/context.txt); \
	echo "✅ Context generated: $$CONTEXT_SIZE bytes"
	@echo "✅ Quality gates passed"

# Run all quality checks
validate: test lint lint-markdown dogfood-pmat quality-gate
	@echo "✅ All quality checks passed"
# POKA-YOKE: every `pmat` command the book prints must exist in the pmat it
# documents. A ratchet — the count of unresolvable paths may only go down.
# Fails (exit 2) when pmat is absent rather than skipping: a gate that passes
# when it cannot measure is how this book shipped 88 green MOCK_MODE assertions.
test-commands:
	@bash scripts/verify-documented-commands.sh

# POKA-YOKE II: every `pmat` command the book prints must also PARSE — the flags
# and argument shapes, not just the subcommand name. Its sibling above checks
# existence and explicitly declines to check flags; between them they cover the
# whole of what a reader types.
#
# Default mode appends `--help`, which reproduces clap's usage error without
# running anything, so this is hermetic and takes seconds. See the script header
# for why that is sound and where its one blind spot is.
test-flags:
	@bash scripts/verify-documented-flags.sh

test-flags-lower:
	@bash scripts/verify-documented-flags.sh --lower

# Runs each command FOR REAL in a throwaway directory. Finds the one class
# `--help` probing cannot see (required arguments that were never supplied).
# Slower, and it holds back servers, daemons and `comply` — see the denylist in
# the script. Not on the PR path; run it deliberately or let the weekly CI job.
test-flags-deep:
	@bash scripts/verify-documented-flags.sh --execute

# A gate nobody has watched fail is a gate nobody has tested. Plants four known
# defects in a scratch copy of the book, demands the flag gate goes red AND
# names each one, then plants a VALID command and demands it stays green.
test-flags-selftest:
	@bash scripts/selftest-documented-flags.sh

# Fail-closed, deliberately. Every hazard these gates guard against is a shell
# hazard — `$$?` after a pipe, `grep -c` exiting 1 on no match, a subprocess
# whose stderr was thrown away. Skipping the linter when it is absent would be
# the same mistake in a different place.
lint-shell:
	@command -v shellcheck >/dev/null 2>&1 || { \
		echo "❌ shellcheck is not installed, so the gate scripts were NOT linted."; \
		echo "   That is a failure, not a skip: install it (apt install shellcheck)."; \
		exit 1; }
	@shellcheck scripts/*.sh
	@echo "✅ gate scripts are shellcheck-clean"

# Everything the poka-yoke lane owns, cheapest first so the fastest signal
# arrives first — and so that `test-commands`, which fails whenever the book
# IMPROVES until someone lowers its baseline by hand, cannot mask the result of
# the gates after it.
test-commands-selftest:
	@bash scripts/selftest-documented-commands.sh

# Equivalence and fail-closed assertions for the speed-related gate paths: diff
# reports name only new failures, JOBS=1 == JOBS=4 over a multi-batch corpus,
# exit 2 is never counted as a parse failure, and --compare-report fails closed.
test-gates-speed:
	@bash scripts/selftest-gates-speed.sh

test-gates: lint-shell test-commands-selftest test-flags test-commands test-flags-selftest test-gates-speed
	@echo "✅ All poka-yoke gates passed"
