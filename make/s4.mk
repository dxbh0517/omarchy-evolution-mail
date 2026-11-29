# make/s4.mk — owned by slice S4 (themes & icons).
# S0's Makefile includes this file; S4 appends its targets here.

test-css::
	python3 -I "$(REPO)/tests/css/run" "$(REPO)/data/themes"

lint::
	python3 -I "$(REPO)/tests/css/run" "$(REPO)/data/themes" >/dev/null
