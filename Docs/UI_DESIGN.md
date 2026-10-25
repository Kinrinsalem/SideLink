# Native interface direction

The interface uses platform conventions while retaining SideLink's name and identity.

## Mac

- Reference-led two-column setup: display introduction and live status on the left, rounded connection card on the right.
- Follows the system appearance. Dark uses a black canvas and charcoal card; Light uses semantic window and control backgrounds. No forced color scheme.
- Native window traffic lights, a quiet SideLink title and an encryption footer.
- Six visual code boxes backed by one native text field for typing, paste, deletion and accessibility. Input is uppercase and limited to six alphanumeric characters; invalid codes show a hint.
- No expiry timer on the Mac.
- Auto / USB-C / Wi-Fi controls, device selection, USB refresh and optional Wi-Fi fallback stay accessible.
- Prominent Connect action; active sessions expose Switch Connection and Disconnect. Return connects and Escape disconnects.
- Manual IP address and display quality/diagnostics expand inside the connection card.
- Layout stacks at narrow window widths and scrolls at smaller heights.
- Existing V1 Dock icon and connection behavior retained.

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
