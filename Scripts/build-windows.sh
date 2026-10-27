#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"
dotnet_bin="${DOTNET_BIN:-dotnet}"
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
export DOTNET_CLI_HOME="${DOTNET_CLI_HOME:-$project_root/Build/DotNetHome}"
export NUGET_PACKAGES="${NUGET_PACKAGES:-$project_root/Build/NuGet}"
mkdir -p Build/Dependencies Build/Windows/publish
if [[ ! -s Build/Dependencies/ffmpeg.exe ]]; then
  echo 'Missing pinned Windows FFmpeg binary. See Docs/CROSS_PLATFORM.md for dependency setup.' >&2
  exit 1
fi
expected='866b788425174dd57a41da9938887aa6f6cd1826f0513aec6ec2969a9bba3486'
actual="$(shasum -a 256 Build/Dependencies/ffmpeg.exe | cut -d' ' -f1)"
if [[ "$actual" != "$expected" ]]; then echo 'FFmpeg checksum mismatch.' >&2; exit 1; fi
"$dotnet_bin" publish Windows/SideLink.Windows/SideLink.Windows.csproj -c Release -r win-x64 -o Build/Windows/publish
cp Build/Windows/publish/SideLink.exe Build/SideLink-Windows-0.2.0-preview.exe
file Build/SideLink-Windows-0.2.0-preview.exe
