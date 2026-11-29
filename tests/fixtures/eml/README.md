# Synthetic mail fixtures

Synthetic messages only: every address is `@example.invalid`, every remote
host is under `example.test` (RFC 2606 / 6761), so nothing here can reach a
real mailbox or server. CRLF line endings, as on the wire.

| File | Used by |
|---|---|
| `new-1.eml` | `scripts/dev/simulate-new-mail`, `tests/integration/open_message.sh`, Bridge GTest |
| `new-2.eml` | non-ASCII (RFC 2047) subject in notifications and `state.json` |
| `remote-image.eml` | `tests/integration/image_domain.sh`: two `http://*.example.test/` images, blocked until `AllowSite(example.test)` |
