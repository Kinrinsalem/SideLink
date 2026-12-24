# SideLink cross-platform preview — desktop 0.3.0 / Android receiver 0.3.3

The Android receiver and Windows host use protocol 2, unchanged on the wire from
the Mac/iPad apps. There is no shared account, cloud relay or analytics service.
This is a local developer preview, not a verified production release.

## Install the preview

- **Android:** `Build/SideLink-Android-0.3.3-preview.apk`. Android 8.0/API 26 or
  newer; target API 35. Open the APK on the tablet and permit installation from
  that file source if Android asks. The APK has a persistent local preview
  signature, not a Play Store release identity. Keep `Build/Android/preview.keystore`
  backed up privately to install future preview updates without uninstalling.
- **Windows:** `Build/Desktop/SideLink-0.3.0-Windows-x64-Setup.exe`. The shared
  Electron/React interface includes the native .NET display engine and encoder.
  Use the installer on Windows 11 Intel/AMD x64; no Node.js or .NET installation
  is needed. This is an unsigned developer preview.
- **Mac:** the shared desktop build is in `Build/Desktop/`. Choose the Apple
  silicon or Intel build for your Mac. The original SwiftUI app is retained in
  `Build/SideLink.app` for comparison during migration. Quit the old app before
  opening the new one. The new bundle identity can require a fresh Screen
  Recording grant. Permission persistence across updates still needs verification.
- **iPad:** install the SideLinkReceiver scheme through Xcode as before. Existing
  protocol-2 receiver builds can pair with the Windows host; the rebuilt receiver
  also uses computer-neutral wording.

The Windows EXE installs the app for the current user. It does **not** silently
install a display driver. Its **Set Up Extended Display** action downloads the
pinned official Virtual Display Driver 25.7.23 setup, verifies SHA-256, and opens
VDD Control. Choose Install there, approve Windows elevation if requested, and
choose **Extend these displays** in Windows Display Settings. Return to SideLink
and Refresh. A supported, active, non-primary virtual display must be present
before Connect is enabled in practice. Physical monitor mirroring is not a fallback.
The driver can require a restart or Microsoft's VC++ runtime on a clean PC.

Keep the virtual display non-primary. Drag a window into it after connecting.
The Windows virtual display is managed by its driver and remains present after
SideLink disconnects; disable it in Windows Display Settings or uninstall it
through VDD Control when no longer needed. SideLink stops streaming if the
selected display disappears or its layout changes.

To uninstall the shared Windows app, use Windows Settings → Apps → Installed
apps → SideLink → Uninstall. Optionally remove `%LocalAppData%\SideLink`
(downloaded setup, logs and encoder cache). Remove the virtual driver separately.
If you installed the old 0.2 native app manually, remove that old copy and its
shortcut separately so you do not accidentally launch the previous interface.

## Connect

1. Put the computer and tablet on a LAN that allows device-to-device traffic.
2. Open the receiver and keep it in the foreground. On Android, tap **Start
   Receiving**. The code is visible before starting; the IP address appears once
   the receiver is listening.
3. Select the nearby tablet on the computer, or enter that address manually.
4. Enter the current six-character code and Connect. Codes exclude 0, 1, I and O.
5. On Mac, grant Screen Recording if needed. On Windows, first complete virtual
   display setup above. Start with Compatibility quality on older tablets.

No microphone, camera, clipboard sharing, touch forwarding or audio streaming is
implemented. The computer's keyboard and pointer control its extended desktop.
Both new UIs follow system Light/Dark appearance and use the approved V1 icon.
Neither shows a pairing countdown.

## Transport and verification matrix

| Host → receiver | Network implementation | Protocol exchange tested locally | Physical display session |
|---|---|---|---|
| Mac → iPad | Existing Swift TLS | Existing native tests | Pending |
| Mac → Android | Swift TLS → Java ECDHE-PSK | Passed | Pending |
| Windows → iPad | C# ECDHE-PSK → Swift TLS | Passed using C# protocol on macOS | Pending on available Windows 11 x64 PC |
| Windows → Android | C# → Java ECDHE-PSK | Passed using C# protocol on macOS | Pending |

**Wi-Fi/LAN is implemented for every host/receiver combination.** Mac→iPad
USB uses the existing macOS usbmux transport. The 0.3 desktop adds Windows→iPad
USB through Apple's local device service on loopback port 27015. Install/open
Apple Devices, connect a USB-C data cable, unlock the iPad, accept Trust and keep
SideLink receiving. Choose USB-C and the device, then enter its current code.
The new Windows transport passed mock-service discovery/tunnel tests and the
C# TLS stream adapter passed a real Java TLS exchange. A physical Windows USB
session has **not** been verified. The 0.2 Windows build had no USB implementation;
it could not pair over the cable.

Android accessory/ADB USB transport remains unimplemented. Use Wi-Fi for Android.
An ordinary USB network interface can carry IP traffic if exposed by both systems,
but that configuration is not certified. Auto mode tries USB first; Wi-Fi retry
requires the fallback toggle and a selected network endpoint. Disconnect cancels
that retry. This reconnects a session; it is not seamless frame-preserving handoff.

Both desktop builds load the same React components, bundled Inter font and CSS
from `Desktop/`, with system Light/Dark appearance. Electron exposes a restricted
IPC bridge to native helpers: Swift on Mac and C# on Windows. The Windows engine
uses a supported virtual display's rectangle through FFmpeg gdigrab and Media
Foundation H.264 baseline encoding. The native WinForms frontend remains as a
legacy fallback, but the new installer opens the shared frontend.
The C# protocol layer has no Windows dependency and is exercised on this Mac.
Android uses native Android views, NSD service advertising, a foreground TCP
listener, Bouncy Castle TLS and MediaCodec H.264 decoding. It stops on backgrounding.
Decoder output drains independently of incoming packets, including a static
last frame. These media paths still require device validation.

