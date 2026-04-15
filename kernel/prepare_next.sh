#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
workdir=${WORKDIR:-"$script_dir/work-6.17-next"}
tree=${TREE_PATH:-"$workdir/linux-hwe-6.17-next"}
git_url=${KERNEL_GIT_URL:-"https://git.launchpad.net/~ubuntu-kernel/ubuntu/+source/linux/+git/noble"}
git_branch=${KERNEL_GIT_BRANCH:-hwe-6.17-next}
patch_dir=${PATCH_DIR:-"$script_dir/patches-hwe-6.17"}
state_file="$workdir/.prepare_next.state"

resolve_remote_hash() {
  local hash

  hash=$(git ls-remote --heads "$git_url" "refs/heads/$git_branch" | awk 'NR == 1 { print $1 }')
  if [[ -z "$hash" ]]; then
    echo "Unable to resolve $git_branch on $git_url" >&2
    exit 1
  fi

  printf '%s\n' "$hash"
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

remote_hash=$(resolve_remote_hash)
patch_hash=$(resolve_patch_hash)

if [[ "${FORCE_PREPARE:-0}" == "1" || ! -d "$tree/.git" ]]; then
  reuse_tree=0
elif [[ -f "$state_file" ]] && grep -Fxq "remote_hash=$remote_hash" "$state_file" && grep -Fxq "patch_hash=$patch_hash" "$state_file"; then
  reuse_tree=1
else
  reuse_tree=0
fi

if [[ "$reuse_tree" == "1" ]]; then
  echo "Reusing existing Launchpad tree at $tree for $git_branch@$remote_hash" >&2
else
  echo "Preparing Launchpad tree $git_branch@$remote_hash in $tree" >&2
  rm -rf "$tree"
  git clone --depth=1 --branch "$git_branch" --single-branch "$git_url" "$tree" >&2
fi

echo "Ensuring local patches are applied in $tree" >&2
PATCH_DIR="$patch_dir" "$script_dir/scripts/apply-local-patches.sh" "$tree" >&2

cat >"$state_file" <<EOF
git_url=$git_url
git_branch=$git_branch
remote_hash=$remote_hash
patch_hash=$patch_hash
EOF

printf '%s\n' "$tree"
