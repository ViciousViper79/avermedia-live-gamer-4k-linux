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

tree=$(cd -- "$tree" && pwd)
output_dir=$(dirname "$tree")

if [[ ! -f "$config_source" ]]; then
  echo "Kernel config not found: $config_source" >&2
  exit 1
fi

config_source=$(cd -- "$(dirname -- "$config_source")" && pwd)/$(basename -- "$config_source")

if [[ ! -f /usr/include/dwarf.h ]]; then
  cat >&2 <<'EOF'
Missing host build header /usr/include/dwarf.h

Install the required package:
  sudo apt-get install libdw-dev
EOF
  exit 1
fi

ensure_header_tree_has_dotconfig() {
  local install_extmod_build tmp

  install_extmod_build="$tree/scripts/package/install-extmod-build"

  if [[ ! -f "$install_extmod_build" ]]; then
    return 0
  fi

  if grep -Fq 'cp "${KCONFIG_CONFIG}" "${destdir}/.config"' "$install_extmod_build"; then
    return 0
  fi

  tmp=$(mktemp)
  if ! awk '
    {
      if (!done && index($0, "find \"${destdir}\"") && index($0, "-delete")) {
        print "# Copy .config into installed headers for external module tooling."
        print "cp \"${KCONFIG_CONFIG}\" \"${destdir}/.config\""
        print ""
        done = 1
      }
      print
    }
    END {
      if (!done)
        exit 2
    }
  ' "$install_extmod_build" >"$tmp"; then
    rm -f "$tmp"
    echo "Failed to patch $install_extmod_build to include .config in kernel headers." >&2
    exit 1
  fi

  chmod 755 "$tmp"
  mv "$tmp" "$install_extmod_build"
}

ensure_debian_rules_serial_binary() {
  local rules_file tmp

  rules_file="$tree/debian/rules"

  if [[ ! -f "$rules_file" ]]; then
    return 0
  fi

  if grep -Fq '.NOTPARALLEL: binary binary-arch $(binary-targets)' "$rules_file"; then
    return 0
  fi

  tmp=$(mktemp)
  if ! awk '
    {
      print
      if (!done && $0 ~ /^binary-targets :=/) {
        print ""
        print ".NOTPARALLEL: binary binary-arch $(binary-targets)"
        done = 1
      }
    }
    END {
      if (!done)
        exit 2
    }
  ' "$rules_file" >"$tmp"; then
    rm -f "$tmp"
    echo "Failed to patch $rules_file to serialize binary package targets." >&2
    exit 1
  fi

  chmod 755 "$tmp"
  mv "$tmp" "$rules_file"
}

verify_debian_rules_serial_binary() {
  local rules_file

  rules_file="$tree/debian/rules"

  if [[ ! -f "$rules_file" ]]; then
    echo "Generated debian/rules is missing: $rules_file" >&2
    exit 1
  fi

  if ! grep -Fq '.NOTPARALLEL: binary binary-arch $(binary-targets)' "$rules_file"; then
    echo "debian/rules was not patched to serialize binary package targets." >&2
    echo "Expected line:" >&2
    echo "  .NOTPARALLEL: binary binary-arch \$(binary-targets)" >&2
    echo "Current binary target section:" >&2
    sed -n '/^binary-targets :=/,/^all-packages =/p' "$rules_file" >&2
    exit 1
  fi
}

cd "$tree"

cp "$config_source" .config

# Local source builds do not ship Ubuntu's packaging cert bundle.
./scripts/config --file .config --set-str SYSTEM_TRUSTED_KEYS ""
./scripts/config --file .config --set-str SYSTEM_REVOCATION_KEYS ""

make olddefconfig
ensure_header_tree_has_dotconfig
make debian
ensure_debian_rules_serial_binary
verify_debian_rules_serial_binary

kernel_version=$(make -s kernelversion)
localversion=${LOCALVERSION_TAG:--avermedia1}
pkgversion=${KDEB_PKGVERSION:-"${kernel_version}-1avermedia1"}

cat <<EOF
Building test kernel in:
  $tree
Using config:
  $config_source
Jobs:
  $jobs
Kernel version:
  ${kernel_version}${localversion}
Package version:
  $pkgversion

Expected output:
  $output_dir/*.deb
EOF

# Compile in parallel first. Package creation itself stays serial because
# Ubuntu's generated debian/rules races when binary targets overlap.
make -j"$jobs" \
  LOCALVERSION="$localversion" \
  olddefconfig headers all

env MAKEFLAGS= make -j1 bindeb-pkg \
  LOCALVERSION="$localversion" \
  KDEB_PKGVERSION="$pkgversion" \
  KDEB_SOURCENAME="linux-avermedia"

echo
echo "Kernel package build completed."
echo "Artifacts:"
find "$output_dir" -maxdepth 1 -type f -name "*.deb" -printf "  %f\n" | sort
