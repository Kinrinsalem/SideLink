# SideLink — native developer preview

Native Mac and Windows hosts, with iPad and Android receivers, for an extended desktop without a shared account. A small Objective-C adapter isolates the private macOS virtual-display API.

**Status:** both app targets compile, all ten protocol tests and six local network checks pass, including six-character pairing through the USB bridge and incorrect-code rejection. A real Mac-to-iPad streaming session has **not yet been verified**. The virtual-display and encoder probes failed in the execution environment; their runtime cause remains to be isolated on the actual devices.

## Android and Windows preview

Installable preview builds are in `Build/SideLink-Android-0.2.0-preview.apk` and
`Build/SideLink-Windows-0.2.0-preview.exe`. The new cross-platform connections use
Wi-Fi/LAN. Local Swift↔Java, C#↔Swift and C#↔Java TLS interoperability checks pass;
physical decoding, Windows capture/driver operation and end-to-end display
sessions remain unverified. See [installation, compatibility and build instructions](Docs/CROSS_PLATFORM.md).

## Open the project

Open **SideLink.xcodeproj** to work on the apps. **Package.swift is only for the shared protocol tests.**

- **SideLink** scheme: Mac host; macOS 12.3 deployment target, Intel and Apple Silicon build targets.
- **SideLinkReceiver** scheme: iPad receiver; iPadOS 15 deployment target, landscape orientation.
- **Build/SideLink.app**: local Mac preview, ad-hoc signed and not notarized. Its UI launch could not be verified in the execution environment; see Docs/VALIDATION.md.

Deployment targets are compatibility goals, not verified device support.

## Install and connect

1. Open SideLink.xcodeproj in Xcode. Select SideLinkReceiver, choose your own development team in Signing & Capabilities, and use a unique bundle identifier if required. Select a connected iPad and build/run. Complete device trust or Developer Mode setup if Xcode requests it.
2. Open the updated iPad app; receiving starts automatically. Keep it in the foreground.
3. Open Build/SideLink.app on the Mac. Enter the iPad's six-character pairing code, for example K7M4QX. Case, spaces and hyphens are ignored. Codes refresh after five minutes while disconnected, or after five unsuccessful attempts. **New Pairing Code** revokes the previous code. Rebuild both apps: old long-key versions are incompatible.
4. Choose USB-C, Wi-Fi, or Auto. For USB, use a USB-C-to-USB-C data cable, unlock the iPad, and accept Trust This Computer. Refresh the USB list in the Mac app. For Wi-Fi, select the nearby iPad or enter its IP address; the LAN must permit device-to-device connections.
5. Click **Connect iPad**. Grant Screen Recording permission when requested, then quit/reopen the Mac app if required. Allow Local Network permission on both devices when prompted.
6. If streaming starts, arrange SideLink iPad in System Settings → Displays and drag a Mac window onto it. Control it using the Mac keyboard and pointer.

The connection protocol uses no Apple Account. Apple development signing may still be required to install the development app on your iPad.

## Mac installer and Screen Recording

Open `Build/SideLink-0.1.0.dmg`, quit SideLink, drag the app to Applications, eject the disk, and run `/Applications/SideLink.app`. Use that installed copy consistently.

SideLink checks the real macOS Screen Recording permission every time you connect. It remembers requesting permission, so subsequent attempts show an **Open Screen Recording Settings** action instead of explicitly requesting again. This preference does not grant or bypass permission. Follow macOS's quit/reopen instruction after enabling access. If an old entry is enabled but no longer matches a rebuilt app, remove that entry and add the installed app again.

The provided preview is ad-hoc signed and not notarized. Its code identity changes across rebuilds, which can invalidate an earlier privacy grant. A stable signing certificate is needed for consistent identity across updates; macOS can still require consent again under its own policies. No valid signing identity was available to the build session.

To rebuild and package: `./Scripts/build.sh dmg`. To package the existing app without rebuilding: `./Scripts/package-dmg.sh`. For certificate signing, set `SIDELINK_SIGNING_IDENTITY` to an available code-signing identity before building. Public distribution additionally requires appropriate Developer ID signing and notarization; this script does not notarize.

## Modes

- Auto prefers the selected USB device at connection time, otherwise Wi-Fi.
- USB-C uses only the cable. Unplugging ends the session.
- Wi-Fi uses LAN discovery or the manually entered address.
- **Allow Wi-Fi fallback** works in Auto mode and is off by default.
- Select a different mode, then **Switch connection** to reconnect. This preview recreates the virtual display, so windows may move back to the Mac. Seamless migration is future work.
- USB-C-to-USB-C is the supported wired test configuration. The usbmux service does not prove connector type; this preview does not certify Lightning or adapter configurations.

## Build and test

The Apple targets require Xcode with macOS/iOS SDKs and download no dependencies. Android and Windows toolchains/dependencies are documented in Docs/CROSS_PLATFORM.md.

```sh
./Scripts/build.sh mac
./Scripts/build.sh ipad
./Scripts/test.sh protocol
./Scripts/test.sh network
./Scripts/test.sh native
```

The Mac build produces Build/SideLink.app. The iPad script performs an unsigned compile check; install through Xcode using your development team. Native tests use local sockets and media services but capture no screen.

`python3 Scripts/generate_project.py` regenerates the checked-in project and Info.plists. It overwrites project settings, so preserve local signing changes before regenerating. Normal builds do not regenerate the project.

## Limits of this preview

- Virtual-display creation uses private CoreGraphics APIs, may change with macOS updates, and prevents Mac App Store distribution.
- H.264 hardware encoding is preferred, with a software attempt if hardware initialization fails. Neither encoding path initialized successfully in the execution test environment.
- USB tunnelling, full display capture, iPad decoding, repeated reconnects, latency, thermal behaviour and older hardware still require physical-device verification.
- Pairing uses a temporary six-character code and TLS 1.2 ECDHE-PSK with ChaCha20-Poly1305 on both transports. Codes have 30 bits of entropy; PBKDF2 slows guessing but does not increase that entropy. This is not an audited PAKE implementation; see Docs/PROTOCOL.md for limitations.
- There is no certificate-verification bypass, cloud relay, analytics or account service.
- One landscape iPad and one display. No audio, touch/Pencil forwarding, portrait switching, internet relay, or seamless USB hot-plug migration.
- The receiver stops on backgrounding and keeps the screen awake only while receiving.
- Received FPS counts frames admitted to the presentation queue, not physical display refresh or glass-to-glass latency.
- Windows and Android are implemented as preview adapters. New cross-platform USB transports and physical-device validation are pending.

See Docs/ARCHITECTURE.md, Docs/PROTOCOL.md and Docs/VALIDATION.md.
