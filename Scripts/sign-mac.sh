#!/bin/bash
set -euo pipefail
app_path="${1:?Usage: sign-mac.sh /path/to/SideLink.app}"
signing_identity="${SIDELINK_SIGNING_IDENTITY:--}"
signing_options=(--force --sign "$signing_identity")
if [[ "$signing_identity" != "-" ]]; then
  signing_options+=(--options runtime --timestamp)
else
  printf 'Ad-hoc preview: rebuilt binaries may require Screen Recording consent again. Set SIDELINK_SIGNING_IDENTITY for consistent certificate signing.\n'
fi
# Sign Xcode's debug/preview libraries before sealing the containing app.
shopt -s nullglob
for library in "$app_path"/Contents/MacOS/*.dylib "$app_path"/Contents/Frameworks/*.dylib; do
  codesign "${signing_options[@]}" "$library"
done
codesign "${signing_options[@]}" "$app_path"
codesign --verify --deep --strict "$app_path"
