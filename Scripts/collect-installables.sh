#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"
mkdir -p installables
copy_installer() {
  [[ -s "$1" ]] || { printf 'Missing installer: %s\n' "$1" >&2; exit 1; }
  cp "$1" "installables/$2"
  cmp -s "$1" "installables/$2"
}
copy_installer Build/Desktop/SideLink-0.3.0-Mac-arm64.dmg 'Sidelink Mac Silicon.dmg'
copy_installer Build/Desktop/SideLink-0.3.0-Mac-x64.dmg 'Sidelink Intel mac.dmg'
copy_installer Build/Desktop/SideLink-0.3.0-Windows-x64-Setup.exe 'Sidelink Windows.exe'
copy_installer Build/SideLink-Android-0.3.3-preview.apk 'Sidelink reciever android mobile.apk'
printf 'Installers collected in %s/installables\n' "$project_root"
