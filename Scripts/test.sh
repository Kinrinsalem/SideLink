#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"
mkdir -p Build/ModuleCache
export CLANG_MODULE_CACHE_PATH="$project_root/Build/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$project_root/Build/ModuleCache"
case "${1:-protocol}" in
  protocol) swift test --scratch-path Build/ProtocolTests ;;
  native)
    xcrun swiftc -swift-version 5 -module-cache-path Build/ModuleCache Shared/WireProtocol.swift Shared/SecureConnection.swift Mac/VideoEncoder.swift Tests/NativeSmoke/main.swift -o Build/native-smoke
    Build/native-smoke
    ;;
  *) printf 'Usage: %s [protocol|native]\n' "$0" >&2; exit 2 ;;
esac
