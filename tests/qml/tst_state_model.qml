// SPDX-License-Identifier: MIT
import QtQuick
import QtTest
import "../../plugin/StateModel.js" as SM

TestCase {
  name: "StateModel"

  function fixture(file) {
    var xhr = new XMLHttpRequest()
    xhr.open("GET", Qt.resolvedUrl("../fixtures/state/" + file), false)
    xhr.send()
    return xhr.responseText
  }

  function test_parse_unread_fixture() {
    var s = SM.parseState(fixture("unread.json"))
    verify(s.ok)
    compare(s.unreadTotal, 3)
    compare(s.accounts.length, 2)
    compare(s.recent.length, 3)
    compare(s.recent[0].folderUri, "folder://acct-work/INBOX")
    compare(s.recent[0].uid, "101")
  }

  function test_recent_is_capped_and_incomplete_rows_dropped() {
    var s = SM.parseState(fixture("too-many-recent.json"))
    compare(s.recent.length, 5)
    compare(s.recent.map(function(r) { return r.uid }).join(","), "1,2,4,5,6")
  }

  function test_bad_input_is_refused_not_half_read() {
    verify(!SM.parseState(fixture("wrong-schema.json")).ok)
    verify(!SM.parseState(fixture("truncated.json")).ok)
    verify(!SM.parseState("").ok)
    verify(!SM.parseState("null").ok)
    compare(SM.parseState("{\"schema\":1,\"unreadTotal\":-4}").unreadTotal, 0)
  }

  function test_parse_status() {
    var s = SM.parseStatus(fixture("status-rebuild.json"))
    verify(s.installed)
    verify(s.rebuildAvailable)
    compare(s.state, "stopped")
    compare(SM.parseStatus("nope"), null)
    compare(SM.parseStatus("{}"), null)
  }

  function test_derive_states() {
    var unread = SM.parseState(fixture("unread.json"))
    var idle = SM.parseState(fixture("idle.json"))
    var stopped = SM.parseState(fixture("stopped.json"))
    var installed = SM.parseStatus(fixture("status-installed.json"))
    var setup = SM.parseStatus(fixture("status-setup.json"))
    compare(SM.deriveInstallState({}), "setup")
    compare(SM.deriveInstallState({ status: setup, statusRc: 0 }), "setup")
    compare(SM.deriveInstallState({ status: installed, statusRc: 0, state: unread }), "unread")
    compare(SM.deriveInstallState({ status: installed, statusRc: 0, state: idle }), "idle")
    compare(SM.deriveInstallState({ status: installed, statusRc: 0, state: stopped }), "stopped")
    compare(SM.deriveInstallState({ status: installed, statusRc: 0, building: true }), "building")
    compare(SM.deriveInstallState({ status: setup, bootstrapRc: 3 }), "error")
    compare(SM.deriveInstallState({ status: installed, bootstrapRc: 0, state: idle }), "idle")
    compare(SM.deriveInstallState({ status: installed, bootstrapRc: 7, state: idle }), "idle", "7 = UI tests skipped, not a failure")
    compare(SM.deriveInstallState({ statusRc: 4, ctlAvailable: true }), "error")
    compare(SM.deriveInstallState({ statusRc: 127, ctlAvailable: false }), "setup")
    compare(SM.deriveInstallState({ interrupted: true }), "error")
    // No status yet (first second after login): state.json alone is enough.
    compare(SM.deriveInstallState({ state: unread }), "unread")
  }

  function test_error_info_has_one_action_per_code() {
    compare(SM.errorInfo(2).action, "deps")
    compare(SM.errorInfo(3).action, "bootstrap")
    compare(SM.errorInfo(4).actionLabel, "Rebuild")
    compare(SM.errorInfo(5).action, "unmask")
    compare(SM.errorInfo(6).action, "doctor")
    compare(SM.errorInfo(42).action, "doctor")
    compare(SM.errorInfo(0, true).action, "bootstrap")
    for (var c = 1; c < 8; c++) verify(SM.errorInfo(c).message.length > 0)
  }

  function test_build_progress() {
    var p = SM.parseBuildProgress(fixture("bootstrap-building.log"))
    compare(p.step, "build evolution-data-server")
    compare(p.done, 240)
    compare(p.total, 480)
    fuzzyCompare(p.fraction, 0.5, 0.0001)
    var q = SM.parseBuildProgress("==> fetch\n")
    compare(q.step, "fetch")
    compare(q.fraction, -1)
    compare(SM.parseBuildProgress("").step, "")
  }

  function test_gvariant_round_trip() {
    compare(SM.parseGVariant("'auto'"), "auto")
    compare(SM.parseGVariant("true"), true)
    compare(SM.parseGVariant("false"), false)
    compare(SM.parseGVariant("42"), 42)
    compare(SM.parseGVariant("'it\\'s'"), "it's")
    compare(SM.gvariantFor("it's"), "'it\\'s'")
    compare(SM.gvariantFor(true), "true")
    compare(SM.gvariantFor("#aabbcc"), "'#aabbcc'")
    compare(SM.parseGVariant(SM.gvariantFor("a\\b'c")), "a\\b'c")
  }

  function test_prefs_list_and_monitor() {
    var p = SM.parsePrefsList(fixture("prefs-list.txt"))
    compare(p.theme, "auto")
    compare(p["keep-running"], true)
    compare(p["omarchy-mono-font"], "Old Mono")
    compare(Object.keys(p).length, 13)
    var m = SM.parseMonitorLine("theme: 'graphite'")
    compare(m.key, "theme")
    compare(m.value, "graphite")
    compare(SM.parseMonitorLine("garbage"), null)
    compare(SM.parseMonitorLine("color-scheme: 'prefer-dark'").value, "prefer-dark")
  }

  function test_mirror_only_real_changes_after_load() {
    verify(!SM.shouldMirror(false, {}, "omarchy-accent", "#112233"), "not before prefs load")
    verify(!SM.shouldMirror(true, { "omarchy-accent": "#112233" }, "omarchy-accent", "#112233"))
    verify(SM.shouldMirror(true, { "omarchy-accent": "#000000" }, "omarchy-accent", "#112233"))
    verify(!SM.shouldMirror(true, {}, "omarchy-color-scheme", ""), "empty values never overwrite")
  }

  function test_resolve_theme() {
    compare(SM.resolveTheme("auto", "prefer-dark"), "nightfall")
    compare(SM.resolveTheme("auto", "default"), "daylight")
    compare(SM.resolveTheme(undefined, "prefer-light"), "daylight")
    compare(SM.resolveTheme("graphite", "prefer-light"), "graphite")
    compare(SM.resolveTheme("bogus", "prefer-dark"), "nightfall")
  }
}
