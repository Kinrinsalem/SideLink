#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"
java_path="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
export JAVA_HOME="$java_path"
export DOTNET_BIN="${DOTNET_BIN:-dotnet}"
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_CLI_HOME="${DOTNET_CLI_HOME:-$project_root/Build/DotNetHome}"
export NUGET_PACKAGES="${NUGET_PACKAGES:-$project_root/Build/NuGet}"
mkdir -p Build/CrossPlatform/java Build/ModuleCache
"$java_path/bin/javac" -cp 'Build/Dependencies/*' -d Build/CrossPlatform/java Android/src/app/sidelink/receiver/Wire.java Android/src/app/sidelink/receiver/PairingTls.java Tests/CrossPlatform/Java/Interop.java
xcrun swiftc -swift-version 5 -module-cache-path Build/ModuleCache Shared/WireProtocol.swift Shared/SecureConnection.swift Tests/CrossPlatform/Swift/main.swift -o Build/CrossPlatform/swift-interop
"$DOTNET_BIN" build Tests/CrossPlatform/DotNet/Interop.csproj
python3 Scripts/test-cross-platform.py
