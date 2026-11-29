# make/s6.mk — owned by slice S6 (CI & docs).
# S0's Makefile includes this file. These targets are what
# .github/workflows/ci.yml runs; each also works on a dev machine.

S6_MODULE_DIR := $(REPO)/modules/dxbh-omarchy
S6_BUILD_DIR  := $(or $(XDG_CACHE_HOME),$(HOME)/.cache)/dxbh-evolution-mail/ci/dxbh-omarchy

.PHONY: ci ci-validate qmllint-ci shellcheck-ci submodule-check module-compile

# `omarchy plugin validate` when Omarchy is installed; otherwise the offline
# stand-in, which checks the same rules (no Omarchy in a CI container).
ci-validate:
	@if command -v omarchy >/dev/null 2>&1; then \
	  echo "==> omarchy plugin validate"; omarchy plugin validate "$(REPO)"; \
	else echo "==> omarchy not installed; using the offline manifest check"; fi
	python3 -I "$(REPO)/.github/scripts/validate-manifest.py" "$(REPO)"

# qmllint against the test stubs (tests/qml/imports) instead of the real
# shell, so it runs without Omarchy. Fails only on errors, like qmllint-s5.
# The theme-preview drift check is part of the same gate.
qmllint-ci:
	@echo "==> qmllint plugin/ (stub imports)"
	qmllint -I "$(REPO)/tests/qml/imports" $(wildcard $(REPO)/plugin/*.qml) $(wildcard $(REPO)/plugin/*.js) >/dev/null
	bash -n "$(REPO)/plugin/bootstrap-run.sh"
	python3 -I "$(REPO)/tests/qml/check_theme_previews.py" "$(REPO)/plugin/Format.js" "$(REPO)/data/themes"

# Like S1's `shellcheck`, but a missing shellcheck is a failure, not a skip.
shellcheck-ci:
	@test -n "$(S1_SHELLCHECK)" || { echo "shellcheck-ci: no shellcheck and no uvx" >&2; exit 1; }
	@$(MAKE) --no-print-directory -f "$(REPO)/Makefile" shellcheck

# The dev-only upstream/evolution submodule must sit at lock.json's commit.
# Skipped while the gitlink is not committed.
submodule-check:
	@want="$$(python3 -c 'import json; print(json.load(open("$(REPO)/upstream/lock.json"))["components"]["evolution"]["git_commit"])')"; \
	have="$$(git -C "$(REPO)" ls-tree HEAD upstream/evolution 2>/dev/null | awk '$$2=="commit"{print $$3}')"; \
	if [ -z "$$have" ]; then echo "==> submodule upstream/evolution not committed; skipped"; \
	elif [ "$$have" = "$$want" ]; then echo "ok   upstream/evolution at $$want"; \
	else echo "FAIL upstream/evolution is $$have, lock.json wants $$want" >&2; exit 1; fi

# Best effort: compiles the out-of-tree module against whatever
# evolution-shell/evolution-mail .pc files are on PKG_CONFIG_PATH. CI uses
# Arch's packaged Evolution, which may be a point release behind the lock.
module-compile:
	@if [ ! -f "$(S6_MODULE_DIR)/CMakeLists.txt" ]; then \
	  echo "==> modules/dxbh-omarchy not present; skipped"; exit 0; fi; \
	cmake -S "$(S6_MODULE_DIR)" -B "$(S6_BUILD_DIR)" -G Ninja && \
	cmake --build "$(S6_BUILD_DIR)"

# Everything CI gates on, in CI order (module-compile is advisory).
ci: ci-validate qmllint-ci shellcheck-ci test-css test-shell test-qml submodule-check patches-check
