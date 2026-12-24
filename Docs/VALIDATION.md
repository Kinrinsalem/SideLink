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


## Android and Windows preview — 2026-10-27

- Android APK builds for minSdk 26 / targetSdk 35; APK v2 and v3 signature verification passes.
- Windows x64 self-contained EXE cross-compiles successfully with .NET SDK 10.0.100.
- Updated Mac and generic iPad targets compile successfully; all ten Swift protocol tests pass.
- Production Java and C# code passes normalization, deterministic PBKDF2, malformed framing and AVCC/fragmented Annex-B checks.
- Real TLS 1.2 ECDHE-PSK exchanges pass for Swift host → Java receiver, C# host → Java receiver, and C# host → Swift receiver, including a 100 KB payload. C#/Java wrong-code authentication is rejected.
- Fixed the Java server's certificate-status extension advertisement, which caused Apple's PSK parser to reject ServerHello. Tested without reducing the required cipher suite.
- Android decoder output drains independently of packet arrival. Absolute handshake and incomplete-packet idle deadlines are implemented. These Android media/lifecycle paths have not been run-tested.
- Android emulator startup did not complete in this environment; no Android UI or hardware decode result is claimed.
- A Windows 11 Intel/AMD test PC is now available to the user. Its driver, UI, capture/encoder, LAN discovery and Windows → iPad display session are **pending user execution**, not passed.
- Windows preview includes local rotating diagnostic logs and a Copy Diagnostics action. No screen content or pairing codes are intentionally logged. The EXE remains unsigned.
- New cross-platform transport is Wi-Fi/LAN. Windows Apple USB tunnelling and Android USB accessory transport remain unimplemented.

Logs: `Build/Validation/cross-platform.log`, `windows-build.log`, `android-build.log`,
`swift-protocol.log`, `mac-cross-platform-build.log`, `ipad-cross-platform-build.log`.
Hardware test steps: [WINDOWS_TEST.md](WINDOWS_TEST.md).

## Shared Electron desktop preview — 2026-10-29

- React/Vite production build and three Node bridge tests pass. Tests cover
  command validation/allowlisting, fragmented pipe messages, native command
  responses, EOF shutdown and helper failure propagation.
- Swift desktop helpers compile for arm64 and x86_64. The arm64 helper starts,
  emits actual discovery state, answers Refresh and exits cleanly on stdin EOF.
- The C# headless helper publishes for win-x64. Windows→iPad USB is now implemented;
  tests cover USB-only discovery, fragmented plist replies, port byte order,
  a bidirectional tunnel, disappeared devices and oversized-response rejection.
- Cross-platform protocol suite passes: Java/C# framing/KDF; Swift→Java,
  C#→Java and C#→Swift encrypted 100 KB exchanges; C# TLS over a supplied tunnel
  socket; wrong-code rejection. A mocked USB service is not a physical USB test.
- Windows NSIS installer builds with bundled native helper, correct SideLink
  icon/version resources, local renderer/preload/main code and third-party notices.
  No test fixtures are included in app.asar. Windows execution remains unverified.
- Apple silicon and Intel DMGs build, pass strict deep signature verification
  and hdiutil checksum verification. Electron reports macOS 13.0 minimum.
- Chromium UI automation and packaged Electron automation failed to launch in
  this execution environment. No successful visual/interactive window validation
  is claimed. Tests and logs are in Desktop/tests and Build/Validation.
- Physical display streaming, Apple Devices USB service compatibility, Windows
  driver setup, reconnect behavior and macOS permission persistence remain tests
  on the user's machines. The native 0.2 frontend had no Windows USB transport.


## Android mobile reference UI and installer collection — 2026-10-31

- Rebuilt Android setup to follow the supplied tablet screenshot, with an
  outlined tablet hero, two-column landscape layout, left-aligned card header,
  Copy Code inside the pairing panel and a single prominent receiving button.
  The small-screen layout stacks and scrolls; system appearance selects the
  palette and matching native dialog theme. No pairing countdown is shown.
- Added explicit Start/Stop Receiving. The initial displayed code is passed to
  the receiver and used to derive its TLS key; automatic code rotation while
  listening remains unchanged. A receiver startup failure restores Start
  Receiving. Backgrounding stops the receiver and invalidates queued UI events.
- APK versionCode 2 / 0.3.1-preview compiles, aligns and verifies with v2/v3
  signatures. Its signer SHA-256 matches the earlier APK, allowing an update.
  Inspected the APK for the bundled valid Inter variable TrueType font, license,
  compiled classes, API 26 minimum and API 35 target.
- Local ADB starts, but the isolated Android emulator exits with status 132
  before boot. No Android visual/device streaming test is claimed.
- The three desktop installers are unchanged copies of the verified 0.3.0
  artifacts. The rebuilt Android APK and all desktop installers are collected
  under the exact requested names by Scripts/collect-installables.sh.

## Android receiver 0.3.2-preview (versionCode 3)

- Android Studio Device Manager launched Sidelink Tab, a Pixel Tablet profile
  running Android 17 (API 37.0, ARM64, 2560 × 1600). This worked after the
  earlier headless command failed. Launch the profile in Studio for retesting.
- Installed 0.3.1 and updated to 0.3.2 in place. Verified APK v2/v3 signatures,
  both system appearances, Start/Stop Receiving and a new six-character code.
- Forwarded a temporary local ADB port to receiver port 9847. The receiver
  rejected an incorrect code. Test clients using the Windows C# protocol library
  on macOS and the Mac Swift connection sources each sent 180 H.264 test frames
  at 960 × 600. The receiver acknowledged all frames and displayed both streams.
  After each explicit stop it showed Ready to reconnect and its IP addresses.
- Screenshots in Build/Validation include android-032-dark.png, android-032-light.png,
  windows-protocol-final.png and mac-protocol-final.png. No physical Wi-Fi
  discovery, USB, desktop capture, Windows runtime, virtual display driver or
  physical tablet performance was tested by this exercise.

## Copy Code feedback — Android 0.3.3-preview (versionCode 4) and iPad

- Updated the Sidelink Tab Android 17 emulator in place. Verified that the
  Copy Code text stays fixed and the icon changes to a checkmark for 1.8
  seconds. Repeating the tap restarts the interval. The button matched its
  original screenshot after both single and repeated taps.
- The unsigned iPad receiver build succeeded for a generic iOS device.
  The iPad behavior still needs an on-device check.
