# Issue #13 — bootstrap fails: glib-mkenums not found

Branch: `fix/13-glib2-devel-dep-check`

## Cause

`lib/build.sh` `DX_DEPS_TABLE` checks only `bin glib-compile-schemas glib2`.
On Arch, `glib-mkenums`, `gdbus-codegen` and `glib-genmarshal` ship in
`glib2-devel`, so `deps`/`doctor` report nothing missing and the EDS CMake
configure step fails on `Cannot find glib-mkenums`.

## Plan

1. Add three `bin` rows to `DX_DEPS_TABLE` in `lib/build.sh`, all mapped to
   the `glib2-devel` package, component `base`:
   - `bin glib-mkenums glib2-devel base -`
   - `bin gdbus-codegen glib2-devel base -`
   - `bin glib-genmarshal glib2-devel base -`
   (`gdbus-codegen` also lives in glib2-devel on Arch and EDS needs it.)
2. Add `glib2-devel` to the README dependency list (the paragraph that names
   `glib2`).
3. Verify: `tests/shell/test_deps*`-style check — run
   `evolution-mail-ctl deps` / `dx_missing_packages` with glib2-devel removed
   from PATH so the row is reported missing (use a stubbed PATH or a unit in
   `tests/shell/`); rerun the shell test suite `tests/shell/run`.

## Risk

Low. One table addition and a README line; the scan dedupes packages so
`omarchy pkg add glib2-devel` happens once.