# AVerMedia / OBS Investigation Notes

Snapshot date: 2026-04-12

Note:

- This file is an early raw snapshot from the first intense debugging phase.
- The current project overview lives in `../README.md`.
- The latest kernel follow-up note lives in `../kernel/notes/research-2026-04-14.md`.
- Much of the detailed content below is still written in German because it was
  captured live during the original investigation.

## Snapshot spaet am Abend

- Aktueller Testkernel:
  - `6.8.12-avermedia1`
- OBS ist wieder auf direktem `v4l2_input` fuer `AverMedia`
- der fruehere UDP-/Relay-Weg ist bewusst aus, weil die Latenz fuer Streaming zu hoch war
- Watchdog ist derzeit aktiviert und laeuft als User-Service
- der Watchdog erkennt jetzt zwei Fehlerbilder:
  - schneller Freeze-Burst
  - langsamer schwarzer Start nach OBS-Neustart
- der Recover-Helper erzwingt inzwischen ein echtes OBS-Reopen:
  - `AverMedia`-Scene-Items kurz deaktivieren
  - Device per `v4l2-ctl` auf `3440x1440 MJPG 60` vorwaermen
  - Settings in OBS neu setzen
  - Scene-Items wieder aktivieren
- Der Neustartpfad ist damit nicht schoen, aber praktisch brauchbar:
  - Bild kann erst einige Sekunden nach OBS-Start erscheinen
  - wenn es da ist, bleibt der Pfad bislang stabil

Runtime-Snapshot im Repo:

- `../runtime/`

## Kurzfassung

- Problem war kein OBS-Szenenfehler, sondern sehr wahrscheinlich ein Kernel-/Treiberproblem auf dem Capture-Pfad.
- Die AVerMedia ist physisch PCIe, erscheint unter Linux aber als interner USB/UVC-Device-Pfad hinter einem ASMedia-xHCI-Controller.
- Auf Kernel `6.17.0-20-generic` traten wiederholt harte `xhci`- und `uvcvideo`-Fehler auf, die zu Freezes in OBS fuehrten.
- Auf Kernel `6.8.0-107-generic` war der Pfad zunaechst sauberer, der Freeze liess sich spaeter aber trotzdem wieder reproduzieren.
- Beim Linux-Quellsystem war ein separater False-Negative im Recovery vorhanden:
  - der allererste Frame nach einem Reset kann schwarz sein, obwohl wenige Frames spaeter wieder echtes Bild anliegt
  - eine Pruefung nur auf "veraendern sich Hashes?" ist unzuverlaessig, weil ein statischer Desktop gesund sein kann
- Wichtige Beobachtung:
  - Wenn ein Direkt-Tool wie `v4l2-ctl` unmittelbar nach dem Reset als erster Consumer oeffnet, kann der naechste Oeffner haengen
  - fuer den OBS-Recover-Pfad sollte deshalb OBS selbst der erste echte Consumer nach dem Settling sein

## Hardware / Topologie

- PCIe-Controller: `0000:05:00.0`
- Controller-Typ: `ASMedia ASM2142/ASM3142 USB 3.1 Host Controller`
- Haupt-Capture-Device: `07ca:0575`
- RGB/HID-Sidecar: `07ca:e575`
- OBS Videoquelle: `AverMedia`
- OBS Audioquelle: `AverMedia Audio`
- Linux sieht `/dev/video0` als:
  - `ID_BUS=usb`
  - `Bus info: usb-0000:05:00.0-1`
  - Treiber `uvcvideo`

## Symptome auf 6.17

Wiederkehrende Kernel-Fehler:

- `xhci_hcd 0000:05:00.0: Event dma ... not part of TD`
- `xhci_hcd 0000:05:00.0: WARN Set TR Deq Ptr cmd failed due to incorrect slot or ep state`
- `uvcvideo ... Failed to resubmit video URB`

OBS-Fehlerbild:

- `v4l2-input: /dev/video0: select timed out`
- danach eingefrorenes Bild in OBS
- Audio fiel teils parallel aus oder musste neu gebunden werden

## Bisherige Massnahmen

### 1. OBS / PipeWire entstoert

- WirePlumber-Override erstellt:
  - `/home/viciousviper79/.config/wireplumber/main.lua.d/90-disable-avermedia-video.lua`
- Ziel:
  - PipeWire/WirePlumber sollen die AVerMedia-Video-Node nicht fuer Video beanspruchen
  - `libcamera_monitor` deaktivieren

### 2. Recovery-Helper erstellt

- Script:
  - `/home/viciousviper79/.local/bin/avermedia-recover`
- Aufgabe:
  - Controller `0000:05:00.0` resetten
  - AVerMedia wieder enumerieren lassen
  - einige Sekunden Settling geben, bevor OBS die Quelle neu oeffnet
  - OBS-Quelle aktiv neu anfassen
  - Audio-Device fuer `AverMedia Audio` neu binden

Stand 2026-04-12 spaeter:

