# rxget monorepo tasks.
#
#   make            # list targets
#   make check      # everything CI should run: format, analyze, tests, 100% coverage
#   make test       # all test suites
#   make coverage   # all test suites with coverage, fails below $(MIN_COVERAGE)%
#
# Per-package targets exist too: make test-rxget, make coverage-lint, ...

SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help

ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
PKG := $(ROOT)/packages
MIN_COVERAGE ?= 100

FLUTTER ?= flutter
DART ?= dart

FLUTTER_PACKAGES := rxget hooks_rxget
DART_PACKAGES := rxget_annotation rxget_generator rxget_lint
EXAMPLES := examples/counter_example packages/rxget_generator/example

CHECK_COVERAGE := $(DART) $(ROOT)/scripts/check_coverage.dart

# `flutter test` can rewrite packages/rxget/analysis_options.yaml. Keep a copy
# and put it back afterwards so running the tests never leaves a diff.
define keep_analysis_options
cp "$(1)/analysis_options.yaml" "$(1)/.analysis_options.yaml.bak"; \
trap 'mv -f "$(1)/.analysis_options.yaml.bak" "$(1)/analysis_options.yaml"' EXIT;
endef

.PHONY: help
help: ## List targets
	@grep -hE '^[a-zA-Z0-9_-]+:.*## ' $(MAKEFILE_LIST) \
	    | awk 'BEGIN {FS = ":.*## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'

# ---------------------------------------------------------------- setup ---

.PHONY: get
get: ## pub get in every package and example
	@for p in $(FLUTTER_PACKAGES); do (cd $(PKG)/$$p && $(FLUTTER) pub get); done
	@for p in $(DART_PACKAGES); do (cd $(PKG)/$$p && $(DART) pub get); done
	@for e in $(EXAMPLES); do (cd $(ROOT)/$$e && $(FLUTTER) pub get); done

.PHONY: tools
tools: ## Install the coverage tool used by the pure-Dart packages
	@$(DART) pub global activate coverage >/dev/null

# ----------------------------------------------------------------- test ---

.PHONY: test
test: test-rxget test-hooks test-annotation test-generator test-lint ## Run every test suite

.PHONY: test-rxget
test-rxget: ## Tests: rxget (incl. backward-compat suite)
	@cd $(PKG)/rxget && $(call keep_analysis_options,.) $(FLUTTER) test

.PHONY: test-hooks
test-hooks: ## Tests: hooks_rxget (against local rxget)
	@cd $(PKG)/hooks_rxget && $(FLUTTER) test

.PHONY: test-annotation
test-annotation: ## Tests: rxget_annotation
	@cd $(PKG)/rxget_annotation && $(DART) test

.PHONY: test-generator
test-generator: ## Tests: rxget_generator
	@cd $(PKG)/rxget_generator && $(DART) test

.PHONY: test-lint
test-lint: ## Tests: rxget_lint
	@cd $(PKG)/rxget_lint && $(DART) test

# ------------------------------------------------------------- coverage ---

.PHONY: coverage
coverage: coverage-rxget coverage-hooks coverage-annotation coverage-generator coverage-lint ## Tests with coverage; fail below MIN_COVERAGE (default 100)

.PHONY: coverage-rxget
coverage-rxget:
	@cd $(PKG)/rxget && $(call keep_analysis_options,.) $(FLUTTER) test --coverage
	@$(CHECK_COVERAGE) $(PKG)/rxget/coverage/lcov.info --min=$(MIN_COVERAGE) --name=rxget

.PHONY: coverage-hooks
coverage-hooks:
	@cd $(PKG)/hooks_rxget && $(FLUTTER) test --coverage
	@$(CHECK_COVERAGE) $(PKG)/hooks_rxget/coverage/lcov.info --min=$(MIN_COVERAGE) --name=hooks_rxget

# Pure-Dart packages: `dart test --coverage` writes raw JSON, format_coverage
# turns it into lcov limited to the package's lib/.
define dart_coverage
@cd $(PKG)/$(1) && rm -rf coverage && $(DART) test --coverage=coverage && \
$(DART) pub global run coverage:format_coverage --lcov --in=coverage \
--out=coverage/lcov.info --package=. --report-on=lib >/dev/null
@$(CHECK_COVERAGE) $(PKG)/$(1)/coverage/lcov.info --min=$(MIN_COVERAGE) --name=$(1)
endef

.PHONY: coverage-annotation
coverage-annotation: tools
	$(call dart_coverage,rxget_annotation)

.PHONY: coverage-generator
coverage-generator: tools
	$(call dart_coverage,rxget_generator)

.PHONY: coverage-lint
coverage-lint: tools
	$(call dart_coverage,rxget_lint)

.PHONY: coverage-html
coverage-html: coverage-rxget ## HTML report for rxget (needs lcov: brew install lcov)
	@genhtml -q $(PKG)/rxget/coverage/lcov.info -o $(PKG)/rxget/coverage/html
	@echo "open $(PKG)/rxget/coverage/html/index.html"

# ------------------------------------------------------- static checks ---

.PHONY: analyze
analyze: ## Analyzer on every package (warnings and infos fail)
	@for p in $(FLUTTER_PACKAGES); do echo "== $$p"; (cd $(PKG)/$$p && $(call keep_analysis_options,.) $(FLUTTER) analyze --no-pub); done
	@for p in $(DART_PACKAGES); do echo "== $$p"; (cd $(PKG)/$$p && $(DART) analyze --fatal-infos); done

.PHONY: format
format: ## Format all Dart code in the packages
	@$(DART) format $(addprefix $(PKG)/,$(FLUTTER_PACKAGES) $(DART_PACKAGES))

.PHONY: format-check
format-check: ## Fail if any package file is not formatted
	@$(DART) format --output=none --set-exit-if-changed $(addprefix $(PKG)/,$(FLUTTER_PACKAGES) $(DART_PACKAGES))

# ------------------------------------------------------------- examples ---

.PHONY: examples
examples: ## Regenerate example code with the local generator and analyze it
	@for e in $(EXAMPLES); do echo "== $$e"; (cd $(ROOT)/$$e && $(DART) run build_runner build && $(FLUTTER) analyze --no-pub); done

# -------------------------------------------------------------- release ---

.PHONY: publish-dry-run
publish-dry-run: ## pub publish --dry-run for every package
	@for p in rxget hooks_rxget rxget_annotation rxget_generator rxget_lint; do echo "== $$p"; (cd $(PKG)/$$p && $(DART) pub publish --dry-run) || true; done

# --------------------------------------------------------------- all-in ---

.PHONY: check
check: format-check analyze coverage examples ## Everything: format, analyze, all tests at 100% coverage, examples

.PHONY: clean
clean: ## Remove coverage output
	@rm -rf $(addsuffix /coverage,$(addprefix $(PKG)/,$(FLUTTER_PACKAGES) $(DART_PACKAGES)))
