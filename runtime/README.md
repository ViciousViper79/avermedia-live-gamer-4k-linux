# AVerMedia Runtime Snapshot

Stand: 2026-04-15

Dies ist der Repo-Snapshot der aktuell verwendeten User-Space-Helfer fuer den
AVerMedia-/OBS-Pfad auf `UBERMACHT`.

Enthalten:

- `avermedia-recover`
- `avermedia-watchdog`
- `avermedia-watchdog.service`
- `avermedia-source-settings.json`

Ursprungsorte auf dem Host:

- `/home/viciousviper79/.local/bin/avermedia-recover`
- `/home/viciousviper79/.local/bin/avermedia-watchdog`
- `/home/viciousviper79/.config/systemd/user/avermedia-watchdog.service`

Wichtiger Laufzeitstand:

- OBS nutzt direkten `v4l2_input`-Capture fuer `AverMedia`
- der fruehere Relay-/UDP-Pfad bleibt absichtlich aus, weil die Latenz fuer
  Streaming zu hoch war
- der Watchdog erkennt jetzt zusaetzlich auch die kurzen fatalen OBS-V4L2-
  Fehlerpfade wie `failed to enqueue/dequeue buffer` und `Stopped capture
  after 0/1 frames`
- der Recover-Helper kann erst ein OBS-Reopen versuchen und danach bei Bedarf
  bis zum Controller-Reset eskalieren

Praxis:

- mit dem aktuellen Testkernel `6.17.13-avermedia25` kam die AVerMedia-Quelle
  bei wiederholten lokalen OBS-Neustarts sofort wieder hoch
- der Watchdog bleibt trotzdem Teil des Projekts, weil er fuer laengere
  Live-Tests weiterhin die sinnvolle Rueckfallebene ist
