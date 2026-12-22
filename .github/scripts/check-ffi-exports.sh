#!/bin/bash
# Fails unless every native function Dart looks up by name survived the archive's
# strip: each one a dSYM lists must be exported by the binary with the same UUID.
# Only an archive strips, so a plain `flutter build` can't show the loss.
#
# Usage: check-ffi-exports.sh <path to .xcarchive>
set -euo pipefail

archive=${1:?usage: check-ffi-exports.sh <path to .xcarchive>}
# ffigen's names behind a per-package prefix, which regenerating can change.
functions='^_+[[:alnum:]]+_(wrapListenerBlock|wrapBlockingBlock|protocolTrampoline)_[[:alnum:]]+$'
# Swift mangles a module as its length and name: marks the dSYM with the plugin.
module=mapkit_flutter
plugin_module="${#module}$module"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ffi_functions() {
  nm -gU -arch "$1" "$2" 2>/dev/null | awk '{ print $NF }' | { grep -E "$functions" || true; } | sort -u
}

find "$archive/Products" -type f -perm +111 -exec dwarfdump --uuid {} + 2>/dev/null >"$work/binaries" || true

status=0
plugin_functions=0
while IFS= read -r dwarf; do
  while read -r _ uuid arch _; do
    arch=${arch//[()]/}
    ffi_functions "$arch" "$dwarf" >"$work/expected"
    count=$(wc -l <"$work/expected" | tr -d ' ')
    [ "$count" -eq 0 ] && continue
    binary=$(sed -n "s/^UUID: $uuid ([^)]*) //p" "$work/binaries" | head -1)
    if [ -z "$binary" ]; then
      echo "::error::no archived binary has the UUID of $dwarf ($arch)"
      status=1
      continue
    fi
    ffi_functions "$arch" "$binary" >"$work/exported"
    missing=$(comm -23 "$work/expected" "$work/exported")
    lost=$(printf '%s' "$missing" | grep -c '' || true)
    echo "${binary#"$archive"/} ($arch): $((count - lost))/$count FFI functions exported"
    if [ "$lost" -gt 0 ]; then
      printf '%s\n' "$missing" | sed 's/^/  missing /'
      echo "::error::strip removed $lost of $count FFI functions from ${binary##*/} ($arch)"
      status=1
    fi
    if [ "$(nm -arch "$arch" "$dwarf" 2>/dev/null | grep -c "$plugin_module")" -gt 0 ]; then
      plugin_functions=$((plugin_functions + count))
    fi
  done < <(dwarfdump --uuid "$dwarf")
done < <(find "$archive/dSYMs" -path '*/Contents/Resources/DWARF/*' -type f)

if [ "$plugin_functions" -eq 0 ]; then
  echo "::error::no dSYM in $archive holds mapkit_flutter's FFI functions"
  status=1
fi
exit $status
