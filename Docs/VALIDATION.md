# Validation — 2026-10-24

## Passed

- Xcode 27.1 Mac Debug build; Intel and Apple Silicon compilation.
- iPad Debug build for generic physical iOS destination, signing disabled.
- Eight XCTest protocol tests: fragmented/coalesced TCP, incomplete packets, oversized/zero lengths, unknown kinds, oversized control messages, pairing-key validation, handshake validation, quality dimensions and video configuration validation.
- Authenticated TLS loopback exchange using the production connection implementation.
- Incorrect pairing key cannot authenticate and the connection closes.

## Failed / unresolved runtime probes

- Private virtual display creation returned failure. A detected Objective-C class-name collision was fixed; display creation still failed afterwards.
- Hardware and software H.264 encoder initialization failed in this execution environment (final OSStatus -12903). No encode/decode round trip was validated.
- Xcode simulator service is unavailable/out of date in the execution environment; the iPad build was a device compile check, not a simulator run.

These results are not evidence of successful end-to-end streaming. Isolate the runtime failures by running the app on the intended Mac, then connect a signed receiver on a physical iPad. No screen recording permission was granted automatically and no desktop content was streamed during these tests.

## Mac launch / visual check

The packaged application passes ad-hoc code-signature verification. LaunchServices returned kLSNoExecutableErr despite the executable being present; direct launch aborted inside macOS application registration (`_RegisterApplication`) before the app UI initialized. The UI inspection tool also timed out. Visual layout and normal desktop launch therefore remain unverified. These results do not establish an application-code cause.

## Required device checks

- Real extended display registration/removal and window arrangement.
- Capture consent and only the intended virtual display being captured.
- USB-C device trust, cable removal, and retry; LAN discovery and manual address.
- Wrong key, revocation, foreground/background transitions, sleep/wake, repeated connection cycles.
- H.264 hardware/software operation and iPad rendering on the minimum OS/device matrix.
- Resolution, text legibility, sustained fps, measured latency, CPU/memory/thermal/battery behaviour.

## Native UI revision

- Mac and physical-device iPad schemes compile successfully after the native interface redesign.
- Refreshed Build/SideLink.app passes strict, deep code-signature verification.
- macOS 12.3 / iPadOS 15 deployment targets remain unchanged.
- Live visual inspection remains pending; the earlier runtime/simulator limitations still apply.
- This change does not resolve or revalidate the outstanding virtual-display, codec and physical-device streaming checks.

## Six-character pairing and timeout revision — 2026-10-25

- Mac and generic physical-device iPad Debug builds pass with signing disabled; existing signing settings were preserved.
- Ten protocol tests pass, including code normalization, long-key rejection, key derivation, expiry and attempt limits.
- Six native network checks pass: random code generation; matching and wrong codes over direct TLS; matching and wrong codes over the production USB loopback bridge; bounded timeout for an unresponsive handshake. Matching sessions assert negotiated cipher 0xCCAC.
- The bridge tests use local sockets in place of usbmuxd and a physical cable. They do not establish physical USB connectivity or end-to-end display streaming.
- Fixed queued USB cleanup lifetime and added listener startup/error handling. The receiver auto-starts and the host identifies USB, pairing and display startup separately.
- Both installed apps must be rebuilt for protocol 2. Protocol 1 long-key apps cannot pair with this version.
- The user's screenshots establish that the Mac UI can launch on their desktop. Earlier automation launch failures remain execution-environment observations.
- The cause of the reported physical-device timeout has not been reproduced. Retry with both updated apps and use the stage-specific error to isolate any remaining failure.

## Approved V1 icon — 2026-10-25

- Added platform-specific AppIcon catalogs for Mac and iPad using the original bright V1 design.
- Mac master has transparency; iPad master is opaque with a full-bleed background.
- Both Debug app builds pass; compiled icon assets and Info.plist icon references verified in each bundle.
- Updated Build/SideLink.app and verified its ad-hoc signature. Physical iPad installation remains a separate device-readiness check.

## Dock icon loading — 2026-10-25

- Confirmed the packaged app includes a readable AppIcon.icns and correct bundle icon references.
- Added an application delegate that loads AppIcon.icns directly from the running bundle and sets NSApplication.applicationIconImage after launch, avoiding dependency on a cached Dock icon for the running app.
- Mac Debug build passed and refreshed Build/SideLink.app passed strict code-signature verification.
- Live Dock appearance requires quitting the already-running copy and launching this updated build; it was not verified from the execution environment. The cached-icon explanation remains a hypothesis, not a reproduced root cause.

## Desktop reference UI — 2026-10-25

- Replaced the single-column settings page with the approved introduction/connection-card layout, six visual code boxes and prominent primary action.
- Follows system Light/Dark appearance; no timer is displayed. Preserved USB/Wi-Fi/Auto, fallback, device selectors, manual IP, quality, status, disconnect and transport switching.
- Uses a single native text field behind the code boxes; normalizes paste and typing to six uppercase alphanumeric characters. Visual code boxes are hidden from accessibility to avoid duplicate reading.
- Mac Debug build passed, including Intel and Apple Silicon compilation. Packaged Build/SideLink.app passes strict code-signature verification.
- Live window layout, keyboard interaction and VoiceOver have not been verified in the execution environment. No end-to-end streaming claim is made by this UI build.

## Permission flow and DMG — 2026-10-25

- Confirmed the current ad-hoc app's designated requirement is tied to code hashes. No valid code-signing identities were available in the session. Stable consent across rebuilt versions is not established.
- Screen Recording is still checked with CGPreflightScreenCaptureAccess; a persistent preference limits explicit CGRequestScreenCaptureAccess calls and never represents a granted permission. A Settings action is provided when access is missing.
- Mac Debug build passed. Nested debug/preview dylibs and the containing app are signed inside-out, and strict signature verification passed.
- Created Build/SideLink-0.1.0.dmg using an HFS+ staging image and compressed UDZO conversion; hdiutil checksum verification passed. Includes the app, an Applications symlink and installation notes.
- Permission persistence and Finder drag-install were not exercised on the user's desktop. No privacy database or system permission was modified.
