# Native interface direction

The interface uses platform conventions while retaining SideLink's name and identity.

## Mac

- Unified window toolbar and a single focused setup page.
- System type, semantic foreground/background colors, SF Symbols and standard control sizes.
- Native GroupBox sections for connection, pairing and display quality.
- Primary Connect action in a persistent footer; Return activates it and Escape disconnects an active session.
- IP-address entry and technical diagnostics in disclosure groups.
- The connection state uses text and symbols as well as color.
- No promotional sidebar, fixed teal theme or decorative marketing headline.

## iPad

- System grouped surfaces that follow Light and Dark appearance.
- Centered setup introduction with a pairing card and a single primary action.
- Adaptive stacked layout on narrower windows and accessibility text sizes.
- Six-character pairing code in one monospaced row, with expiry countdown, selection, copy feedback and VoiceOver labeling.
- Regenerating a code explains its effect in a system confirmation dialog.
- Compact material-backed connection controls above the streamed display.
- Reduced Motion preference respected for showing and hiding controls.
- Connection controls are shown again when a new session begins.

## Validation

Both app schemes compile after the UI changes, retaining macOS 12.3 and iPadOS 15 deployment targets. The refreshed Mac app was packaged and its ad-hoc signature verified. Live visual validation is still pending because of the previously documented app-launch and simulator limitations. No claim of successful visual QA or streaming is implied by a successful build.
