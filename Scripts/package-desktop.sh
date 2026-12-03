#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root/Desktop"
export ELECTRON_BUILDER_CACHE="$project_root/Build/ElectronBuilderCache"
export CSC_IDENTITY_AUTO_DISCOVERY=false
npm run build
node node_modules/electron-builder/cli.js --win nsis --x64 --config.electronDist="$project_root/Build/ElectronArchives"
node node_modules/electron-builder/cli.js --mac dir --arm64 --x64 --config.electronDist="$project_root/Build/ElectronArchives"

for variant in arm64 x64; do
  folder=mac-arm64; [[ "$variant" == x64 ]] && folder=mac
  codesign --force --deep --sign - "$project_root/Build/Desktop/$folder/SideLink.app"
  "$project_root/Scripts/package-dmg.sh" "$project_root/Build/Desktop/$folder/SideLink.app" "$project_root/Build/Desktop/SideLink-0.3.0-Mac-$variant.dmg"
done
