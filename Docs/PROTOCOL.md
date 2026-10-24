# SideLink protocol 1

The receiver listens on TCP 9847 and advertises `_sidelink._tcp`. The Mac connects over LAN or a USB tunnel. No key is advertised. One authenticated sender and at most three pending handshakes are admitted.

## Authentication

TLS 1.2; identity `SideLink-v1`; cipher suite 0x00A8 (TLS_PSK_WITH_AES_128_GCM_SHA256). The 16-byte random key is displayed as 32 hexadecimal characters. UI whitespace and hyphens are ignored. Never truncate it to a short PIN. Application messages follow authentication. USB carries the same encrypted session.

## Messages

Four-byte unsigned big-endian body length, one-byte kind, then payload. Body length includes kind and must be 1...4,194,304 bytes. Control payloads are at most 32,768 bytes. TCP chunks may split or combine messages. Invalid lengths, types, versions and dimensions close the session.

| Kind | Value | Direction | Payload |
| --- | --- | --- | --- |
| hello | 1 | receiver → host | JSON: version=1, name, width, height |
| format | 2 | host → receiver | JSON: width, height, sps, pps (base64 Data) |
| video | 3 | host → receiver | One H.264 AVCC access unit; four-byte NAL lengths |
| acknowledgement | 4 | receiver → host | Empty, one frame entered the presentation queue |
| ping | 5 | either | Empty |
| pong | 6 | either | Empty |
| stop | 7 | either | Empty |

Hello occurs once. Host selects dimensions using the quality preset. Format precedes the first frame and repeats at keyframes. Baseline H.264 is presented immediately without B-frame reordering. Hello dimensions must be 320...8192; encoded dimensions 320...4096. There are no presentation timestamps or measured-latency messages yet.

At most two frames are outstanding. Ping/pong runs every three seconds. No complete messages for more than 15 seconds causes closure on the next timer tick. Heartbeats alone do not establish decoder progress. Breaking protocol changes must increment the version until capability negotiation is implemented.
