#!/usr/bin/env bash
set -euo pipefail

tree=${1:-}
config_source=${2:-"/boot/config-$(uname -r)"}
jobs=${JOBS:-$(nproc)}

if [[ -z "$tree" ]]; then
  echo "Usage: $0 /path/to/linux-source-tree [/path/to/kernel-config]" >&2
  exit 1
fi

if [[ ! -d "$tree" ]]; then
  echo "Source tree not found: $tree" >&2
  exit 1
fi

if [[ ! -f "$config_source" ]]; then
  echo "Kernel config not found: $config_source" >&2
  exit 1
fi

if [[ ! -f /usr/include/dwarf.h ]]; then
  cat >&2 <<'EOF'
Missing host build header /usr/include/dwarf.h

Install the required package:
  sudo apt-get install libdw-dev
EOF
  exit 1
fi

cd "$tree"
cp "$config_source" .config

# Local source builds do not ship Ubuntu's packaging cert bundle.
./scripts/config --file .config --set-str SYSTEM_TRUSTED_KEYS ""
./scripts/config --file .config --set-str SYSTEM_REVOCATION_KEYS ""

make olddefconfig
make prepare scripts
make -j"$jobs" \
  drivers/usb/host/xhci-pci.o \
  drivers/usb/host/xhci-ring.o \
  drivers/media/usb/uvc/uvc_video.o

echo "xHCI/UVC smoke test build completed in $tree"
