# Architecture

| Module | Responsibility |
| --- | --- |
| Mac/HostModel.swift | Session lifecycle, discovery, mode selection, fallback and cleanup |
| Mac/VirtualDisplay.m | Runtime private-API lookup and virtual display lifetime |
| Mac/DisplayCapture.swift | ScreenCaptureKit capture of only the created display |
| Mac/VideoEncoder.swift | VideoToolbox H.264, hardware preference and software fallback |
| Mac/USBTransport.swift | USB-only usbmux enumeration and ciphertext forwarding |
| Shared/SecureConnection.swift | TLS, framed messages, heartbeat and timeout |
| Shared/WireProtocol.swift | Versioning, validation, message limits and quality presets |
| Shared/VideoRenderer.swift | Native H.264 sample creation and presentation |
| iPad/ReceiverModel.swift | Listening, expiring pairing code, admission control and foreground lifecycle |

Pipeline: virtual display → ScreenCaptureKit → VideoToolbox → encrypted stream → iPad sample buffers → AVSampleBufferDisplayLayer.

Wi-Fi uses TCP. USB carries the same TLS session through macOS usbmuxd to the iPad's listening port. A loopback adapter forwards ciphertext; it does not terminate TLS.

Pairing uses a six-character in-memory code with a five-minute disconnected lifetime and five-attempt limit. The receiver starts listening when its setup view opens. USB setup, TLS pairing and display startup have separate progress messages and deadlines. See PROTOCOL.md for the short-code threat model.

The sender limits outstanding video frames to two. It skips capture frames before encoding when the window is full, preserving compressed-frame dependencies. The receiver acknowledges after enqueueing in the presentation layer. This bounds application queues but is not a latency guarantee.

Compatibility caps the longest edge at 1280/30 fps, Balanced at 1920/30 fps, Smooth at 1920/60 fps. Output uses even landscape dimensions, SDR H.264 Baseline and no frame reordering. Hardware and actual sustained frame rate need measurement.

## Next milestones

1. Run on a real Mac and iPad: isolate display/encoder initialization, validate capture permission, USB trust, both transports and native decoding.
2. Test cable unplug, denied permission, wrong code, sleep/wake, backgrounding, repeated reconnects and app quit.
3. Measure end-to-end latency, memory, CPU, thermals and battery use on an Intel Mac and older iPad before declaring support.
4. Add audited PAKE or authenticated QR pairing, per-host remembered trust/revocation and seamless transport migration.
5. Implement Android receiver with Kotlin/MediaCodec. Android USB needs its own transport; usbmuxd is Apple-specific.
6. Add Windows receiver, then Windows host with an Indirect Display Driver, signing and installer.

A browser receiver would require another transport such as WebRTC; browsers cannot consume this raw TLS socket protocol directly.

## API references

Code was written for this project. Private API signatures were checked against Khaos Tian / Stengo DeskPad's interface:
https://github.com/Stengo/DeskPad/blob/main/DeskPad/CGVirtualDisplayPrivate.h

USB service behaviour and protocol reference:
https://github.com/libimobiledevice/libusbmuxd

No OpenDisplay source or third-party binaries are included.


## Cross-platform adapters — 2026-10-27

`Android/` implements the native Java receiver with NSD, Bouncy Castle ECDHE-PSK and MediaCodec. `Windows/SideLink.Protocol` implements portable C# framing, KDF, TLS, mDNS discovery and Annex-B conversion; `Windows/SideLink.Windows` implements the native host UI, virtual-display setup and capture/encode process. The adapters share protocol 2 with the Swift targets. See [CROSS_PLATFORM.md](CROSS_PLATFORM.md) for the implementation and verification matrix; new transport support is LAN only.

## Shared desktop interface — 0.3.0

`Desktop/src` is the single React UI for Mac and Windows: layout, code entry,
connection choices, statuses, options and system appearance. `Desktop/electron`
loads only packaged local content and exposes bounded, allowlisted IPC commands.
The renderer has no Node integration, arbitrary process launch, remote content,
or direct access to pairing sockets. A preload bridge invokes the main process.

The main process owns one native helper and exchanges newline-delimited JSON
commands/results/state over inherited pipes. Pairing codes stay in memory and
are never logged. Native helpers are packaged by architecture under Resources.
`Mac/DesktopBridge/Engine.swift` adapts HostModel; Windows `DesktopBridge.cs`
adapts HostSession, Discovery, virtual display setup and UsbMux. Native capture,
encoding and encryption remain outside Chromium. EOF closes the session; the
parent bounds helper shutdown to three seconds.

Windows→iPad USB is implemented in `SideLink.Protocol/UsbMux.cs`. It enumerates
USB-only devices through Apple's Windows service, revalidates device identity,
opens port 9847 and hands the tunnel stream to the existing TLS client. It needs
Apple Devices and physical testing. Android has no equivalent accessory transport
in this preview. See CROSS_PLATFORM.md for the current verification matrix.
