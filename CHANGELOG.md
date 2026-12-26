# Changelog

FineTune Neo versions follow YEAR.MONTH.N: the year and month of the release, then a running number within that month starting at 0. The current version is in [VERSION](VERSION). Until 2026.11.1 the app was called FineTune Fork. Its first release was 1.9.0-fork.1, based on FineTune 1.9.0 by Ronit Singh.

## 2026.12.4 (2026-12-26)

A new shortcut lets you send an app’s sound as a voice message, and Neo now speaks German. I’ve also fixed a few issues with the level meters next to your apps, and updates are harder to miss.

### Added

#### Share App Audio

You can now send the sound of a video as a voice message while you keep listening to it. Set a shortcut in Settings → Shortcuts and press it while the video plays. Neo then also plays the app on a virtual audio device and makes that device your Mac’s default microphone. Record in your messaging app, then press the shortcut again to switch back.

This needs a virtual audio device such as BlackHole, which you install separately. Your messaging app has to use the default microphone. Record in a different app from the one that plays the video, because browsers can filter their own sound out of a recording. Sharing does not start if the app only plays on an output with software volume.

<!-- share-app-audio -->

#### German

Neo is now available in German. It follows your Mac’s language. To change it only for Neo, open System Settings → General → Language & Region → Applications.

<!-- german -->

### Improved

#### Update reminders

When a new version is available, Neo shows a blue dot on its menu bar icon and an arrow at the top of the pop-up. It can also send a notification. Click the notification or the arrow to read the release notes and install the update. Before, the update window could open unnoticed behind other windows.

<!-- update-dot -->

#### Sparkle 2.11.1

Neo now uses the latest version of Sparkle, the component that installs updates. It includes security fixes.

### Fixed

#### App level meters

After a loud sound, the peak marker could stay near the top even when the app went quiet. It now drops back down.

The lowest bar could also light up briefly when a sound was too quiet for the meter. It now stays dark.

<!-- meter-peak -->

### Performance

#### Level meters after launch

After launch, Neo kept updating the level meters in the background until you had opened and closed the pop-up once. They now start when you open it, so Neo uses less CPU until then.

#### Playback status

When the app list changes, Neo reuses the playback status it just read from macOS, saving a second check for each app.

---

Thank you for using FineTune Neo and for sharing your feedback this year. Merry Christmas and happy holidays. I wish you all the best for 2027.

## 2026.12.3 (2026-12-20)

You can now drag a device by its name. I’ve also added a way to check for audio problems even if the sound is fine again by the time you open Settings. If you heard the volume feedback sound twice on your MacBook speakers after updating to macOS 27.3, that’s fixed too.

### Added

#### Audio diagnostics

Open **Settings → Audio → Run Check** to see your current output, its sample rate and any audio overloads macOS logged in the last five minutes.

##### Report details and audio access

The counts cover all outputs. **Copy Report** leaves out device names and raw log messages. Neo doesn’t record any audio for this check.

<!-- audio-report -->

If Neo can’t tell whether it has permission to capture system audio, you can now click **Check Again**.

### Improved

#### Reordering devices

Click the pencil and drag a device by its name or handle. The other rows move aside as you drag. Press **Escape** to cancel, or type a number to put a device in a specific spot.

<!-- device-order -->

The pencil and gear now line up with the speaker and microphone switch. Both buttons have a larger clickable area that highlights on hover.

##### Apps and Bluetooth devices

Right-click an app and choose **Pin App** to keep it in the list. Its pin stays visible during playback.

If you’ve selected a pinned app with the keyboard, it keeps focus when playback starts, as long as only one instance is running.

When you pause one app while another keeps playing, Neo releases the paused app’s audio connection sooner.

Click anywhere on a paired device’s row to connect. Right-click to hide it from **Paired**. To bring it back, click the pencil and then the eye next to its name.

### Fixed

#### Audio after switching outputs

A failed output switch could leave an app silent. Neo now keeps the previous output active until the new one starts.

##### More fixes

- If an output switch fails, select the same output again to retry.
- Fixed a case where an app went quiet after two quick audio format changes, for example when switching to the AirPods microphone.
- If you pick an output while Neo is still switching devices, it follows your latest choice.
- A pinned app’s EQ stays open when you pause and resume playback.
- Apps that only use the microphone no longer count as playing in the app list or in Shortcuts.
- When several apps go quiet, Neo releases their audio connections together. This may help if your AirPods switch back to your Mac while nothing’s playing.
- Neo checks Bluetooth addresses when connecting so it can tell devices with the same name apart.
- With multiple displays, Neo uses software volume if it can’t tell which display belongs to an audio output.
- You can search imported AutoEQ profiles even when the online catalog is unavailable.
- Neo now waits for the catalog to load before applying your saved AutoEQ profile at startup.
- Fixed a case where quitting Neo could undo your last change to a setting.

