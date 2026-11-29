# make/s1.mk — owned by slice S1 (bootstrap & lifecycle).
# S0's Makefile includes this file; recipes use double-colon rules.

S1_CTL        := $(REPO)/bin/evolution-mail-ctl
S1_SH_FILES   := $(REPO)/bin/evolution-mail-ctl $(wildcard $(REPO)/lib/*.sh) \
                 $(REPO)/scripts/test $(REPO)/scripts/test-session \
                 $(wildcard $(REPO)/scripts/dev/*) \
                 $(REPO)/tests/shell/run $(wildcard $(REPO)/tests/shell/*.sh) \
                 $(wildcard $(REPO)/tests/integration/*.sh)

# shellcheck is a dev dependency (not packaged on this machine yet). Fall
# back to the shellcheck-py wheel through uvx, else skip with a note.
S1_SHELLCHECK := $(shell command -v shellcheck 2>/dev/null || { command -v uvx >/dev/null 2>&1 && echo "uvx --from shellcheck-py shellcheck"; })

.PHONY: shellcheck doctor doctor-json

shellcheck:
	@if [ -n "$(S1_SHELLCHECK)" ]; then \
	  echo "==> shellcheck ($(S1_SHELLCHECK))"; \
	  $(S1_SHELLCHECK) -x -P SCRIPTDIR $(S1_SH_FILES); \
	else \
	  echo "==> shellcheck: not installed (omarchy pkg add shellcheck); skipped"; \
	fi

lint:: shellcheck

test-shell::
	bash "$(REPO)/tests/shell/run"

patches-check::
	"$(S1_CTL)" patches-check

build::
	"$(S1_CTL)" build

ctest::
	@for d in evolution-data-server evolution dxbh-omarchy; do \
	  b="$${XDG_CACHE_HOME:-$$HOME/.cache}/dxbh-evolution-mail/build/$$d"; \
	  if [ -d "$$b" ]; then ctest --test-dir "$$b" --output-on-failure || exit 1; \
	  else echo "ctest: $$d not built; skipped"; fi; \
	done

# Dry diagnostics: never install, never unmask. They exit 0 so `make` can
# print the report on a machine that still needs packages; doctor's own
# exit code is in the JSON as .exitCode.
doctor:
	-"$(S1_CTL)" doctor

doctor-json:
	@"$(S1_CTL)" doctor --json || true
