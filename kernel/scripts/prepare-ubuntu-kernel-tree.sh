#!/usr/bin/env bash
set -euo pipefail

workdir=${1:-"$HOME/src/ubuntu-kernel-avermedia"}
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
kernel_base=${KERNEL_BASE_VERSION:-$(uname -r | cut -d- -f1)}
source_pkg=${KERNEL_SOURCE_PACKAGE:-"linux-source-$kernel_base"}
source_version=${KERNEL_SOURCE_VERSION:-}

mkdir -p "$workdir"
cd "$workdir"

extract_from_linux_source_package() {
  local deb_file extract_root tarball

  if ! apt-cache madison "$source_pkg" 2>/dev/null | awk '$NF ~ /Packages$/ { found=1 } END { exit !found }'; then
    return 1
  fi

  deb_file=$(find "$workdir" -maxdepth 1 -type f -name "${source_pkg}_*.deb" -printf '%T@ %p\n' | sort -n | tail -n 1 | awk '{print $2}')
  if [[ -z "$deb_file" ]]; then
    echo "Downloading $source_pkg into $workdir"
    apt download "$source_pkg"
    deb_file=$(find "$workdir" -maxdepth 1 -type f -name "${source_pkg}_*.deb" -printf '%T@ %p\n' | sort -n | tail -n 1 | awk '{print $2}')
  else
    echo "Reusing existing $(basename "$deb_file")"
  fi

  if [[ -z "$deb_file" ]]; then
    echo "Download of $source_pkg finished but no .deb was found." >&2
    return 1
  fi

  extract_root="$workdir/.extract-$(basename "$deb_file" .deb)"
  rm -rf "$extract_root"
  mkdir -p "$extract_root"
  dpkg-deb -x "$deb_file" "$extract_root"

  tarball=$(find "$extract_root/usr/src" \( -type f -o -type l \) -name 'linux-source-*.tar.*' | sort | head -n 1)
  if [[ -z "$tarball" ]]; then
    echo "No linux-source tarball found inside $deb_file" >&2
    return 1
  fi

  echo "Extracting $(basename "$tarball")"
  tar -xf "$tarball"
  rm -rf "$extract_root"
  return 0
}

extract_from_source_package() {
  local source_dir

  if ! apt-cache showsrc "$source_pkg" >/dev/null 2>&1; then
    return 1
  fi

  rm -rf "$workdir"/"${source_pkg}"-*

  if [[ -n "$source_version" ]]; then
    echo "Downloading source package $source_pkg=$source_version"
    apt source "${source_pkg}=${source_version}"
  else
    echo "Downloading source package $source_pkg"
    apt source "$source_pkg"
  fi

  source_dir=$(find . -maxdepth 1 -mindepth 1 -type d -name "${source_pkg}-*" -printf '%f\n' | sort | tail -n 1)
  if [[ -z "$source_dir" ]]; then
    echo "Source package download finished but no extracted tree matching ${source_pkg}-* was found." >&2
    return 1
  fi

  return 0
}

if ! extract_from_linux_source_package; then
  if ! extract_from_source_package; then
    if ! apt-cache showsrc linux >/dev/null 2>&1; then
      cat >&2 <<EOF
Neither $source_pkg nor apt source metadata are available.

Option 1:
  install or expose $source_pkg in APT

Option 2:
  enable deb-src entries, then run:
    sudo apt update

Then rerun this script.
EOF
      exit 1
    fi

    echo "Falling back to apt source linux"
    apt source linux
  fi
fi

src_dir=$(find . -maxdepth 1 -mindepth 1 -type d \( -name 'linux-*' -o -name 'linux-source-*' \) -printf '%f\n' | sort | tail -n 1)

if [[ -z "$src_dir" ]]; then
  echo "Kernel source preparation finished but no source tree was found in $workdir" >&2
  exit 1
fi

printf 'Kernel source ready: %s/%s\n' "$workdir" "$src_dir"
printf 'Next step: %s %s/%s\n' "$script_dir/apply-local-patches.sh" "$workdir" "$src_dir"
