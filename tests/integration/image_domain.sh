#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Image domain (PLAN §8.H, §8.P3 — proxy mode only): remote images in a
# fixture HTML mail stay blocked until AllowSite(example.test), then load
# through the real WebKit path for every host under that domain.
#
# No /etc/hosts, no HOSTALIASES, no URL rewriting. A local HTTP proxy that
# accepts absolute-form request lines ("GET http://cdn.example.test/… ")
# logs every request; the hermetic session points at it through
#   - the EDS built-in proxy source (system-proxy, Method=manual), and
#   - the session proxy WebKit's network process reads (org.gnome.system.proxy
#     in the keyfile backend, plus http_proxy for the libproxy/env resolver).
#
#   before AllowSite: no *.example.test request in the proxy log
#   AllowSite(example.test): IsSiteAllowed(cdn.example.test) true (suffix match)
#   reopen: log has "GET http://cdn.example.test/pixel.png…" and img.example.test
#   remote-content.db "sites" holds example.test; still allowed after restart
#
# Run: scripts/test-session tests/integration/image_domain.sh
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
i_require_session

# ---- S3 app helpers (kept inline: lib.sh belongs to S1) ----
S3_BUS=org.dxbh.EvolutionMail
S3_PATH=/org/dxbh/EvolutionMail/Bridge
S3_IFACE=org.dxbh.EvolutionMail.Bridge
S3_APP_PID=""

s3_require_app() {
  [[ -x "$I_PREFIX/bin/evolution" ]] || i_skip "Evolution not built in $I_PREFIX (milestone M2)"
  grep -q . < <(find "$I_PREFIX/lib" -name 'module-dxbh-omarchy.so' -print -quit) \
    || i_skip "module-dxbh-omarchy not built in $I_PREFIX (milestone M2)"
  [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] || i_skip "no display (skipped-no-display)"
}

# Point ctl at the prefix from inside the temp HOME.
s3_link_prefix() {
  mkdir -p "$HOME/.local/opt/dxbh-evolution-mail"
  ln -sfn "$I_PREFIX" "$HOME/.local/opt/dxbh-evolution-mail/current"
}

s3_start_app() {
  export DXBH_EVOLUTION_MAIL_DEBUG=1 DXBH_EVOLUTION_MAIL_NO_SOUND=1
  "$I_PREFIX/bin/evolution" --background >>"$HOME/evolution.log" 2>&1 &
  S3_APP_PID=$!
  local n
  for n in $(seq 1 150); do
    if grep -q "$S3_IFACE" < <(gdbus introspect --session --dest "$S3_BUS" --object-path "$S3_PATH" 2>/dev/null); then
      return 0
    fi
    kill -0 "$S3_APP_PID" 2>/dev/null || i_fail "evolution exited early (see $HOME/evolution.log)"
    sleep 0.2
  done
  i_fail "Bridge did not appear after $n tries (see $HOME/evolution.log)"
}

s3_stop_app() {
  [[ -n "$S3_APP_PID" ]] || return 0
  gdbus call --session --dest "$S3_BUS" --object-path /org/dxbh/EvolutionMail \
    --method org.freedesktop.Application.ActivateAction quit '[]' '{}' >/dev/null 2>&1 || true
  local n
  for n in $(seq 1 50); do kill -0 "$S3_APP_PID" 2>/dev/null || break; sleep 0.2; done
  kill "$S3_APP_PID" 2>/dev/null || true
  wait "$S3_APP_PID" 2>/dev/null || true
  S3_APP_PID=""
}

s3_bridge() {
  local method="$1"
  shift
  gdbus call --session --dest "$S3_BUS" --object-path "$S3_PATH" --method "$S3_IFACE.$method" "$@"
}

s3_prop() {
  gdbus call --session --dest "$S3_BUS" --object-path "$S3_PATH" \
    --method org.freedesktop.DBus.Properties.Get "$S3_IFACE" "$1" | sed -E "s/^\(<'(.*)'>,\)$/\1/"
}

# s3_wait_for TIMEOUT_S CMD... : retry until CMD succeeds.
s3_wait_for() {
  local timeout="$1" n
  shift
  for n in $(seq 1 $((timeout * 5))); do
    "$@" && return 0
    sleep 0.2
  done
  return 1
}

# "('folder://local/dxbh-test', '3')" -> sets S3_FOLDER and S3_UID
s3_parse_ss() {
  S3_FOLDER="$(sed -E "s/^\('([^']*)', '([^']*)'\)$/\1/" <<<"$1")"
  S3_UID="$(sed -E "s/^\('([^']*)', '([^']*)'\)$/\2/" <<<"$1")"
  [[ -n "$S3_FOLDER" && -n "$S3_UID" && "$S3_FOLDER" != "$1" ]] || i_fail "unexpected reply: $1"
}
# ---- end S3 app helpers ----

s3_require_app
command -v python3 >/dev/null || i_skip "python3 missing"

proxy_log="$HOME/proxy.log"
proxy_port_file="$HOME/proxy.port"
: >"$proxy_log"
python3 -I - "$proxy_log" "$proxy_port_file" <<'PY' &
import base64, http.server, socketserver, sys
log_path, port_path = sys.argv[1], sys.argv[2]
PNG = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")

