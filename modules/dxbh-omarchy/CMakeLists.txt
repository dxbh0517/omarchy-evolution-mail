# SPDX-License-Identifier: LGPL-2.1-or-later
#
# dxbh-omarchy: out-of-tree Evolution module for Evolution Mail on Omarchy.
#
#   core/    policy and D-Bus logic on GLib/GIO/GTK/libsoup/libcanberra only;
#            always built, covered by tests/ (GTest, ctest)
#   module/  the Evolution glue (EExtension on EShell / EShellWindow); built
#            when evolution-shell-3.0 and evolution-mail-3.0 are found, i.e.
#            against the private prefix (PKG_CONFIG_PATH from lib/build.sh)
#   tools/   dxbh-evolution-mail-guard (coexistence check for wrappers)
#
# Data installed with the module: data/themes/*.css, the GSettings schema and
# 90_dxbh.gschema.override (lib/build.sh runs glib-compile-schemas afterwards).

cmake_minimum_required(VERSION 3.16)
project(dxbh-omarchy VERSION 0.1.0 LANGUAGES C)

include(GNUInstallDirs)
find_package(PkgConfig REQUIRED)

option(DX_BUILD_TESTS "Build the GTest suite" ON)
option(DX_REQUIRE_EVOLUTION "Fail when the Evolution development files are missing" OFF)

