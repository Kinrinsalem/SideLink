# SideLink cross-platform preview — 0.2.0

The Android receiver and Windows host use protocol 2, unchanged on the wire from
the Mac/iPad apps. There is no shared account, cloud relay or analytics service.
This is a local developer preview, not a verified production release.

## Install the preview

- **Android:** `Build/SideLink-Android-0.2.0-preview.apk`. Android 8.0/API 26 or
  newer; target API 35. Open the APK on the tablet and permit installation from
  that file source if Android asks. The APK has a persistent local preview
  signature, not a Play Store release identity. Keep `Build/Android/preview.keystore`
  backed up privately to install future preview updates without uninstalling.
- **Windows:** `Build/SideLink-Windows-0.2.0-preview.exe`. Self-contained Windows
  x64 app with .NET 10 and a separate FFmpeg encoder embedded. Windows 10/11 x64
  are the intended targets; they have not been run-tested. The executable is
  unsigned and Windows may show an unknown-publisher warning. Run it directly,
  or click **Install SideLink** to copy it into the current user's Programs
  directory and create a Start menu shortcut. No .NET installation is needed.
- **Mac:** rebuilt `Build/SideLink.app`. Select Wi-Fi for an Android tablet.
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

To uninstall the Windows app, quit it, delete `%LocalAppData%\Programs\SideLink`
and its Start menu shortcut, then optionally delete `%LocalAppData%\SideLink`
(downloaded setup and encoder cache). Remove the virtual driver separately.

## Connect

1. Put the computer and tablet on a LAN that allows device-to-device traffic.
2. Open the receiver and keep it in the foreground. Android automatically starts
   receiving and shows its six-character code and IPv4 address.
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
| Windows → iPad | C# ECDHE-PSK → Swift TLS | Passed using C# protocol on macOS | Pending; no Windows PC |
| Windows → Android | C# → Java ECDHE-PSK | Passed using C# protocol on macOS | Pending |

**The new cross-platform transport is Wi-Fi/LAN.** Existing Mac→iPad usbmux
transport remains. Windows Apple USB tunnelling and Android accessory/ADB USB
transport are not implemented. A USB tether/network interface can carry normal
IP traffic if both operating systems expose it, but that path is not tested or
certified. Do not interpret the Android UI's USB network wording as plug-and-play
USB accessory support.

The Windows app uses a native WinForms interface, a supported virtual display's
rectangle through FFmpeg gdigrab, and Media Foundation H.264 baseline encoding.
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

Third-party notices are in `ThirdParty/NOTICES.txt` and embedded in both apps.
Tap SideLink's heading on Android, or Notices in Windows. The external driver is
MIT licensed; FFmpeg is the LGPL build, invoked as a separate process. Before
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
