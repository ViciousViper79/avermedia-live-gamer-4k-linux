#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$script_dir/scripts/avermedia-build-common.sh"

find_latest_artifact() {
  local workdir=${1:-}
  shift
  find "$workdir" -maxdepth 1 -type f "$@" -printf '%T@ %f\n' | sort -n | tail -n 1 | cut -d' ' -f2-
}

avermedia_resolve_profile "$script_dir"

localversion_tag=${LOCALVERSION_TAG:-$AVERMEDIA_LOCALVERSION_DEFAULT}
tag_suffix=${localversion_tag#-}
workdir=$(avermedia_resolve_workdir "${TREE_PATH:-}")
image_pkg=$(find_latest_artifact "$workdir" -name "linux-image-*${tag_suffix}_*.deb" ! -name '*-dbg_*.deb')
headers_pkg=$(find_latest_artifact "$workdir" -name "linux-headers-*${tag_suffix}_*.deb")

if [[ -z "$image_pkg" || -z "$headers_pkg" ]]; then
  echo "Required kernel packages for $localversion_tag were not found in $workdir" >&2
  find "$workdir" -maxdepth 1 -type f -name '*.deb' -printf '  %f\n' | sort >&2 || true
  exit 1
fi

echo "Resolved install context:"
echo "  profile: $AVERMEDIA_BUILD_PROFILE_RESOLVED"
echo "  workdir: $workdir"
echo "  image: $image_pkg"
echo "  headers: $headers_pkg"

if [[ "${DRY_RUN:-0}" == "1" ]]; then
  exit 0
fi

cd "$workdir"
sudo dpkg -i "$image_pkg" "$headers_pkg"
