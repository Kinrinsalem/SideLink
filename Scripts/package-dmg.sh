#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
app_path="${1:-$project_root/Build/SideLink.app}"
output_path="${2:-$project_root/Build/SideLink-0.1.0.dmg}"
[[ -d "$app_path" ]] || { printf 'Build SideLink.app first.\n' >&2; exit 1; }
codesign --verify --deep --strict "$app_path"
staging_path="$(mktemp -d "${TMPDIR:-/tmp}/sidelink-dmg.XXXXXX")"
hybrid_path="${staging_path}.dmg"
trap 'rm -rf "$staging_path"; rm -f "$hybrid_path"' EXIT
ditto "$app_path" "$staging_path/SideLink.app"
ln -s /Applications "$staging_path/Applications"
cat > "$staging_path/Install SideLink.txt" <<'NOTES'
Install SideLink

1. Quit any running copy of SideLink.
2. Drag SideLink.app onto Applications. Replace an older copy if asked.
3. Eject this disk and open SideLink from Applications.
4. Click Connect and enable Screen Recording for SideLink when prompted.

Use the installed copy consistently. If macOS asks you to quit and reopen,
reopen the copy in Applications.

This developer preview is ad-hoc signed and is not notarized. If macOS blocks
it, use System Settings > Privacy & Security > Open Anyway only if you trust
this build. A rebuilt preview can require a new Screen Recording grant. If an
old grant is enabled but no longer works, remove that SideLink entry in Screen
Recording settings and add /Applications/SideLink.app again.

A DMG provides installation packaging; it does not grant screen access or
replace Developer ID signing and notarization.
NOTES
# makehybrid builds HFS+ without mounting an intermediate writable disk.
hdiutil makehybrid -hfs -hfs-volume-name SideLink -hfs-openfolder "$staging_path" -o "$hybrid_path" "$staging_path"
hdiutil convert "$hybrid_path" -format UDZO -ov -o "$output_path"
hdiutil verify "$output_path"
printf 'Installer: %s\n' "$output_path"
