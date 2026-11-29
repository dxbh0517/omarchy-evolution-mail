# make/s2.mk — owned by slice S2.
# S0's Makefile includes this file; S2 appends its targets here.
#
# patches-check: every patches/<component>/series applies, in order, to the
# sha256-verified pristine tarball pinned in upstream/lock.json (downloaded
# into ~/.cache/dxbh-evolution-mail/src/ on first use; set
# DXBH_EVOLUTION_MAIL_OFFLINE=1 to forbid downloads). See docs/PATCHES.md.

patches-check::
	"$(REPO)/scripts/dev/patches-check"

lint::
	@if command -v shellcheck >/dev/null 2>&1; then \
		shellcheck -x "$(REPO)"/scripts/dev/patches-*; \
	else \
		echo "shellcheck not installed; skipping scripts/dev/patches-*"; \
	fi
