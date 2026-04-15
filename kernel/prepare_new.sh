#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
workdir=${WORKDIR:-"$script_dir/work-6.17"}
source_pkg=${KERNEL_SOURCE_PACKAGE:-linux-hwe-6.17}
meta_pkg=${HWE_META_PACKAGE:-linux-image-generic-hwe-24.04}
patch_dir=${PATCH_DIR:-"$script_dir/patches-hwe-6.17"}

resolve_source_version() {
  local version

  if [[ -n "${KERNEL_SOURCE_VERSION:-}" ]]; then
    printf '%s\n' "$KERNEL_SOURCE_VERSION"
    return 0
  fi

  if version=$(dpkg-query -W -f='${Version}\n' "$meta_pkg" 2>/dev/null) && [[ -n "$version" ]]; then
    printf '%s\n' "$version"
    return 0
  fi

  version=$(apt-cache policy "$meta_pkg" | awk '/Candidate:/ { print $2; exit }')
  if [[ -z "$version" || "$version" == "(none)" ]]; then
    echo "Unable to resolve a source version from $meta_pkg" >&2
    exit 1
  fi

  printf '%s\n' "$version"
}

find_tree() {
  find "$workdir" -maxdepth 1 -mindepth 1 -type d -name "${source_pkg}-*" -printf '%p\n' | sort | tail -n 1
}

resolve_patch_hash() {
  local patches

  shopt -s nullglob
  patches=("$patch_dir"/*.patch)
  shopt -u nullglob

  if [[ ${#patches[@]} -eq 0 ]]; then
    echo "No patches found in $patch_dir" >&2
    exit 1
  fi

  sha256sum "${patches[@]}" | sha256sum | awk '{print $1}'
}

mkdir -p "$workdir"

source_version=$(resolve_source_version)
stamp_file="$workdir/.${source_pkg}.source-version"
state_file="$workdir/.prepare_new.state"
patch_hash=$(resolve_patch_hash)
tree=$(find_tree || true)

if [[ "${FORCE_PREPARE:-0}" != "1" && -n "$tree" && -f "$stamp_file" && -f "$state_file" && "$(<"$stamp_file")" == "$source_version" ]] && \
   grep -Fxq "patch_hash=$patch_hash" "$state_file"; then
  echo "Reusing existing source tree for $source_pkg $source_version: $tree" >&2
else
  echo "Preparing $source_pkg source version $source_version in $workdir" >&2
  KERNEL_SOURCE_PACKAGE="$source_pkg" \
  KERNEL_SOURCE_VERSION="$source_version" \
    "$script_dir/scripts/prepare-ubuntu-kernel-tree.sh" "$workdir" >&2

  tree=$(find_tree)
  if [[ -z "$tree" ]]; then
    echo "Prepared $source_pkg, but no extracted tree was found in $workdir" >&2
    exit 1
  fi

  printf '%s\n' "$source_version" >"$stamp_file"
fi

echo "Ensuring local patches are applied in $tree" >&2
PATCH_DIR="$patch_dir" "$script_dir/scripts/apply-local-patches.sh" "$tree" >&2

cat >"$state_file" <<EOF
source_version=$source_version
patch_hash=$patch_hash
EOF

printf '%s\n' "$tree"
