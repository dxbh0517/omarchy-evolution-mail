# D-Bus interface fixtures (PLAN §8.N)

`tests/integration/eds_dbus_compat.sh --record` writes
`Sources-<version>.ifaces` here: the sorted interface names (plus method
names) the EDS source registry from our prefix exports on
`org.gnome.evolution.dataserver.Sources5` at
`/org/gnome/evolution/dataserver/SourceManager`.

Not recorded yet: EDS 3.62.2 has not been built on this machine (S1
milestone M1). A missing fixture makes `eds_dbus_compat.sh` fail, which
blocks M2 by design. Record it once, review the diff, and commit it.
