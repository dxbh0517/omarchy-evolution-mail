# SPDX-License-Identifier: MIT
#
# Top-level Makefile, owned by slice S0. Other slices never edit this file:
# they add recipes to the double-colon targets below from their own
# make/sN.mk include (e.g. `test-shell:: ; tests/shell/run`).

SHELL      := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
REPO       := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
QT_BIN     ?= /usr/lib/qt6/bin
export PATH := $(QT_BIN):$(PATH)

.DEFAULT_GOAL := help

.PHONY: help validate lint test test-qml test-shell test-css patches-check build ctest

help:
	@echo "Targets: validate lint test test-qml test-shell test-css patches-check build ctest"

# Omarchy manifest + plugin folder schema check.
validate::
	omarchy plugin validate "$(REPO)"
	python3 -c 'import json,sys; json.load(open("$(REPO)/upstream/lock.json"))'

# Static checks. Slices append qmllint / shellcheck recipes.
lint:: validate

# Every suite, fail fast, in the order scripts/test defines.
test::
	"$(REPO)/scripts/test"

test-qml::
test-shell::
test-css::
patches-check::
build::
ctest::

-include $(sort $(wildcard $(REPO)/make/*.mk))
