#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$script_dir/scripts/avermedia-build-common.sh"

avermedia_resolve_profile "$script_dir"

localversion_tag=${LOCALVERSION_TAG:-$AVERMEDIA_LOCALVERSION_DEFAULT}
config_source=$(avermedia_resolve_config_source)
tree=$(avermedia_resolve_tree)
workdir=$(avermedia_resolve_workdir "$tree")
pkgversion=$(avermedia_resolve_pkgversion "$tree" "$localversion_tag")

if [[ -z "$tree" || ! -d "$tree" ]]; then
  echo "Kernel source tree not ready: ${tree:-<empty>}" >&2
  exit 1
fi

if [[ ! -f "$config_source" ]]; then
  echo "Kernel config not found: $config_source" >&2
  exit 1
fi

if [[ "${DRY_RUN:-0}" == "1" ]]; then
  cat <<EOF
Resolved build context:
  profile: $AVERMEDIA_BUILD_PROFILE_RESOLVED
  tree: $tree
  workdir: $workdir
  config: $config_source
  LOCALVERSION_TAG: $localversion_tag
  KDEB_PKGVERSION: $pkgversion
EOF
  exit 0
fi

LOCALVERSION_TAG="$localversion_tag" \
KDEB_PKGVERSION="$pkgversion" \
"$script_dir/scripts/build-local-test-kernel.sh" \
  "$tree" \
  "$config_source"
