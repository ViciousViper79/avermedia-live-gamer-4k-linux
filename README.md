# AVerMedia On Linux

This directory groups the portable parts of the AVerMedia `Live Gamer 4K 2.1`
investigation from `UBERMACHT`: kernel patches, build helpers, runtime
recovery tooling, and the main investigation notes.

## Start Here

- [`kernel/README.md`](kernel/README.md)
  - kernel patch series, build/install helpers, and current experiment notes
- [`runtime/README.md`](runtime/README.md)
  - user-space watchdog and recovery tooling used during live OBS testing
- [`docs/avermedia-obs-investigation-2026-04-12.md`](docs/avermedia-obs-investigation-2026-04-12.md)
  - earlier raw investigation snapshot from the initial debugging session

## Current Status

- The capture card is physically PCIe but appears on Linux as a USB/UVC capture
  path behind an `ASMedia ASM2142/ASM3142` xHCI controller.
- The kernel work now includes both the xHCI late-bulk-success mitigation and a
  targeted UVC bulk-endpoint restart quirk for `07ca:0575`.
- The latest local kernel build, `6.17.13-avermedia25`, currently brings the
  AVerMedia source back immediately after repeated OBS restarts in local
  testing.
- The runtime watchdog remains part of the project as a safety net while longer
  live-stream testing continues.

## Scope

This is still an investigation project, not a polished upstream driver package.
The goal is to keep the work reproducible and make it easy to extract into a
dedicated repo without dragging along unrelated machine setup.
