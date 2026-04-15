#!/usr/bin/env bash
set -euo pipefail

tree=${1:-}

if [[ -z "$tree" ]]; then
  echo "Usage: $0 /path/to/linux-source-tree" >&2
  exit 1
fi

if [[ ! -d "$tree" ]]; then
  echo "Source tree not found: $tree" >&2
  exit 1
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
patch_dir=${PATCH_DIR:-}

if [[ -z "$patch_dir" ]]; then
  case "$(basename "$tree")" in
    linux-hwe-6.17-*)
      if [[ -d "$script_dir/../patches-hwe-6.17" ]]; then
        patch_dir="$script_dir/../patches-hwe-6.17"
      fi
      ;;
  esac
fi

if [[ -z "$patch_dir" ]]; then
  patch_dir="$script_dir/../patches"
fi

patch_dir=$(cd -- "$patch_dir" && pwd)

shopt -s nullglob
patches=("$patch_dir"/*.patch)
shopt -u nullglob

if [[ ${#patches[@]} -eq 0 ]]; then
  echo "No patches found in $patch_dir" >&2
  exit 1
fi

patch_signature=$(sha256sum "${patches[@]}" | sha256sum | awk '{print $1}')
patch_stamp="$tree/.avermedia-patchset.$(basename "$patch_dir").sha256"
patch_state_dir="$tree/.avermedia-patches.$(basename "$patch_dir")"

patch_targets() {
  awk '/^\+\+\+ b\// { sub(/^\+\+\+ b\//, ""); print }' "$1"
}

patch_marker_lines() {
  awk '
    /^\+\+\+ / { next }
    /^\+/ {
      line = substr($0, 2)
      if (line ~ /^[[:space:]]*$/)
        next
      if (line ~ /^[[:space:]]*[{}()]+[[:space:]]*;?[[:space:]]*$/)
        next
      if (line ~ /^[[:space:]]*\/[/*]/)
        next
      if (line ~ /^[[:space:]]*\*/)
        next
      if (length(line) < 24)
        next
      print length(line) "\t" line
    }
  ' "$1" | sort -rn | cut -f2- | awk '!seen[$0]++' | head -n 3
}

patch_looks_applied() {
  local patch_file=${1:-}
  local source_tree=${2:-}
  local required=1
  local found=0
  local marker target
  local -a markers targets

  mapfile -t targets < <(patch_targets "$patch_file")
  if [[ ${#targets[@]} -eq 0 ]]; then
    return 1
  fi

  mapfile -t markers < <(patch_marker_lines "$patch_file")
  if [[ ${#markers[@]} -eq 0 ]]; then
    return 1
  fi

  if (( ${#markers[@]} >= 2 )); then
    required=2
  fi

  for marker in "${markers[@]}"; do
    for target in "${targets[@]}"; do
      if [[ -f "$source_tree/$target" ]] && grep -Fq -- "$marker" "$source_tree/$target"; then
        ((found++))
        break
      fi
    done
  done

  (( found >= required ))
}

if [[ -f "$patch_stamp" && "$(<"$patch_stamp")" == "$patch_signature" ]]; then
  echo "Patch set already applied: $patch_dir"
  exit 0
fi

echo "Using patch set: $patch_dir"
mkdir -p "$patch_state_dir"

for patch_file in "${patches[@]}"; do
  patch_name=$(basename "$patch_file")
  patch_hash=$(sha256sum "$patch_file" | awk '{print $1}')
  patch_state_file="$patch_state_dir/$patch_name.sha256"

  if [[ -f "$patch_state_file" && "$(<"$patch_state_file")" == "$patch_hash" ]] && \
     patch_looks_applied "$patch_file" "$tree"; then
    echo "Skipping $patch_name (recorded as applied)"
    continue
  fi

  if patch --forward --dry-run -d "$tree" -p1 < "$patch_file" >/dev/null 2>&1; then
    echo "Applying $patch_name"
    patch --forward -d "$tree" -p1 < "$patch_file"
    printf '%s\n' "$patch_hash" >"$patch_state_file"
    continue
  fi

  if patch --reverse --dry-run -d "$tree" -p1 < "$patch_file" >/dev/null 2>&1; then
    echo "Skipping $patch_name (already applied)"
    printf '%s\n' "$patch_hash" >"$patch_state_file"
    continue
  fi

  if patch_looks_applied "$patch_file" "$tree"; then
    echo "Skipping $patch_name (already present after overlapping follow-up changes)"
    printf '%s\n' "$patch_hash" >"$patch_state_file"
    continue
  fi

  echo "Patch $patch_name does not apply cleanly to $tree" >&2
  exit 1
done

printf '%s\n' "$patch_signature" >"$patch_stamp"

echo "All local patches applied to $tree"