- Der Helper wurde angepasst, damit er:
  - nicht mehr "statisches Bild == Fehler" annimmt
  - nach dem Controller-Reset einen kurzen Settling-Delay einhaelt
  - die OBS-Szeneintraege fuer `AverMedia` kurz deaktiviert/reaktiviert, um die Quelle sauber neu zu oeffnen

### 3. USB-Power / Autosuspend abgesichert

- Udev-Regel:
  - `/etc/udev/rules.d/99-avermedia-no-autosuspend.rules`
- Zusaetzlicher Boot-Service:
  - `/etc/systemd/system/avermedia-power.service`
- Helper:
  - `/usr/local/sbin/avermedia-power-apply`
- Ziel:
  - `07ca:0575` auf `power/control=on`
  - `autosuspend_delay_ms=-1`

### 4. Kernel-Wechsel

- Installiert:
  - `6.8.0-107-generic`
- NVIDIA-Module fuer `6.8.0-107-generic` wurden mitinstalliert und gebaut.
- Grub-Default wurde auf `6.8.0-107-generic` gesetzt:
  - `GRUB_DEFAULT="Advanced options for Ubuntu>Ubuntu, with Linux 6.8.0-107-generic"`

### 5. Optionaler Freeze-Watchdog

- Script:
  - `/home/viciousviper79/.local/bin/avermedia-watchdog`
- User-Service:
  - `/home/viciousviper79/.config/systemd/user/avermedia-watchdog.service`
- Standardverhalten:
  - nicht automatisch aktiviert
- Zweck:
  - erkennt die typische Freeze-Signatur aus:
    - `xhci`-Fehlern fuer `0000:05:00.0`
    - massivem OBS-Timeout-Burst auf `/dev/video0`
  - startet danach automatisch:
    - `/home/viciousviper79/.local/bin/avermedia-recover`

Bedienung:

1. Starten:
   - `systemctl --user start avermedia-watchdog.service`
2. Stoppen:
   - `systemctl --user stop avermedia-watchdog.service`
3. Status:
   - `systemctl --user status avermedia-watchdog.service`
4. Logs:
   - `journalctl --user -u avermedia-watchdog.service -f`

Trockenlauf:

- `~/.local/bin/avermedia-watchdog --once --dry-run`

Incident-Daten:

- State-Root:
  - `~/.local/state/avermedia-watchdog`
- Laufendes Log:
  - `~/.local/state/avermedia-watchdog/watchdog.log`
- Incident-Index:
  - `~/.local/state/avermedia-watchdog/incidents.jsonl`
- Pro Freeze:
  - `~/.local/state/avermedia-watchdog/incidents/<timestamp>/`
- Inhalt pro Incident:
  - `incident.json`
  - `kernel.log`
  - `obs-tail.log`
  - `state.txt`
  - `recent-matches.log`
  - `recover.stdout.log`
  - `recover.stderr.log`

Wichtig:

- Die Snapshots werden vor dem Recovery aufgenommen, damit der Fehlerzustand moeglichst unverfaelscht erhalten bleibt.
- `recover.stdout.log` und `recover.stderr.log` gibt es nur, wenn der Helper wirklich lief. Im `--dry-run` bleiben nur die Diagnosedaten.

## Status auf 6.8

### Positiv

- `uname -r` = `6.8.0-107-generic`
- Power-Policy ist aktuell korrekt:
  - `07ca:0575 -> control=on, delay=-1`

### Reproduzierter Freeze auf 6.8

- Spaeter trat der Freeze auch auf `6.8.0-107-generic` wieder auf.
- Frische Kernel-Meldung:
  - `xhci_hcd 0000:05:00.0: ERROR Transfer event TRB DMA ptr not part of current TD ep_index 4 comp_code 1`
- Direkt danach wieder OBS-Fehlerbild:
  - `v4l2-input: /dev/video0: select timed out`
  - Endlosschleife auf `video0`
- Das ist funktional dieselbe Fehlerklasse wie vorher auf `6.17`, auch wenn der genaue Logtext etwas anders ist.

## Aktuelle Log-Bewertung

Boot `6.8.0-107-generic` sieht im Moment etwas besser aus als `6.17.0-20-generic`, ist aber nicht wirklich gefixt:

- Kernel-Seite:
  - der gleiche xHCI-/TD-Fehler liess sich auch auf `6.8` reproduzieren
- OBS-Seite:
  - bei Freeze wieder endloser `video0`-Timeout-Sturm

Fazit:

- Der reine Kernel-Wechsel von `6.17` auf `6.8` reduziert das Problem nicht ausreichend.
- Die fruehere Arbeitshypothese "reine 6.17-Regression" ist damit zu schwach.
- Wahrscheinlicher ist ein genereller Bug oder eine Inkompatibilitaet im Zusammenspiel aus:
  - ASMedia `ASM2142/ASM3142`
  - AVerMedia `07ca:0575`
  - `xhci`-Ring/TD-Verarbeitung unter hoher Last (`3440x1440 @ 60 MJPG`)

