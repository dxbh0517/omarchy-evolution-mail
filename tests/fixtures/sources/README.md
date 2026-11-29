# EDS source fixtures

Minimal `.source` key files for hermetic account tests
(`tests/integration/accounts_smoke.sh`). Every host is under `.invalid`, no
file holds a password or token, and nothing here can send mail.

| File | What |
|---|---|
| `dxbh-test-imap.source` | IMAP mail account (`imapx`) |
| `dxbh-test-identity.source` | Identity for the IMAP account |
| `dxbh-test-smtp.source` | SMTP transport for the identity |
| `dxbh-test-google.source` | Google collection account |
| `dxbh-test-m365.source` | Microsoft 365 collection account |

The smoke test copies them into `$XDG_CONFIG_HOME/evolution/sources/` inside
`scripts/test-session` and expects the registry to list the three account
UIDs (`dxbh-test-imap`, `dxbh-test-google`, `dxbh-test-m365`).