Neo also masks device IDs in more logs, preserves settings files from newer versions, detects changes in channel count and keeps the popup at the right height when the EQ is open.

### Performance

#### One timer for all the meters

With six level meters visible, Neo used to run six timers. Now they share one, still set to refresh 30 times a second.

<!-- meter-timers -->

##### Less repeated work

- Neo reuses playback and sample rate checks within each pass.
- If two apps request the same AutoEQ profile at once, they share one download.
- Once the volume settles, Neo can calculate the gain once per audio block instead of once per frame.
- The popup now builds the app list once per refresh instead of twice.

---

Thanks to [@oenderg](https://github.com/oenderg) for investigating the AirPods and microphone issues and suggesting several of the Bluetooth changes.

## 2026.12.2 (2026-12-13)

This update focuses on stability, especially when switching between audio devices. A lot of the work went into making sure your apps play where you expect them to, at the volume you set, even when devices disconnect or you change your mind mid-switch.

There are also a few smaller improvements throughout the app, along with a new look for the menu bar icon.

### Added

- Two new menu bar icons. **Neo Waves** adds sound waves to the Neo speaker, and **Neo + Device** shows your current output device alongside it.
- **Neo** and **Neo Waves** can now show your output volume, microphone volume or both. You can turn this on under **Level Shown** in Settings.

### Fixed

- Apps set to **Multi** now stay on the outputs you picked when you connect headphones or change the default output.
- When an output disconnects, apps assigned to it play through the default output until it comes back. This also works when an HDMI connection drops out repeatedly.
- If you switch an app to another output and quickly switch back, the sound now follows your second choice.
- Fixed volume problems with TVs and other HDMI devices. The volume could jump when you switched outputs, and pressing volume up after muting started again from almost zero.
- **Launch at Login** now works after switching from FineTune Fork. If the original FineTune is installed as well, you may need to turn it on manually in Neo.
- **Reset All Settings** now clears your keyboard shortcuts and applies all changes immediately.
- AutoEQ now keeps **Preamp** off when you switch outputs.
- If a device disconnects during playback, Neo now applies the AutoEQ profile of the new output.
- Some headphones with similar names, such as the CCA CRA and CCA CRA+, shared one AutoEQ profile. If you use one of them, please select your profile again.
- macOS could ask for microphone access when you switched outputs. FineTune Neo doesn't record audio from your microphone. If you previously granted access, you can turn it off in System Settings → Privacy & Security → Microphone.
- You can now close the popup while reordering devices without losing your changes.
- Apps now appear and disappear as they start and stop playing, even while the popup is open.
- When the default output disconnected, Neo sometimes sent two notifications or none at all.
- Smaller fixes for keyboard shortcuts, the appearance setting and AutoEQ search.

### Changed

- The default menu bar icon is now the FineTune Neo speaker.
- The app now uses the name FineTune Neo throughout, including its permission dialogs and the menu bar.


## 2026.12.1 (2026-12-08)

### Fixed

- **Paused apps staying silent.** When an output changed its audio format while an app was paused, that app stayed silent after you pressed play, and its level meter stayed empty. Restarting FineTune brought the sound back. Bluetooth headphones can change their format when an app starts or stops recording through their microphone, for example for dictation. This came in with 2026.12.0. If an app still goes silent like this, please [open an issue](https://github.com/adschfr/FineTune-Neo/issues).
- **Scrolling over the icon on a display connected later.** With **Scroll to Change Volume** on, the icon in the menu bar of a display that was connected while FineTune ran did not react to scrolling. FineTune now finds it within a couple of seconds.
- Building from source failed on a fresh clone.
- A few places in the app now use the full name FineTune Neo.

### Added

- **Your own names for outputs.** macOS doesn't let you rename some outputs, such as an HDMI display, so FineTune showed whatever name the device reported, often a model number. You can now give an output a name of your own: in the popup, click the pencil, then the info button on the output, and type the name into **Name**. FineTune uses it in the popup, the switcher and the settings. Clear the field to get the system name back. The name stays inside FineTune, so macOS and other apps keep showing the system name. Microphones keep it for now as well: on many devices the output and the microphone are one entry in macOS, and only outputs have an inspector in which you could change or reset the name.

## 2026.12.0 (2026-12-03)

This release has fixes, a few additions and a new name for the app.

### FineTune Fork is now FineTune Neo

The app is the same. It has a new name and its own icon, so it is easier to tell apart from the original. When you update:

- **Your settings come along.** Neo copies them on its first launch. From then on it keeps them in a folder of its own, apart from the original FineTune.
- **macOS takes Neo for a new app.** It asks for the audio permission once more, and for Accessibility if you use the media keys. **Launch at Login** needs to be switched on again too. That should be the last time. Neo now has a fixed signature, so updates keep your permissions. If macOS asks again after an update, please tell me.
- **The old app can be removed.** Neo asks to quit FineTune Fork if it's still open and offers to move it to the Trash.

### Fixed

These are the cases I ran into myself or was told about. I looked into each of them and changed what caused it. If one still shows up on your Mac, or something else does, please [open an issue](https://github.com/adschfr/FineTune-Neo/issues). I'm glad to hear about it.

- **A loud burst when sound moved to a TV.** If your TV or monitor has no volume control of its own, FineTune is the only volume control. When sound moved there while it was playing, it could play at full level for a moment. Every app is now muted on all outputs first and starts on the new one at that output's volume.
- **Silence when a TV accepted sound but played none.** This can happen over HDMI. FineTune used to keep trying for hours: every app stayed silent, and anything that made a sound hung for ten seconds. It now checks the output itself, moves on to the next one in your priority list after about half a minute, and tells you so in the output list. It comes back on its own once the output works again.
  <br><picture><source media="(prefers-color-scheme: dark)" srcset="assets/stalled-notice-dark.png"><img src="assets/stalled-notice-light.png" alt="The note in the output list: Living Room TV Is Not Playing Sound" width="352"></picture>
- **The pop-up opening in the wrong place after launch.** On some setups, mostly with several or very wide displays, the pop-up could open at the bottom left of the screen or out of sight after FineTune started. The piece of code behind the pop-up asked where the icon was before macOS had decided. That code came from a project that is no longer maintained, so it now lives in FineTune itself, with this fixed at the source. I can't reproduce the bug on my own desk, so if you were affected, I'd like to hear whether it's gone.
- **Calls at full level on a TV.** FineTune leaves call apps alone during a call so that echo cancelling keeps working. With a TV or monitor that has no volume of its own, that could let a Teams call play at full level and ignore the volume keys, depending on which speaker Teams had picked. While such an output is connected, calls now go through FineTune like everything else.
- **The volume keys ask for their permission.** They need Accessibility to work, and until now FineTune only said so in a corner of the settings. On a new install the keys just did nothing. Now macOS asks once at launch.
- **Shortcut fields that took no keys.** On macOS 26 and later the shortcut fields under Settings → Shortcuts often looked selected but took no keys, and all you got was the system beep. The library behind them had fallen behind the system. It's up to date now.
- **AirPods switching back from an iPhone to the Mac.** When AirPods switched to an iPhone, the Mac took them back, because FineTune kept using them for a moment. That part is fixed. Picking another output on the Mac while the AirPods are in your ears is partly fixed: FineTune should no longer cause the switch back, but macOS still can. Thanks to [oenderg](https://github.com/oenderg), who tracked this down in [#1](https://github.com/adschfr/FineTune-Neo/pull/1).

### Added

- **Updates from inside the app.** Neo can now look for new versions and install them. It asks once whether it should check on its own, and you'll find the switch and a **Check Now** button under Settings → Updates.
- **A switcher for outputs.** Give **Switch Audio Device** a shortcut under Settings → Shortcuts and a small switcher opens right at your pointer, wherever that is on screen. It works like ⌘Tab: hold the modifier keys, press the key again to move on, let go to switch. One quick press takes you back to the output you used before. Arrow down gets you to the microphones, and the pointer works too. The options are at the top of the Shortcuts tab: open it at the pointer or in the middle of the screen, with or without microphones, and untick the devices you never switch to.
  <br><picture><source media="(prefers-color-scheme: dark)" srcset="assets/switcher-dark.png"><img src="assets/switcher-light.png" alt="The output switcher with three outputs and three microphones" width="384"></picture>
- **A shortcut for the settings.** **Open FineTune Settings** under Settings → Shortcuts opens the settings window from anywhere.
- **A warning when two shortcuts collide.** If you record a shortcut another FineTune action already has, FineTune tells you which one instead of letting both fire. It can't see the shortcuts of other apps.
- **The speaker icon follows the volume.** With the icon style **Speaker**, the waves fill smoothly with the volume instead of jumping between four pictures. It can show the microphone too, or both, under Settings → General → **Level Shown**.
  <br><picture><source media="(prefers-color-scheme: dark)" srcset="assets/menubar-levels-dark.png"><img src="assets/menubar-levels-light.png" alt="The speaker icon in the menu bar at several volume levels, muted, and next to the microphone" width="496"></picture>
- **Scroll over the menu bar icon to change the volume.** It's off by default. The switch is under Settings → General → **Scroll to Change Volume**. Only a scroll that starts on the icon counts, so a page scroll that drifts up there doesn't change the volume. The volume rises no faster than with the volume key held. Two switches below it turn that limit off or reverse the direction. Idea from [ronitsingh10/FineTune#492](https://github.com/ronitsingh10/FineTune/issues/492).

### Changed

- **The pop-up uses glass.** On macOS 26 and later the pop-up uses the same glass as the system's menus and panels, so what's behind it shows through in colour instead of grey. On earlier versions it looks as before.
- **The menu bar icon may move once.** FineTune's icon now has a name of its own, so macOS and tools like Hidden Bar can keep track of it. On macOS 26 and later the system takes it for a new icon the first time and puts it at the left end of your icons. Hold ⌘ and drag it back to where you want it. It stays there from then on.
- **Switching outputs is quicker.** Apps that aren't playing anything now move at once, without a crossfade. Leaving AirPods, the sound now cuts over instead of crossfading, because the crossfade made them switch back.

## 2026.11.1 (2026-11-11)

### Added

- **A TV or monitor whose screen is switched off no longer keeps the sound.** When a display is disabled in macOS while its cable stays plugged in, macOS still offers it as an audio output and keeps it as the default. FineTune now treats that output as disconnected after 3 seconds: apps move to the next device in your priority list, and they move back when the screen returns. Nothing is hidden while the screens sleep. Turn it off under Settings → Audio → **Disconnect Outputs of Switched-Off Displays** if you use a display for sound only. A display that is merely set to another input is still seen as on.

### Fixed

- **Paired Bluetooth headphones stay in the list after a restart.** macOS can forget what a disconnected device offers until it has connected once, and FineTune then left it out of **Paired**. FineTune now reads the device class that is stored with the pairing. Bluetooth speakers get a speaker icon instead of headphones.
- The notes under **Headphones as output only** in Settings → Audio are laid out like the rest of the row, and the status line only shows while the option is on.

### Changed

- The unfinished catch-all tap was removed from the code and parked on a branch. It was never active in a release. [FORK.md](FORK.md#parked-catch-all-tap) says what it was for and why it is paused.

## 2026.11.0 (2026-11-08)

### Fixed

- **Sound starts at once when an app plays again.** After 10 seconds of silence FineTune pauses an app's tap and wakes it when the app plays again. On macOS 27.2 the signal FineTune waited for never arrives for an app that is already running, such as Firefox, so sound started up to 10 seconds late, or only after a volume key press. FineTune now also listens to a signal that arrives within milliseconds.
- **A short output dropout no longer leaves apps on the wrong device.** When a TV or monitor drops off HDMI for a moment, FineTune moves the apps to the fallback output and back. If the display came back while apps were still being moved, some stayed on the fallback, for example the MacBook speakers, while FineTune showed the display as the output. Moves now run one after another and always go to the latest target.
- **System sounds keep following the default output across a dropout.** FineTune took macOS moving system sounds during a dropout for a user choice and turned "follow default" off for good, so alerts stayed on the MacBook speakers. If this happened to you, pick **System Audio** (follows the macOS default) for **System Sounds** in Settings → Audio once.
- Tap and device events are kept in the system log, so a reported problem can be traced afterwards.

### Changed

- Version numbers follow YEAR.MONTH.N.

### Known issues

- **Sound on Bluetooth headphones sometimes starts only after a volume key press.** Seen once after AirPods reconnected; the cause is not found yet. If it happens to you, note the time and [open an issue](https://github.com/adschfr/FineTune-Neo/issues). FineTune now keeps the events needed to trace it.
- **Screen recordings with system audio contain the sound twice**, which makes it sound tinny or hollow. Recorders such as CleanShot X or OBS capture each app's audio before FineTune mutes it at the output, and they also capture FineTune's processed copy, which arrives about 26 ms later. macOS gives an app no way to hide its audio from recorders. While recording, quit FineTune Fork, or ignore the app you record (edit mode, eye icon). On an output without its own volume control, such as a TV over HDMI, an ignored app plays at full volume. Reported upstream as [ronitsingh10/FineTune#118](https://github.com/ronitsingh10/FineTune/issues/118) and [ronitsingh10/FineTune#292](https://github.com/ronitsingh10/FineTune/issues/292).

## 1.9.0-fork.1 (2026-10-29)

First release of the fork, based on FineTune 1.9.0.

- No full-volume blast when playback starts: audio that starts before FineTune processes it is held back instead of playing unprocessed.
- The Mac can sleep while nothing plays: silent apps keep their tap, but it stops running after 10 seconds.
- New helper processes, such as a new browser tab, join the app's existing tap.
- Safer on outputs without their own volume control: no full volume after a display powers back on, and call passthrough stays off where an untapped call would play at full scale.
- Over 20 upstream pull requests merged, among them AirPlay selection, Bluetooth fixes, output format changes and the HUD over full-screen apps.

The full list with issue numbers is in [FORK.md](FORK.md).
