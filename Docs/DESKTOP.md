# Shared desktop preview — 0.3.0

This Electron preview targets macOS 13+ (Apple silicon and Intel) and Windows 11
Intel/AMD x64. The retained SwiftUI Mac target supports macOS 12.3.

Mac and Windows now use one Electron/React interface in `Desktop/`. It follows
the system appearance, uses the approved V1 icon and a bundled font, and keeps
the six-character pairing flow without a countdown. Native engines handle
capture, encoding, virtual displays, discovery and encryption.

## Build

Requires Node.js 22.12 or newer, Xcode for Mac helpers, and .NET 10 for the Windows
helper. Use the existing FFmpeg dependency described in CROSS_PLATFORM.md.

```sh
npm --prefix Desktop ci
Scripts/build-desktop-native.sh all
npm --prefix Desktop run build
npm --prefix Desktop test
npm --prefix Desktop run pack:win
npm --prefix Desktop run pack:mac
```

For slow networks, `python3 Scripts/download-desktop-runtime.py` downloads pinned
Electron archives with resumable ranges and verifies the checksums supplied by
the Electron package. `Scripts/package-desktop.sh` uses these archives, avoiding
the packager's download timeout. All generated files stay under `Build/`.

`Desktop/tests/ui-check.cjs` runs browser interaction/layout checks with an
explicit test fixture. Set CHROME_PATH to an installed Chrome executable, or
install Playwright's browser. Fixtures are excluded from the packaged app.

## First test

Use the Windows installer in `Build/Desktop/`, not the older native 0.2 EXE.
See WINDOWS_TEST.md for display-driver setup, Wi-Fi and USB pairing. Receivers
continue using protocol 2; no receiver rebuild is required by the new frontend.

Mac previews are ad-hoc signed, Windows previews are unsigned, and neither is a
store/notarized release. The shared Mac app has bundle ID `app.sidelink.desktop`;
a fresh Screen Recording grant may be necessary when moving from the SwiftUI app.
Keep the installed app in Applications. A stable release signing identity is
still needed to validate permission persistence across upgrades.

The installer includes the native engine and its runtime. Users do not need
Node.js, npm or a .NET SDK. Driver setup is an explicit separate action. The
Windows app does not install a driver silently or turn a physical screen into a
mirrored fallback.

## Verification boundary

Swift helpers compile for arm64/x86_64 and the C# helper publishes for win-x64.
Local tests cover the bridge command allowlist, fragmented JSON, helper shutdown,
USB plist framing/discovery/tunnel handling, and encrypted Swift/Java/C# exchanges.
The Mac helper starts, reports actual discovery state and exits on pipe closure.

Browser automation could not start Chromium in this execution environment. The
React production build succeeds, but visual and interactive window verification
must be completed in a normal desktop session. Windows driver/capture and
physical USB streaming remain device tests. Build success does not certify them.