## Security interoperability

All versions derive a 32-byte PSK with PBKDF2-HMAC-SHA256 (200,000 iterations),
use identity `SideLink-v2`, and require TLS 1.2 cipher `0xCCAC` on the new peers.
Java explicitly omits certificate-status extensions from its certificate-free
PSK ServerHello: Apple's TLS parser otherwise rejects the handshake with
`decode_error`. There is no plaintext or plain-PSK fallback in the new apps.
Android rotates disconnected codes after five minutes or five attempts, admits
one pending connection, and enforces a ten-second absolute handshake deadline.
See PROTOCOL.md for the short-code entropy and active-guessing limitations.

## Build again

Android build uses the Android SDK build-tools 36.0.0, an API 37 android.jar,
JDK 17+ (this build used Android Studio's JDK 25), and Bouncy Castle Java 1.83.
The Android app itself has minSdk 26 and targetSdk 35. The script downloads
pinned Bouncy Castle jars from Maven Central if absent. No Gradle install is needed.

```sh
./Scripts/build-android.sh
# Override JAVA_HOME, ANDROID_HOME, ANDROID_BUILD_TOOLS and ANDROID_JAR as needed.
```

Windows requires .NET SDK 10.0.100 or newer. Cross-compilation on macOS is enabled.
NuGet downloads BouncyCastle.Cryptography 2.6.2 and the Windows runtime/reference
packs. The FFmpeg binary must be placed at `Build/Dependencies/ffmpeg.exe` first:
use the BtbN LGPL Windows x64 FFmpeg 8.1 archive dated 2026-10-26. Its executable
SHA-256 must be
`866b788425174dd57a41da9938887aa6f6cd1826f0513aec6ec2969a9bba3486`.
The build intentionally refuses a different executable; do not substitute a
moving `latest` download without reviewing and updating the dependency pin.
The already downloaded archive is `Build/Dependencies/ffmpeg-windows.zip`.

```sh
DOTNET_BIN=/absolute/path/to/dotnet ./Scripts/build-windows.sh
DOTNET_BIN=/absolute/path/to/dotnet ./Scripts/test-cross-platform.sh
```

Environment overrides: `DOTNET_CLI_HOME`, `NUGET_PACKAGES`, `JAVA_HOME`. The test
runner compiles the actual shared Swift/Java/C# files, checks deterministic KDF
vectors, framing limits and fragmented Annex-B access units, then performs TLS
exchanges on temporary loopback ports. These checks do not capture the desktop.
Build logs and test results are in `Build/Validation`.

## Distribution

SideLink's [MIT license](../LICENSE) is bundled with new builds. The desktop
packages include [desktop notices](../ThirdParty/NOTICES.txt) and the APK
includes [Android notices](../Android/assets/THIRD-PARTY-NOTICES.txt).
Tap SideLink's heading on Android to read its third-party notices. The external
driver uses MIT. Windows runs the LGPL build of FFmpeg as a separate process. Before
public distribution, finalize release signing, archive corresponding FFmpeg and
linked dependency sources/build recipes alongside the binary, and complete the
physical-device test matrix. No production installer or driver certification is
claimed by these preview artifacts.

## Primary references

- [Microsoft indirect display driver model](https://learn.microsoft.com/windows-hardware/drivers/display/indirect-display-driver-model-overview)
- [Virtual Display Driver official release](https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/tag/25.7.23)
- [Android MediaCodec](https://developer.android.com/reference/android/media/MediaCodec)
- [Bouncy Castle Java TLS](https://downloads.bouncycastle.org/java/docs/bctls-jdk18on-javadoc/org/bouncycastle/tls/PSKTlsServer.html)
- [FFmpeg Media Foundation encoder](https://github.com/FFmpeg/FFmpeg/blob/n8.1/libavcodec/mfenc.c)
- [FFmpeg Windows build recipes](https://github.com/BtbN/FFmpeg-Builds)

## First Windows hardware test

The available test PC is Windows 11 on Intel/AMD. Physical testing remains pending
until the user runs the EXE on that PC; this build was cross-compiled on macOS.
Follow `Docs/WINDOWS_TEST.md`. Use Compatibility quality for the first session.
The Windows footer now has Diagnostics → Copy Diagnostics. Logs are local at
`%LocalAppData%\SideLink\Logs\SideLink.log`, capped at roughly 1 MiB plus one
previous file. They contain OS/runtime versions, display geometry, connection
stages and errors. They do not record pairing codes, peer names or screen data;
they are never uploaded automatically. Review them before sharing.


## Installer filenames

Run `Scripts/collect-installables.sh` after building to collect the current
artifacts in the project-root `installables/` directory:

- `Sidelink Mac Silicon.dmg`
- `Sidelink Intel mac.dmg`
- `Sidelink Windows.exe`
- `Sidelink reciever android mobile.apk`

Android 0.3.3 follows the supplied mobile reference: a tablet illustration,
left-side introduction and status, right-side pairing card, Copy Code inside the
code panel, one Start/Stop Receiving button and a New Pairing Code link. It uses
system Light/Dark appearance and no countdown. Smaller windows stack the panels
and scroll. Android accessory USB remains unavailable; the app describes Wi-Fi.
