# SideLink — native developer preview

A Swift/SwiftUI Mac host and iPad receiver for an extended desktop without a shared Apple ID. A small Objective-C adapter isolates the private macOS virtual-display API.

**Status:** both app targets compile, all eight protocol tests pass, and local TLS pairing was verified with matching and incorrect keys. A real Mac-to-iPad streaming session has **not yet been verified**. The virtual-display and encoder probes failed in the execution environment; their runtime cause remains to be isolated on the actual devices.

## Open the project

Open **SideLink.xcodeproj** to work on the apps. **Package.swift is only for the shared protocol tests.**

- **SideLink** scheme: Mac host; macOS 12.3 deployment target, Intel and Apple Silicon build targets.
- **SideLinkReceiver** scheme: iPad receiver; iPadOS 15 deployment target, landscape orientation.
- **Build/SideLink.app**: local Mac preview, ad-hoc signed and not notarized. Its UI launch could not be verified in the execution environment; see Docs/VALIDATION.md.

Deployment targets are compatibility goals, not verified device support.

## Install and connect

1. Open SideLink.xcodeproj in Xcode. Select SideLinkReceiver, choose your own development team in Signing & Capabilities, and use a unique bundle identifier if required. Select a connected iPad and build/run. Complete device trust or Developer Mode setup if Xcode requests it.
2. Open the iPad app and tap **Start receiving**. Keep it in the foreground.
3. Open Build/SideLink.app on the Mac. Enter the iPad's 32-character pairing key. Spaces and hyphens are accepted. The key is stored in the iPad Keychain; the Mac keeps it only in memory in this preview. **New key** revokes the previous key.
4. Choose USB-C, Wi-Fi, or Auto. For USB, use a USB-C-to-USB-C data cable, unlock the iPad, and accept Trust This Computer. Refresh the USB list in the Mac app. For Wi-Fi, select the nearby iPad or enter its IP address; the LAN must permit device-to-device connections.
5. Click **Connect iPad**. Grant Screen Recording permission when requested, then quit/reopen the Mac app if required. Allow Local Network permission on both devices when prompted.
6. If streaming starts, arrange SideLink iPad in System Settings → Displays and drag a Mac window onto it. Control it using the Mac keyboard and pointer.

The connection protocol uses no Apple Account. Apple development signing may still be required to install the development app on your iPad.

## Modes

- Auto prefers the selected USB device at connection time, otherwise Wi-Fi.
- USB-C uses only the cable. Unplugging ends the session.
- Wi-Fi uses LAN discovery or the manually entered address.
- **Allow Wi-Fi fallback** works in Auto mode and is off by default.
- Select a different mode, then **Switch connection** to reconnect. This preview recreates the virtual display, so windows may move back to the Mac. Seamless migration is future work.
- USB-C-to-USB-C is the supported wired test configuration. The usbmux service does not prove connector type; this preview does not certify Lightning or adapter configurations.

## Build and test

Xcode with macOS/iOS SDKs is required. No dependencies are downloaded.

```sh
./Scripts/build.sh mac
./Scripts/build.sh ipad
./Scripts/test.sh protocol
./Scripts/test.sh native
```

The Mac build produces Build/SideLink.app. The iPad script performs an unsigned compile check; install through Xcode using your development team. Native tests use local sockets and media services but capture no screen.

`python3 Scripts/generate_project.py` regenerates the checked-in project and Info.plists. It overwrites project settings, so preserve local signing changes before regenerating. Normal builds do not regenerate the project.

## Limits of this preview

- Virtual-display creation uses private CoreGraphics APIs, may change with macOS updates, and prevents Mac App Store distribution.
- H.264 hardware encoding is preferred, with a software attempt if hardware initialization fails. Neither encoding path initialized successfully in the execution test environment.
- USB tunnelling, full display capture, iPad decoding, repeated reconnects, latency, thermal behaviour and older hardware still require physical-device verification.
- Pairing uses a 128-bit key, not QR pairing or a short numeric code.
- TLS 1.2 PSK with AES-128-GCM protects both transports. This initial cipher does not provide forward secrecy. There is no certificate-verification bypass, cloud relay, analytics or account service.
- One landscape iPad and one display. No audio, touch/Pencil forwarding, portrait switching, internet relay, or seamless USB hot-plug migration.
- The receiver stops on backgrounding and keeps the screen awake only while receiving.
- Received FPS counts frames admitted to the presentation queue, not physical display refresh or glass-to-glass latency.
- Windows and Android are future native adapters; they are not implemented here.

See Docs/ARCHITECTURE.md, Docs/PROTOCOL.md and Docs/VALIDATION.md.
