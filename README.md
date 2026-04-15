# avermedia-live-gamer-4k-linux

Kernel patches, watchdog tooling, and investigation notes for stabilizing the
AVerMedia Live Gamer 4K 2.1 on Linux and OBS.

This repository tracks a practical debugging effort around an AVerMedia capture
card that is physically PCIe but appears on Linux as a USB/UVC capture path
behind an `ASMedia ASM2142/ASM3142` xHCI controller. The focus is not a polished
driver package. The focus is a reproducible investigation: collect evidence,
test narrow kernel patches, keep OBS usable, and document what actually helped.

## Current Status

- The most convincing low-level failure mode so far is an xHCI late-success /
  TD mismatch on the AVerMedia bulk video endpoint.
- The current patch stack also includes a targeted UVC bulk-endpoint restart
  quirk for `07ca:0575`.
- In local testing, the latest custom kernel `6.17.13-avermedia25` brought the
  AVerMedia source back immediately after repeated OBS restarts at
  `3440x1440@60 MJPG`.
- The runtime watchdog remains part of the repo as a safety net while longer
  live-stream testing continues.

## Repository Layout

- [`kernel/README.md`](kernel/README.md)
  - kernel patches, Ubuntu build helpers, and current experiment notes
- [`runtime/README.md`](runtime/README.md)
  - watchdog and recovery tooling used during live OBS testing
- [`docs/avermedia-obs-investigation-2026-04-12.md`](docs/avermedia-obs-investigation-2026-04-12.md)
  - early raw investigation notes from the first debugging round

## Hardware Context

- Capture device: `AVerMedia Live Gamer 4K 2.1` (`07ca:0575`)
- Sidecar HID/RGB function: `07ca:e575`
- Host controller involved in the reproduced failures:
  `ASMedia ASM2142/ASM3142` (`1b21:2142`)
- Main workload that triggered the issue reliably during testing:
  `3440x1440 @ 60 MJPG` in OBS

## Quick Start

1. Start with [`kernel/README.md`](kernel/README.md) if you want to understand
   the patch stack or rebuild the test kernel.
2. Read [`runtime/README.md`](runtime/README.md) if you want the watchdog and
   recovery side of the setup.
3. Use [`docs/avermedia-obs-investigation-2026-04-12.md`](docs/avermedia-obs-investigation-2026-04-12.md)
   only as historical context; it is an early raw snapshot and still partly
   written in German.

## Scope

This is an investigation repo, not an official AVerMedia project and not a
general-purpose Linux capture-card compatibility layer. The repo is deliberately
pragmatic: patches, scripts, and notes that were useful in a real debugging
session.

## License

This repository is licensed under `GPL-2.0-only`.
