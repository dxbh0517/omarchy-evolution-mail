# make/s5.mk — owned by slice S5 (bar plugin).
# S0's Makefile includes this file; recipes use double-colon rules.

S5_OMARCHY_SHELL ?= $(or $(OMARCHY_PATH),/usr/share/omarchy)/shell
S5_QML       := $(wildcard $(REPO)/plugin/*.qml)
S5_JS        := $(wildcard $(REPO)/plugin/*.js)
S5_THEME_DIR := $(REPO)/data/themes
# qmllint needs the shell under the import name `qs` (Quickshell maps the
# shell root to qs.*); a symlink in the cache provides it.
S5_LINT_DIR  := $(or $(XDG_CACHE_HOME),$(HOME)/.cache)/dxbh-evolution-mail/qmllint

.PHONY: lint-s5 qmllint-s5 theme-previews-s5

# Remaining warnings are dynamic QtObject members (Style.font.*, Loader
# items) that cannot resolve statically; qmllint fails only on errors.
qmllint-s5:
	@echo "==> qmllint plugin/"
	@mkdir -p "$(S5_LINT_DIR)"
	@test -L "$(S5_LINT_DIR)/qs" || ln -s "$(S5_OMARCHY_SHELL)" "$(S5_LINT_DIR)/qs"
	@qmllint -I "$(S5_LINT_DIR)" -I "$(S5_OMARCHY_SHELL)" $(S5_QML) $(S5_JS) 2>&1 \
	  | grep -E '^(Error|Warning)' | grep -vE 'not found on type "QObject"|QQuickLoader::item' || true
	@qmllint -I "$(S5_LINT_DIR)" -I "$(S5_OMARCHY_SHELL)" $(S5_QML) $(S5_JS) >/dev/null 2>&1
	@bash -n "$(REPO)/plugin/bootstrap-run.sh"

theme-previews-s5:
	@if [ -d "$(S5_THEME_DIR)" ]; then \
	  echo "==> theme previews match data/themes"; \
	  python3 -I "$(REPO)/tests/qml/check_theme_previews.py" "$(REPO)/plugin/Format.js" "$(S5_THEME_DIR)"; \
	else echo "==> theme previews: data/themes not present (S4 not merged); skipped"; fi

lint-s5: qmllint-s5 theme-previews-s5

lint:: lint-s5

test-qml::
	QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=$${QT_QPA_PLATFORM:-offscreen} \
	  qmltestrunner -import "$(REPO)/tests/qml/imports" -input "$(REPO)/tests/qml"