## Status des Custom-Kernels `6.8.12-avermedia1`

- Aktuell laeuft:
  - `Linux UBERMACHT 6.8.12-avermedia1`
- Bereits aktiv im xHCI-Pfad:
  - ASMedia `2142` setzt jetzt `XHCI_SPURIOUS_SUCCESS`
  - zusaetzliches Logging fuer den Bulk-Mismatch-Pfad

Wichtige Auswertung aus den aktuellen Logs:

- Der fruehere `SPURIOUS_SUCCESS`-Ansatz allein reicht nicht.
- Im Fehlerfall loggt der Kernel jetzt:
  - `Bulk success mismatch context slot 2 ep 4 addr 0x82 ... last_td_was_short 0 ...`
- Das ist wichtig, weil damit klar ist:
  - der Fehler ist nicht der klassische "spurious success nach short packet"-Fall
  - der bestehende Upstream-Quirk greift hier also an der falschen Stelle
- Gleichzeitig zeigt `lsusb -v`:
  - Video-Streaming laeuft ueber Bulk-IN Endpoint `0x82`

Arbeitshypothese fuer den naechsten Patch:

- Der ASMedia-Controller scheint den aktuellen Bulk-IN-TD erfolgreich abzuschliessen,
  meldet den Transfer-Event aber teils schon auf einem spaeteren, bereits gequeue-ten TD.
- Genau das passt zu den beobachteten Event-Adressen:
  - `td-end` und `event` liegen dicht hintereinander im selben Ring-Segment
  - mehrere aufeinanderfolgende Events laufen jeweils um genau eine TRB-Breite weiter

Naechster Experimentalfix:

- Patch:
  - `../kernel/patches/0003-usb-xhci-asmedia-advance-late-bulk-success-event.patch`
- Idee:
  - wenn ein `COMP_SUCCESS`-Event fuer Bulk-IN nicht im aktuellen TD liegt,
    aber in einem spaeteren TD derselben Queue gefunden wird,
    dann die uebersprungenen TDs sauber retire-en statt den Host mit `-ESHUTDOWN` abzubrechen
- Scope:
  - nur fuer Bulk-IN
  - nur wenn `XHCI_SPURIOUS_SUCCESS` gesetzt ist
  - also bewusst eng auf den problematischen ASMedia-Pfad begrenzt

Build-Status:

- Der Patch baut aktuell im lokalen xHCI-Smoke-Test:
  - `drivers/usb/host/xhci-ring.o`
- Er ist noch nicht als neues `linux-image` installiert oder gebootet.

## Wenn das Problem auf 6.8 wiederkommt

Dann sauber weiter so vorgehen:

1. Freeze-Zeit notieren.
2. Kernel-Log sichern:
   - `journalctl -k -b | rg 'xhci_hcd 0000:05:00.0|uvcvideo|Failed to resubmit|not part of TD|Set TR Deq Ptr'`
3. OBS-Log sichern:
   - `~/.var/app/com.obsproject.Studio/config/obs-studio/logs/`
4. Fuer den Akutfall:
   - `/home/viciousviper79/.local/bin/avermedia-recover`

## Spaeterer Root-Cause / Patch-Plan

Da der Fehler auf `6.8` ebenfalls reproduzierbar ist, ist der sinnvollste technische Weg jetzt:

1. Die Fehlerklasse im `xhci`-Pfad genauer eingrenzen.
2. Traces nur im Fehlerfall ziehen.
3. Danach einen moeglichst kleinen Patch bauen.
4. Optional weiterhin `6.8` und `6.17` vergleichen, aber nicht mehr unter der Annahme, dass nur einer betroffen ist.

Wahrscheinlichster Patch-Kandidat:

- `xhci` fuer den ASMedia-Controller `1b21:2142` an `0000:05:00.0`

Weniger wahrscheinlicher Kandidat:

- `uvcvideo` fuer `07ca:0575`

Wichtig:

- `uvcvideo` kann man relativ gezielt nur fuer dieses Device testen.
- `xhci_hcd` ist auf Ubuntu hier builtin, also waere ein echter Fix dort eher ein eigenes `linux-image` oder ein kleiner Ubuntu-Kernel-Patch, nicht nur ein Modul-Tausch.
- Wenn sich das Problem auf hohe Last eingrenzen laesst, koennte ein sehr kleiner, controller-spezifischer Quirk-Patch reichen.

## Nützliche Dateien

- Recovery-Helper:
  - `/home/viciousviper79/.local/bin/avermedia-recover`
- Watchdog:
  - `/home/viciousviper79/.local/bin/avermedia-watchdog`
- Lokale AVerMedia-Notizen:
  - `/home/viciousviper79/.local/share/avermedia/README.md`
- WirePlumber-Override:
  - `/home/viciousviper79/.config/wireplumber/main.lua.d/90-disable-avermedia-video.lua`
- OBS-Scene-Collection:
  - `/home/viciousviper79/.var/app/com.obsproject.Studio/config/obs-studio/basic/scenes/ViciousViper79.json`
