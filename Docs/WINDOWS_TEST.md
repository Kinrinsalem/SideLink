# SideLink: first Windows 11 test

This preview targets Windows 11 on Intel/AMD x64. Start with Windows → iPad over
Wi-Fi. The Windows capture and virtual-display driver have not yet been verified
on your PC; the encrypted Swift/C#/Java protocol exchanges passed local tests.

## 1. Open the Windows app

Copy `Build/Desktop/SideLink-0.3.0-Windows-x64-Setup.exe` to the Windows PC and install it.
Quit the previous preview and launch the newly installed SideLink.
The executable includes its runtime and encoder; no .NET SDK is needed.
It is an unsigned developer preview, so Windows may identify an unknown publisher.

This installer opens the shared Electron/React interface used on Mac. It follows
system Light/Dark appearance. Check the six code boxes, card layout and resizing
first; these are now the same components and styles on both systems.

## 2. Enable an extended display

1. Click **Set Up Extended Display** in SideLink.
2. Let the verified driver setup download. In the separate **VDD Control** window,
   choose **Install** and approve the Windows administrator prompt if requested.
   This needs internet access. If VDD Control reports a missing VC++ runtime or
   asks for a restart, complete that prerequisite and reopen SideLink.
3. Open **Windows Settings → System → Display**. Select **Extend these displays**.
   Keep your physical monitor as the main display.
4. Back in SideLink, click **Refresh**. The **Extended display** list should show
   an entry with its resolution. If it stays empty, stop here and copy Diagnostics.

Do not choose Duplicate/Mirror. Do not make the virtual screen the main display.
There is no need to disable Secure Boot or enable Windows test-signing mode.

## 3. Pair with the iPad

1. Put the PC and iPad on the same Wi-Fi network. Avoid a guest network that
   isolates devices.
2. Open SideLink on the iPad and leave it in the foreground. Receiving starts
   automatically. Allow Local Network access if prompted.
3. In the Windows app, select the nearby iPad. If discovery finds nothing, type
   the iPad's displayed IP address manually.
4. Enter the iPad's current six-character code. Select **Compatibility** quality
   for the first attempt, then **Connect**.
5. Move a simple window, such as Notepad, onto the extra display using Windows
   Display Settings to arrange it. The iPad should show that separate desktop.

To test Android instead, install `SideLink-Android-0.3.1-preview.apk` on the tablet
and tap **Start Receiving**, then follow the same pairing steps. For Mac → Android, select Wi-Fi in the Mac app.

## 4. Try Windows → iPad over USB-C

1. Install/open **Apple Devices** on Windows. Connect a USB-C data cable, unlock
   the iPad and accept **Trust**. Confirm Apple Devices can see the iPad.
2. Keep the SideLink receiver open on the iPad. In desktop SideLink, refresh and
   select **USB-C**. The USB device row should list the iPad.
3. Enter the current six-character code and Connect. The extended display setup
   is still required. Copy Diagnostics if pairing or video fails.
4. Disconnect, reconnect, then unplug the cable during a session. In USB-C mode
   the session should end. Auto can retry over Wi-Fi only with its fallback
   switch enabled and a selected nearby device/IP address.

This is the first physical test of the new Windows USB implementation. Android
USB accessory mode is still unavailable; use Wi-Fi for Android.

## Report the result

Please say which stage you reached:

- App opened / failed to open.
- Extended display appeared / was not detected.
- Pairing completed / failed.
- iPad showed the separate desktop / stayed blank.

If anything fails, click **Diagnostics** in the Windows footer, then **Copy
Diagnostics**, and paste that text into this chat. Review it before sharing.
It contains OS/runtime versions, screen geometry, connection stages and errors.
It contains no pairing code or screen content and is never uploaded automatically.
If the app cannot open, the same log is at:

`%LocalAppData%\SideLink\Logs\SideLink.log`

For a working session, also try disconnect/reconnect, moving the pointer, typing
in Notepad, and switching to Balanced quality. These are runtime checks, not
claims that they already passed.

## After the test

Disconnect in SideLink. The Windows virtual display remains managed by its driver;
disable it in Windows Display Settings or remove it in VDD Control when no longer
needed. App uninstall and detailed compatibility notes are in CROSS_PLATFORM.md.
