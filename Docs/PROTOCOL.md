# SideLink protocol 2

The receiver listens on TCP 9847 and advertises `_sidelink._tcp`. The Mac connects over LAN or a USB tunnel. No key is advertised. One authenticated sender and at most two pending handshakes are admitted.

## Authentication

TLS 1.2; identity `SideLink-v2`; cipher suite 0xCCAC (`TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256`). There is no plain-PSK fallback. Application messages follow authentication. USB carries the same encrypted session.

The receiver generates six random characters from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (30 bits of entropy). Input is case-insensitive and ignores whitespace and hyphens. PBKDF2-HMAC-SHA256 with 200,000 iterations, salt `SideLink-pairing-v2`, derives the 32-byte TLS PSK. Derivation does not add entropy. Codes exist only in memory, refresh after 300 seconds while disconnected, and admit five connection attempts per code. An authenticated session continues through expiry; disconnecting allows rotation. Two handshakes may be pending at once.

ECDHE protects session secrets against passive traffic capture and provides forward secrecy, but this is not PAKE. A malicious active endpoint can obtain material for offline guessing of a short code. Expiry, derivation cost and admission limits mitigate risk but do not eliminate it. An audited PAKE or authenticated QR bootstrap remains a security milestone. Protocol 1 apps must be upgraded on both devices.

## Messages

Four-byte unsigned big-endian body length, one-byte kind, then payload. Body length includes kind and must be 1...4,194,304 bytes. Control payloads are at most 32,768 bytes. TCP chunks may split or combine messages. Invalid lengths, types, versions and dimensions close the session.

| Kind | Value | Direction | Payload |
| --- | --- | --- | --- |
| hello | 1 | receiver → host | JSON: version=2, name, width, height |
| format | 2 | host → receiver | JSON: width, height, sps, pps (base64 Data) |
| video | 3 | host → receiver | One H.264 AVCC access unit; four-byte NAL lengths |
| acknowledgement | 4 | receiver → host | Empty, one frame entered the presentation queue |
| ping | 5 | either | Empty |
| pong | 6 | either | Empty |
| stop | 7 | either | Empty |

Hello occurs once. Host selects dimensions using the quality preset. Format precedes the first frame and repeats at keyframes. Baseline H.264 is presented immediately without B-frame reordering. Hello dimensions must be 320...8192; encoded dimensions 320...4096. There are no presentation timestamps or measured-latency messages yet.

At most two frames are outstanding. Ping/pong runs every second. Pairing has a ten-second deadline, checked once per second. No complete messages for more than 15 seconds causes closure on the next timer tick. Heartbeats alone do not establish decoder progress. The Mac separately bounds USB setup (12 seconds), waiting for receiver hello (5 seconds), and display startup (20 seconds); the loopback USB listener has a 5-second startup deadline. Cleanup of a macOS capture operation still depends on the system completing that operation. Breaking protocol changes must increment the version until capability negotiation is implemented.