get_filename_component(DX_REPO_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
set(DX_DATA_SRC "${DX_REPO_ROOT}/data")
set(DX_THEMES_INSTALL_DIR "${CMAKE_INSTALL_FULL_DATADIR}/dxbh-evolution-mail/themes")
set(DX_SCHEMAS_INSTALL_DIR "${CMAKE_INSTALL_FULL_DATADIR}/glib-2.0/schemas")
set(DX_UPSTREAM_VERSION "3.62.2" CACHE STRING "Evolution version the module targets")

pkg_check_modules(DX_CORE REQUIRED IMPORTED_TARGET
	glib-2.0>=2.66 gio-2.0 gtk+-3.0>=3.24 libsoup-3.0 libcanberra-gtk3)
pkg_check_modules(DX_EVO IMPORTED_TARGET
	evolution-shell-3.0 evolution-mail-3.0 libemail-engine camel-1.2 libedataserver-1.2)

# Our patched Evolution (the build this plugin makes) adds API the module uses
# (patch 0008) and cells the cell tests exercise (0014, 0015). A stock
# Evolution, as in CI, still compiles the module, without those parts.
set(DX_EVO_PATCHED OFF)
if(DX_EVO_FOUND)
	find_file(DX_EVO_REMOTE_CONTENT_H mail/e-mail-remote-content.h
		PATHS ${DX_EVO_INCLUDE_DIRS} NO_DEFAULT_PATH)
	if(DX_EVO_REMOTE_CONTENT_H)
		file(READ "${DX_EVO_REMOTE_CONTENT_H}" _dx_rc_h)
		string(FIND "${_dx_rc_h}" "e_mail_remote_content_set_domain_func" _dx_pos)
		if(NOT _dx_pos EQUAL -1)
			set(DX_EVO_PATCHED ON)
		endif()
	endif()
	message(STATUS "dxbh-omarchy: patched Evolution headers: ${DX_EVO_PATCHED}")
endif()

set(DX_WARN -Wall -Wextra -Wno-unused-parameter -Wno-missing-field-initializers
	-Werror=implicit-function-declaration -Werror=incompatible-pointer-types)

# ---- core ----------------------------------------------------------------
add_library(dxbh-omarchy-core STATIC
	core/dx-bridge.c
	core/dx-contrast.c
	core/dx-domain.c
	core/dx-forwarder.c
	core/dx-guard.c
	core/dx-notify.c
	core/dx-open-message.c
	core/dx-prefs-page.c
	core/dx-state.c
	core/dx-theme.c
)
set_target_properties(dxbh-omarchy-core PROPERTIES POSITION_INDEPENDENT_CODE ON C_STANDARD 11)
target_include_directories(dxbh-omarchy-core PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/core")
target_compile_definitions(dxbh-omarchy-core PUBLIC
	GETTEXT_PACKAGE="evolution"
	DX_MODULE_VERSION="${PROJECT_VERSION}"
	DX_UPSTREAM_VERSION="${DX_UPSTREAM_VERSION}"
	DX_THEMES_DIR="${DX_THEMES_INSTALL_DIR}"
	G_LOG_DOMAIN="dxbh-omarchy")
target_compile_options(dxbh-omarchy-core PRIVATE ${DX_WARN})
target_link_libraries(dxbh-omarchy-core PUBLIC PkgConfig::DX_CORE m)

# ---- tools ---------------------------------------------------------------
add_executable(dxbh-evolution-mail-guard tools/dxbh-evolution-mail-guard.c)
target_compile_options(dxbh-evolution-mail-guard PRIVATE ${DX_WARN})
target_link_libraries(dxbh-evolution-mail-guard PRIVATE dxbh-omarchy-core)
install(TARGETS dxbh-evolution-mail-guard
	RUNTIME DESTINATION "${CMAKE_INSTALL_LIBEXECDIR}/dxbh-evolution-mail")

# ---- data ----------------------------------------------------------------
install(FILES
	"${DX_DATA_SRC}/themes/base.css"
	"${DX_DATA_SRC}/themes/daylight.css"
	"${DX_DATA_SRC}/themes/nightfall.css"
	"${DX_DATA_SRC}/themes/harbor.css"
	"${DX_DATA_SRC}/themes/ink-bone.css"
	"${DX_DATA_SRC}/themes/signal.css"
	DESTINATION "${DX_THEMES_INSTALL_DIR}")
install(FILES
	"${DX_DATA_SRC}/schemas/org.dxbh.EvolutionMail.gschema.xml"
	"${DX_DATA_SRC}/schemas/90_dxbh.gschema.override"
	DESTINATION "${DX_SCHEMAS_INSTALL_DIR}")

# ---- Evolution module ----------------------------------------------------
if(DX_EVO_FOUND)
	pkg_get_variable(DX_EVO_MODULEDIR evolution-shell-3.0 moduledir)
	if(NOT DX_EVO_MODULEDIR)
		set(DX_EVO_MODULEDIR "${CMAKE_INSTALL_FULL_LIBDIR}/evolution/modules")
	endif()
	add_library(module-dxbh-omarchy MODULE
		module/evolution-module-dxbh-omarchy.c
		module/dx-shell-extension.c
		module/dx-shell-window-extension.c
		module/dx-evo.c
	)
	set_target_properties(module-dxbh-omarchy PROPERTIES PREFIX "" C_STANDARD 11)
	target_compile_options(module-dxbh-omarchy PRIVATE ${DX_WARN})
	target_link_libraries(module-dxbh-omarchy PRIVATE dxbh-omarchy-core PkgConfig::DX_EVO)
	if(DX_EVO_PATCHED)
		target_compile_definitions(module-dxbh-omarchy PRIVATE DX_HAVE_DOMAIN_FUNC=1)
	endif()
	install(TARGETS module-dxbh-omarchy LIBRARY DESTINATION "${DX_EVO_MODULEDIR}")
	message(STATUS "dxbh-omarchy: building the Evolution module into ${DX_EVO_MODULEDIR}")
elseif(DX_REQUIRE_EVOLUTION)
	message(FATAL_ERROR "dxbh-omarchy: evolution-shell-3.0 / evolution-mail-3.0 not found; "
		"build EDS and Evolution into the prefix first (evolution-mail-ctl build)")
else()
	message(WARNING "dxbh-omarchy: Evolution development files not found; "
		"building core, tools and tests only (module skipped)")
endif()

# ---- tests ---------------------------------------------------------------
if(DX_BUILD_TESTS)
	enable_testing()
	find_program(DX_GLIB_COMPILE_SCHEMAS glib-compile-schemas REQUIRED)
	set(DX_TEST_SCHEMA_DIR "${CMAKE_CURRENT_BINARY_DIR}/test-schemas")
	add_custom_command(
		OUTPUT "${DX_TEST_SCHEMA_DIR}/gschemas.compiled"
		COMMAND ${CMAKE_COMMAND} -E make_directory "${DX_TEST_SCHEMA_DIR}"
		COMMAND ${CMAKE_COMMAND} -E copy "${DX_DATA_SRC}/schemas/org.dxbh.EvolutionMail.gschema.xml" "${DX_TEST_SCHEMA_DIR}/"
		COMMAND ${DX_GLIB_COMPILE_SCHEMAS} --strict "${DX_TEST_SCHEMA_DIR}"
		DEPENDS "${DX_DATA_SRC}/schemas/org.dxbh.EvolutionMail.gschema.xml"
		COMMENT "Compiling the test GSettings schema")
	add_custom_target(dx-test-schemas ALL DEPENDS "${DX_TEST_SCHEMA_DIR}/gschemas.compiled")

	set(DX_TESTS contrast theme domain state open-message notify guard forwarder bridge prefs-page)
	foreach(t IN LISTS DX_TESTS)
		add_executable(test-${t} tests/test-${t}.c tests/dx-test-util.c)
		target_compile_options(test-${t} PRIVATE ${DX_WARN})
		target_link_libraries(test-${t} PRIVATE dxbh-omarchy-core)
		add_dependencies(test-${t} dx-test-schemas)
		add_test(NAME ${t} COMMAND test-${t})
		set_tests_properties(${t} PROPERTIES
			TIMEOUT 60
			SKIP_RETURN_CODE 77
			ENVIRONMENT "GSETTINGS_SCHEMA_DIR=${DX_TEST_SCHEMA_DIR};GSETTINGS_BACKEND=memory;DXBH_EVOLUTION_MAIL_THEMES_DIR=${DX_DATA_SRC}/themes;DX_TEST_FIXTURES=${DX_REPO_ROOT}/tests/fixtures;DXBH_EVOLUTION_MAIL_NO_SOUND=1;NO_AT_BRIDGE=1;GIO_USE_VFS=local")
	endforeach()

	# Cells added to e-util by our Evolution patches (0014, 0015).
	if(DX_EVO_FOUND AND DX_EVO_PATCHED)
		add_executable(test-evo-cells tests/test-evo-cells.c)
		target_compile_options(test-evo-cells PRIVATE ${DX_WARN})
		target_link_libraries(test-evo-cells PRIVATE PkgConfig::DX_EVO)
		add_test(NAME evo-cells COMMAND test-evo-cells)
		# Evolution's libraries carry a RUNPATH to lib/evolution only; the
		# launcher adds the prefix lib/ for their EDS dependencies, so do the same.
		pkg_get_variable(DX_EVO_LIBDIR evolution-shell-3.0 libdir)
		set_tests_properties(evo-cells PROPERTIES TIMEOUT 60
			ENVIRONMENT "NO_AT_BRIDGE=1;LD_LIBRARY_PATH=${DX_EVO_LIBDIR}")
	endif()
endif()
