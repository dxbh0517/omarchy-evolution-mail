# make/s3.mk — owned by slice S3 (module + schema).
# S0's Makefile includes this file; recipes use double-colon rules.
#
#   make module-check        configure + build modules/dxbh-omarchy into
#                            build/dxbh-omarchy and run its GTests (ctest).
#                            Without Evolution dev files only core, tools and
#                            tests build (the module itself is skipped).
#   make schemas-check       glib-compile-schemas --strict on our schema
#   make test-integration-s3 the five S3 integration tests in scripts/test-session
#                            (each SKIPs until the patched stack is in the prefix)

S3_MODULE_SRC := $(REPO)/modules/dxbh-omarchy
S3_MODULE_BUILD ?= $(REPO)/build/dxbh-omarchy
S3_SCHEMA_BUILD ?= $(REPO)/build/schemas-check
S3_PREFIX ?= $(HOME)/.local/opt/dxbh-evolution-mail/current
S3_INTEGRATION := theme_switch image_domain open_message contacts_open myday_local_cal

.PHONY: module-check schemas-check test-integration-s3

schemas-check:
	@mkdir -p "$(S3_SCHEMA_BUILD)"
	@cp "$(REPO)/data/schemas/org.dxbh.EvolutionMail.gschema.xml" "$(S3_SCHEMA_BUILD)/"
	@glib-compile-schemas --strict "$(S3_SCHEMA_BUILD)"
	@echo "==> schemas-check: org.dxbh.EvolutionMail compiles (strict)"

module-check:
	@if [ -d "$(S3_PREFIX)/lib/pkgconfig" ]; then \
	  export PKG_CONFIG_PATH="$(S3_PREFIX)/lib/pkgconfig:$(S3_PREFIX)/share/pkgconfig$${PKG_CONFIG_PATH:+:$$PKG_CONFIG_PATH}"; \
	fi; \
	cmake -S "$(S3_MODULE_SRC)" -B "$(S3_MODULE_BUILD)" -G Ninja -DCMAKE_BUILD_TYPE=Debug \
	  -DCMAKE_INSTALL_PREFIX="$(S3_MODULE_BUILD)/install" >/dev/null && \
	ninja -C "$(S3_MODULE_BUILD)" && \
	ctest --test-dir "$(S3_MODULE_BUILD)" --output-on-failure

test-integration-s3:
	@for t in $(S3_INTEGRATION); do \
	  echo "==> $$t"; \
	  "$(REPO)/scripts/test-session" "$(REPO)/tests/integration/$$t.sh" || exit 1; \
	done

lint:: schemas-check
test:: module-check
