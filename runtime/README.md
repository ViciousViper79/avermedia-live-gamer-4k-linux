# Runtime Tooling

This directory contains the user-space tooling that was used to keep the
AVerMedia / OBS path recoverable during live testing.

It is not a generic installer yet. It is a snapshot of the runtime helpers that
proved useful on the original host, with the current logic and thresholds kept
intact for reproducibility.

## Included Files

- `avermedia-recover`
  - recovery helper that can reopen the OBS source path and escalate to a
    controller reset when needed
- `avermedia-watchdog`
  - log-driven watchdog that looks for known OBS and kernel failure signatures
- `avermedia-watchdog.service`
  - user service for running the watchdog continuously
- `avermedia-source-settings.json`
  - OBS source settings snapshot used by the recovery logic

## Current Runtime Read

- OBS uses direct `v4l2_input` capture for the AVerMedia source.
- The earlier relay / UDP path remains disabled because latency was too high
  for streaming.
- The watchdog now also reacts to short fatal OBS V4L2 paths such as:
  - `failed to enqueue buffer`
  - `failed to dequeue buffer`
  - `Stopped capture after 0 frames`
  - `Stopped capture after 1 frames`
- The recovery helper can first try a softer OBS reopen path and then escalate
  to a controller reset if the device still does not come back cleanly.

## Host Assumptions

These scripts are still host-shaped. Before reusing them elsewhere, expect to
adjust at least:

- device IDs
- OBS websocket / source names
- user service paths
- local audio device names
- Flatpak OBS log locations

The original host paths were:

- `/home/viciousviper79/.local/bin/avermedia-recover`
- `/home/viciousviper79/.local/bin/avermedia-watchdog`
- `/home/viciousviper79/.config/systemd/user/avermedia-watchdog.service`

## Typical Usage

Start the watchdog service:

```bash
systemctl --user start avermedia-watchdog.service
```

Check status:

```bash
systemctl --user status avermedia-watchdog.service
```

Follow logs:

```bash
journalctl --user -u avermedia-watchdog.service -f
```

Dry-run one watchdog pass:

```bash
./avermedia-watchdog --once --dry-run
```

## Practical Status

With the current test kernel `6.17.13-avermedia25`, the AVerMedia source came
back immediately after repeated local OBS restarts. The watchdog still stays in
the repo because longer unattended or live-stream runs are exactly where a
fallback path is still worth having.
