# AVerMedia Kernel Project

This directory contains the kernel-side work for the AVerMedia / OBS freeze and
restart investigation that was developed on the original `UBERMACHT` host.

## Current read on the bug

- The capture card is physically PCIe, but the video path appears under Linux
  as a USB/UVC device behind `ASMedia ASM2142/ASM3142 [1b21:2142]`.
- The video interface uses USB bulk endpoint `0x82`.
- The kernel repeatedly reports:
  - `xhci_hcd 0000:05:00.0: ERROR Transfer event TRB DMA ptr not part of current TD ep_index 4 comp_code 1`
- `comp_code 1` means `Success`, which points more at xHCI ring state /
  controller quirk behavior than a plain device-side transfer failure.

## Why this project exists

- `xhci_hcd` is builtin on Ubuntu here, so a module-only swap is not enough.
- We need a repeatable place for:
  - research notes
  - candidate patches
  - scripts to prepare and patch an Ubuntu kernel tree

## Layout

- `notes/`
  - local findings and upstream references
- `patches/`
  - original patch series used for the `6.8` local test kernel
- `patches-hwe-6.17/`
  - rebased patch series for Ubuntu HWE `6.17`
- `prepare_new.sh`
  - prepare or reuse the current HWE `6.17` tree and apply the local patches
- `prepare_next.sh`
  - clone or reuse Ubuntu Launchpad `hwe-6.17-next` and apply the local patches
- `build.sh`
  - canonical build wrapper; defaults to the current `hwe-6.17-next` run and derives the next `avermediaNN` tag from the running kernel
- `build_new.sh`
  - compatibility alias for `build.sh`
- `install.sh`
  - canonical install wrapper for the matching build profile and derived or explicit localversion tag
- `install_new.sh`
  - compatibility alias for `install.sh`
- `scripts/`
  - helper scripts to prepare a kernel source tree and apply local patches

## First patch candidate

- `patches/0001-usb-xhci-asmedia-asm2142-try-spurious-success-quirk.patch`
- Idea:
  - extend `XHCI_SPURIOUS_SUCCESS` from `ASM1042` to `ASM2142/ASM3242`
- Status:
  - experimental
  - not built
- not boot-tested
- not upstream-ready

## Current working layout

- Prepared Ubuntu source trees:
  - `work/linux-source-6.8.0`
- `work-6.17/linux-hwe-6.17-6.17.0`
- Forward-port test tree:
  - `work-6.17-next/linux-hwe-6.17-next`
- Local patches already applied in that work tree.
- `apply-local-patches.sh` auto-selects `patches-hwe-6.17/` for trees named
  `linux-hwe-6.17-*`
- override patch selection manually with `PATCH_DIR=/abs/path/to/patch-dir`
- `xhci` smoke-test compile completed successfully on 2026-04-12 for:
  - `drivers/usb/host/xhci-pci.o`
  - `drivers/usb/host/xhci-ring.o`
- Current runtime kernel:
  - `6.17.13-avermedia25`
- Recent read from `avermedia25`:
  - patch `0003` is still active and catches real late bulk-success events on
    endpoint `0x82`
  - patch `0005` adds a targeted UVC bulk-endpoint reset quirk for
    `07ca:0575`
  - repeated local OBS restart tests on `3440x1440@60 MJPG` now bring the
    video source back immediately without the earlier `0/1 frame` failure path
- Latest follow-up notes:
  - `notes/research-2026-04-13.md`
  - `notes/research-2026-04-14.md`

## Runtime mitigation notes

- The current runtime safety net lives in:
  - `../runtime/avermedia-watchdog`
  - `../runtime/avermedia-recover`
- On `avermedia25`, the restart path currently looks much healthier, but the
  watchdog remains useful for longer unattended or live-stream runs.
- Earlier testing before the `avermedia25` restart fix suggested two separate
  failure modes:
  - real xHCI/UVC breakage, which needs controller reset
  - slow AVerMedia bring-up after OBS start/restart, which can look like a freeze in the OBS log even when video appears a bit later
- The watchdog now suppresses OBS log based recovery for `45s` after OBS is detected, so slow source startup is not immediately treated as a freeze.
- The recovery helper now waits briefly for non-zero source dimensions during the soft OBS reopen path before escalating to a PCI reset.
- Timeout-driven recoveries that happen within `90s` of OBS startup now skip the soft reopen path and go straight to controller reset, because recent restart failures showed the soft path only adds delay in this specific mode.
- Kernel-side errors still bypass that startup grace because they are a stronger signal than OBS timeouts alone.

## Quick start

Host build prerequisite on Ubuntu:

- `sudo apt-get install libdw-dev`

Fast path for the current `22.22` HWE base:

1. `./prepare_next.sh`
2. `./build.sh`
3. `./install.sh`

What those wrappers do:

- default to build profile `current`, which maps to `hwe-6.17-next`
- reuse `work-6.17-next/linux-hwe-6.17-next` when the prepared tree still matches
- reapply the local patch set safely and skip patches that are already present
- record per-patch state in the source tree so later patchset extensions do not
  get confused when a newer patch reshapes the same hunk as an older one
