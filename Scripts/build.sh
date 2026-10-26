#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"
mkdir -p Build
case "${1:-mac}" in
  mac)
    xcodebuild -project SideLink.xcodeproj -scheme SideLink -configuration Debug -derivedDataPath Build/DerivedDataMac CODE_SIGNING_ALLOWED=NO build
    ditto Build/DerivedDataMac/Build/Products/Debug/SideLink.app Build/SideLink.app
    "$project_root/Scripts/sign-mac.sh" "$project_root/Build/SideLink.app"
    printf 'Mac preview: %s/Build/SideLink.app\n' "$project_root"
    ;;
  dmg)
    "$project_root/Scripts/build.sh" mac
    "$project_root/Scripts/package-dmg.sh"
    ;;
  ipad)
    xcodebuild -project SideLink.xcodeproj -scheme SideLinkReceiver -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath Build/DerivedDataIPad CODE_SIGNING_ALLOWED=NO build
    printf 'iPad compile check passed. Install through Xcode with your development team.\n'
    ;;
  *) printf 'Usage: %s [mac|ipad|dmg]\n' "$0" >&2; exit 2 ;;
esac
