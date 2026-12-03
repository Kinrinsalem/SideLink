#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"
mkdir -p Build/DesktopNative Build/ModuleCache Desktop/native/mac/arm64 Desktop/native/mac/x64 Desktop/native/win
if [[ "${1:-all}" != win ]]; then
  for cpu in arm64 x86_64; do
    folder="$cpu"; [[ "$cpu" == x86_64 ]] && folder=x64
    xcrun clang -arch "$cpu" -mmacosx-version-min=12.3 -fobjc-arc -c Mac/VirtualDisplay.m -o "Build/DesktopNative/VirtualDisplay-$cpu.o"
    xcrun swiftc -swift-version 5 -parse-as-library -O -target "$cpu-apple-macosx12.3" -module-cache-path Build/ModuleCache -import-objc-header Mac/VirtualDisplay.h Shared/WireProtocol.swift Shared/SecureConnection.swift Mac/USBTransport.swift Mac/DisplayCapture.swift Mac/VideoEncoder.swift Mac/HostModel.swift Mac/DesktopBridge/Engine.swift "Build/DesktopNative/VirtualDisplay-$cpu.o" -o "Desktop/native/mac/$folder/SideLinkEngine"
    codesign --force --sign - "Desktop/native/mac/$folder/SideLinkEngine"
  done
fi
if [[ "${1:-all}" != mac ]]; then
  DOTNET_BIN="${DOTNET_BIN:-dotnet}" Scripts/build-windows.sh
  cp Build/Windows/publish/SideLink.exe Desktop/native/win/SideLink.exe
fi