- default to `/boot/config-$(uname -r)` as the config source
- derive the next default `LOCALVERSION_TAG` from the running `avermedia`
  kernel when possible
- otherwise continue from the highest installed or already-built
  `avermediaNN` suffix visible on the host
- fall back to `avermedia1` on a fresh setup with no prior local builds
- derive the package version for the current run from the installed running
  `avermedia` kernel when available
- install the newest matching package set from the selected workdir
- support `DRY_RUN=1` on `build.sh` and `install.sh` to show the resolved actions
  without executing them
- accept `BUILD_PROFILE=stable-hwe` to use `prepare_new.sh` / `work-6.17/`
- accept `BUILD_PROFILE=legacy-6.8` to target the old `work/linux-source-6.8.0`
  tree
- keep `build_new.sh` and `install_new.sh` as compatibility aliases

Forward-port check against Ubuntu's Launchpad `hwe-6.17-next` branch:

1. `./prepare_next.sh`
2. `./scripts/smoke-test-xhci-build.sh ./work-6.17-next/linux-hwe-6.17-next /boot/config-6.17.0-20-generic`

What this path is for:

- pull the latest `hwe-6.17-next` head from Launchpad
- reapply the current AVerMedia patch stack
- check whether the patch series still compiles cleanly on the upcoming HWE branch
- keep it separate from the locally installed stable `work-6.17/` test kernel path

Manual flow if you want to control each step:

1. Prepare an Ubuntu `6.8` kernel source tree:
   - `./scripts/prepare-ubuntu-kernel-tree.sh ~/src/ubuntu-kernel-avermedia`
   - the helper prefers the `linux-source-6.8.0` package and only falls back
     to `apt source linux` if needed
2. Prepare the Ubuntu HWE `6.17` tree:
   - `KERNEL_SOURCE_PACKAGE=linux-hwe-6.17 KERNEL_SOURCE_VERSION=6.17.0-20.20~24.04.1 ./scripts/prepare-ubuntu-kernel-tree.sh ./work-6.17`
3. Apply the local patch set:
   - `./scripts/apply-local-patches.sh ~/src/ubuntu-kernel-avermedia/linux-*`
   - HWE `6.17` auto-picks `patches-hwe-6.17/`:
     `./scripts/apply-local-patches.sh ./work-6.17/linux-hwe-6.17-6.17.0`
4. Build a test kernel from that patched tree.
   - quick compile-only check:
     `./scripts/smoke-test-xhci-build.sh <tree>`
   - HWE `6.17` smoke example:
     `./scripts/smoke-test-xhci-build.sh ./work-6.17/linux-hwe-6.17-6.17.0 /boot/config-6.17.0-20-generic`
   - the smoke test currently verifies:
     - `drivers/usb/host/xhci-pci.o`
     - `drivers/usb/host/xhci-ring.o`
     - `drivers/media/usb/uvc/uvc_video.o`
5. Boot the test kernel with the watchdog still enabled.
6. Compare:
   - freeze frequency
   - watchdog incident bundles
   - `journalctl -k -b` xHCI logs

## Full package build

Use the helper below to build installable `.deb` packages from a patched tree:

- `./scripts/build-local-test-kernel.sh ./work/linux-source-6.8.0 /boot/config-6.8.0-107-generic`
- HWE `6.17` example:
  - `LOCALVERSION_TAG=-avermedia17 KDEB_PKGVERSION=6.17.0-20.20~24.04.1-1avermedia17 ./scripts/build-local-test-kernel.sh ./work-6.17/linux-hwe-6.17-6.17.0 /boot/config-6.17.0-20-generic`
- wrapper for the current build run:
  - `./build.sh`
- stable HWE wrapper:
  - `BUILD_PROFILE=stable-hwe ./build.sh`

What it does:

- resolves the build profile to the matching source tree and output workdir
- refreshes `.config` from the chosen boot config
- clears Ubuntu packaging cert references that are not present in local source builds
- runs `make olddefconfig`
- builds Debian kernel packages with the selected `LOCALVERSION_TAG`
- derives `KDEB_PKGVERSION` automatically unless you override it explicitly

Expected output location:

- `current` / `hwe-next`:
  - `work-6.17-next/*.deb`
- `stable-hwe`:
  - `work-6.17/*.deb`
- `legacy-6.8`:
  - `work/*.deb`

Typical install flow after a successful build:

1. `./install.sh`
2. reboot
3. select the new matching `-avermedia*` kernel if needed
4. keep the watchdog enabled while testing

For the current `hwe-6.17-next` wrapper flow:

1. `./install.sh`
2. reboot
3. choose the new `6.17.*-avermediaNN` entry if the bootloader does not select it automatically
4. keep the watchdog enabled while testing

## Important caveat

This is a controlled local investigation project, not a claim that the first
patch is already the fix.
