#!/usr/bin/env bash

if [[ -n "${AVERMEDIA_BUILD_COMMON_SH_SOURCED:-}" ]]; then
  return 0
fi
AVERMEDIA_BUILD_COMMON_SH_SOURCED=1

avermedia_normalize_path() {
  local path=${1:-}
  local dir base

  if [[ -z "$path" ]]; then
    return 1
  fi

  if [[ -d "$path" ]]; then
    (cd -- "$path" && pwd)
    return 0
  fi

  dir=$(cd -- "$(dirname -- "$path")" && pwd)
  base=$(basename -- "$path")
  printf '%s/%s\n' "$dir" "$base"
}

avermedia_default_localversion_tag() {
  local root=${1:-}
  local suffix max_suffix

  suffix=$(uname -r | sed -n 's/.*-avermedia\([0-9][0-9]*\)$/\1/p')
  if [[ -n "$suffix" ]]; then
    printf -- '-avermedia%s\n' "$((suffix + 1))"
    return 0
  fi

  max_suffix=$(
    {
      dpkg-query -W -f='${Package}\n' 'linux-image-*avermedia*' 2>/dev/null || true
      find /lib/modules -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null || true
      if [[ -n "$root" && -d "$root" ]]; then
        find "$root" -maxdepth 2 -type f -name 'linux-image-*-avermedia*.deb' -printf '%f\n' 2>/dev/null || true
      fi
    } | sed -n 's/.*-avermedia\([0-9][0-9]*\).*/\1/p' | sort -n | tail -n 1
  )

  if [[ -n "$max_suffix" ]]; then
    printf -- '-avermedia%s\n' "$((max_suffix + 1))"
    return 0
  fi

  printf '%s\n' "-avermedia1"
}

avermedia_resolve_profile() {
  local root=${1:-}
  local profile=${AVERMEDIA_BUILD_PROFILE:-${BUILD_PROFILE:-current}}

  if [[ -z "$root" ]]; then
    echo "Missing kernel root for avermedia_resolve_profile" >&2
    return 1
  fi

  case "$profile" in
    current|next|hwe-next)
      AVERMEDIA_BUILD_PROFILE_RESOLVED="hwe-next"
      AVERMEDIA_PREPARE_SCRIPT="$root/prepare_next.sh"
      AVERMEDIA_TREE_HINT="$root/work-6.17-next/linux-hwe-6.17-next"
      AVERMEDIA_WORKDIR_HINT="$root/work-6.17-next"
      AVERMEDIA_LOCALVERSION_DEFAULT=$(avermedia_default_localversion_tag "$root")
      ;;
    stable|stable-hwe|hwe-current|hwe-stable)
      AVERMEDIA_BUILD_PROFILE_RESOLVED="hwe-stable"
      AVERMEDIA_PREPARE_SCRIPT="$root/prepare_new.sh"
      AVERMEDIA_TREE_HINT="$root/work-6.17/linux-hwe-6.17-6.17.0"
      AVERMEDIA_WORKDIR_HINT="$root/work-6.17"
      AVERMEDIA_LOCALVERSION_DEFAULT=$(avermedia_default_localversion_tag "$root")
      ;;
    legacy|legacy-6.8|6.8)
      AVERMEDIA_BUILD_PROFILE_RESOLVED="legacy-6.8"
      AVERMEDIA_PREPARE_SCRIPT=""
      AVERMEDIA_TREE_HINT="$root/work/linux-source-6.8.0"
      AVERMEDIA_WORKDIR_HINT="$root/work"
      AVERMEDIA_LOCALVERSION_DEFAULT=$(avermedia_default_localversion_tag "$root")
      ;;
    *)
      cat >&2 <<EOF
Unknown AVerMedia build profile: $profile

Supported profiles:
  current
  hwe-next
  stable-hwe
  legacy-6.8
EOF
      return 1
      ;;
  esac
}

avermedia_resolve_tree() {
  if [[ -n "${TREE_PATH:-}" ]]; then
    avermedia_normalize_path "$TREE_PATH"
    return 0
  fi

  if [[ -n "${AVERMEDIA_PREPARE_SCRIPT:-}" ]]; then
    if [[ "${DRY_RUN:-0}" == "1" && -d "${AVERMEDIA_TREE_HINT:-}" ]]; then
      printf '%s\n' "$AVERMEDIA_TREE_HINT"
      return 0
    fi

    "$AVERMEDIA_PREPARE_SCRIPT"
    return 0
  fi

  printf '%s\n' "$AVERMEDIA_TREE_HINT"
}

avermedia_resolve_workdir() {
  local tree=${1:-}

  if [[ -n "${WORKDIR:-}" ]]; then
    avermedia_normalize_path "$WORKDIR"
    return 0
  fi

  if [[ -n "$tree" ]]; then
    dirname -- "$(avermedia_normalize_path "$tree")"
    return 0
  fi

  printf '%s\n' "$AVERMEDIA_WORKDIR_HINT"
}

avermedia_resolve_config_source() {
  local config_source=${CONFIG_SOURCE:-"/boot/config-$(uname -r)"}
  avermedia_normalize_path "$config_source"
}

avermedia_resolve_pkgversion() {
  local tree=${1:-}
  local localversion_tag=${2:-}
  local tag_suffix running_pkgversion changelog_version meta_version

  if [[ -n "${KDEB_PKGVERSION:-}" ]]; then
    printf '%s\n' "$KDEB_PKGVERSION"
    return 0
  fi

  tag_suffix=${localversion_tag#-}

  if [[ "${AVERMEDIA_BUILD_PROFILE_RESOLVED:-}" == "hwe-next" &&
        "$(uname -r)" == *avermedia* ]]; then
    running_pkgversion=$(dpkg-query -W -f='${Version}\n' "linux-image-$(uname -r)" 2>/dev/null || true)
    if [[ -n "$running_pkgversion" && "$running_pkgversion" == *-1* ]]; then
      printf '%s-1%s\n' "${running_pkgversion%-1*}" "$tag_suffix"
      return 0
    fi
  fi

  if [[ "${AVERMEDIA_BUILD_PROFILE_RESOLVED:-}" == "hwe-stable" ]]; then
    meta_version=$(dpkg-query -W -f='${Version}\n' linux-image-generic-hwe-24.04 2>/dev/null || true)
    if [[ -n "$meta_version" ]]; then
      printf '%s-1%s\n' "$meta_version" "$tag_suffix"
      return 0
    fi
  fi

  if [[ -f "$tree/debian.master/changelog" ]]; then
    changelog_version=$(sed -n '1s/^[^(]*(\([^)]*\)).*/\1/p' "$tree/debian.master/changelog")
    if [[ -n "$changelog_version" ]]; then
      printf '%s-1%s\n' "$changelog_version" "$tag_suffix"
      return 0
    fi
  fi

  echo "Unable to resolve KDEB_PKGVERSION for tree: $tree" >&2
  return 1
}
