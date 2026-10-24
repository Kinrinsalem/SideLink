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