class Proxy(http.server.BaseHTTPRequestHandler):
    def _log(self):
        with open(log_path, "a") as f:
            f.write(self.requestline + "\n")
    def do_GET(self):
        self._log()
        self.send_response(200)
        self.send_header("Content-Type", "image/png")
        self.send_header("Content-Length", str(len(PNG)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(PNG)
    def do_CONNECT(self):
        self._log()
        self.send_error(501)
    def log_message(self, *args):
        pass

class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True

srv = Server(("127.0.0.1", 0), Proxy)
with open(port_path, "w") as f:
    f.write(str(srv.server_address[1]))
srv.serve_forever()
PY
proxy_pid=$!
cleanup() { s3_stop_app; kill "$proxy_pid" 2>/dev/null || true; }
trap cleanup EXIT
s3_wait_for 5 test -s "$proxy_port_file" || i_fail "proxy did not start"
port="$(cat "$proxy_port_file")"
i_ok "logging proxy on 127.0.0.1:$port"

# 1. EDS built-in proxy source.
src="${XDG_CONFIG_HOME:-$HOME/.config}/evolution/sources"
mkdir -p "$src"
cat >"$src/system-proxy.source" <<SRC
[Data Source]
DisplayName=Default Proxy Settings
Enabled=true
Parent=

[Proxy]
Method=manual
IgnoreHosts=
HttpHost=127.0.0.1
HttpPort=$port
HttpsHost=127.0.0.1
HttpsPort=$port
SRC
# 2. Session proxy for WebKit's network process.
if grep -qx org.gnome.system.proxy < <(gsettings list-schemas 2>/dev/null); then
  gsettings set org.gnome.system.proxy mode manual
  gsettings set org.gnome.system.proxy ignore-hosts "[]"
  gsettings set org.gnome.system.proxy.http host 127.0.0.1
  gsettings set org.gnome.system.proxy.http port "$port"
fi
export http_proxy="http://127.0.0.1:$port" HTTP_PROXY="http://127.0.0.1:$port" no_proxy="" NO_PROXY=""
# Remote content stays blocked unless the site is allowed (upstream default).
gsettings set org.gnome.evolution.mail image-loading-policy never 2>/dev/null || true

s3_start_app

fixture="$I_REPO/tests/fixtures/eml/remote-image.eml"
selected_is() { [[ "$(s3_bridge SelectedMessage)" == "('$1', '$2')" ]]; }
open_fixture() {
  s3_parse_ss "$(s3_bridge InjectLocalMessage "$fixture")"
  s3_bridge OpenMessage "$S3_FOLDER" "$S3_UID" >/dev/null
  s3_wait_for 20 selected_is "$S3_FOLDER" "$S3_UID" || i_fail "could not open the fixture (SelectedMessage=$(s3_bridge SelectedMessage))"
}

[[ "$(s3_bridge IsSiteAllowed example.test)" == "(false,)" ]] || i_fail "example.test allowed before the test"
open_fixture
sleep 5   # give WebKit every chance to (wrongly) fetch
if grep -q 'example\.test' "$proxy_log"; then
  i_fail "remote image fetched before AllowSite: $(grep 'example\.test' "$proxy_log" | head -3)"
fi
i_ok "blocked before AllowSite (no example.test request)"

s3_bridge AllowSite example.test >/dev/null
[[ "$(s3_bridge IsSiteAllowed example.test)" == "(true,)" ]] || i_fail "IsSiteAllowed(example.test) false after AllowSite"
[[ "$(s3_bridge IsSiteAllowed cdn.example.test)" == "(true,)" ]] || i_fail "suffix match: cdn.example.test not allowed"
[[ "$(s3_bridge IsSiteAllowed example.testing.invalid)" == "(false,)" ]] || i_fail "suffix match is too loose"
i_ok "AllowSite(example.test) covers cdn.example.test"

open_fixture
fetched() { grep -Eq '^GET http://cdn\.example\.test/pixel\.png' "$proxy_log"; }
s3_wait_for 20 fetched || i_fail "no absolute-form GET http://cdn.example.test/… in $proxy_log after AllowSite"
grep -Eq '^GET http://img\.example\.test/logo\.png' "$proxy_log" || i_fail "sibling host img.example.test not fetched"
i_ok "after AllowSite: $(grep -m1 -E '^GET http://cdn\.example\.test/' "$proxy_log")"

db="${XDG_CONFIG_HOME:-$HOME/.config}/evolution/mail/remote-content.db"
python3 -I -c '
import sqlite3, sys
rows = [r[0] for r in sqlite3.connect(sys.argv[1]).execute("SELECT value FROM sites")]
assert "example.test" in rows, rows
' "$db" || i_fail "remote-content.db sites does not contain example.test"
i_ok "remote-content.db sites contains example.test"

s3_stop_app
s3_start_app
[[ "$(s3_bridge IsSiteAllowed cdn.example.test)" == "(true,)" ]] || i_fail "not allowed after restart"
i_ok "still allowed after restart"
