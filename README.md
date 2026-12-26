<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="FineTune Neo app icon">
</p>

<h1 align="center">FineTune Neo</h1>

<p align="center">
  Per-app volume for macOS, in the menu bar, with a volume control for TVs and monitors over HDMI.<br>
  Built on <a href="https://github.com/ronitsingh10/FineTune">FineTune</a> by Ronit Singh.
</p>

<p align="center">
  <a href="https://github.com/adschfr/FineTune-Neo/releases/latest/download/FineTune-Neo.dmg"><img src="assets/download-badge.svg" alt="Download for macOS" height="48"/></a><br>
  <sub>Not notarized by Apple, so macOS blocks the first launch. See <a href="#install">Install</a> for how to allow it.</sub>
</p>

<p align="center">
  <a href="https://github.com/adschfr/FineTune-Neo/releases/latest"><img src="https://img.shields.io/github/v/release/adschfr/FineTune-Neo?style=for-the-badge&labelColor=1c1c1e&color=0A84FF&logo=github&logoColor=white" alt="Latest Release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3-3a3a3c?style=for-the-badge&labelColor=1c1c1e" alt="License: GPL v3"></a>
  <a href="https://ko-fi.com/adschfr"><img src="https://img.shields.io/badge/Tip_on_Ko--fi-FF5E5B?style=for-the-badge&labelColor=1c1c1e&logo=ko-fi&logoColor=white" alt="Tip on Ko-fi"></a>
  <a href="https://www.apple.com/macos/"><img src="https://img.shields.io/badge/macOS-15.4%2B-3a3a3c?style=for-the-badge&labelColor=1c1c1e&logo=apple&logoColor=white" alt="macOS 15.4+"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/popup-dark.png">
    <img src="assets/popup-light.png" alt="Music is pinned in FineTune Neo with its EQ open. Music plays through AirPods Pro and Safari through the living room TV." width="440">
  </picture>
</p>

FineTune Neo is a menu bar app for macOS that gives every app its own volume. Turn the call up and the music down, send one app to your headphones and another to the speakers, and shape the sound with an EQ. It's free and open source.

With a TV or monitor over HDMI, macOS usually greys out the volume slider, and the volume keys do nothing. Neo gives these outputs a volume control. The volume keys work on it once you allow Accessibility.

Neo is a fork of [FineTune](https://github.com/ronitsingh10/FineTune) by Ronit Singh. I started it because my TV has no volume control of its own, and with the original a video sometimes started at full volume. Most changes since then are fixes for setups like that.

## What it does

- **A volume for every app.** Turn a call up and the music under it down, or keep a chat app's sounds quiet while a video plays. Apps that stay too quiet at full volume can be boosted up to 4x.
- **Sound where you want it.** Music on the speakers, a call on the headphones. An app can also play on several outputs at once, or follow the output macOS uses.
- **An EQ per app.** Less bass for one app, clearer voices for another. AutoEQ profiles even out the sound of thousands of headphone models.
- **Volume for outputs that have none.** A TV or monitor over HDMI gets a volume slider, and the volume keys work on it.
- **Devices come and go.** You decide which output takes over when several are connected. When a device is back, apps return to it with their volume, output and EQ.
- **An app's sound as a voice message.** Press a shortcut to record what an app plays while you keep listening. See [Share App Audio](#share-app-audio).
- **Shortcuts for the things you do all day.** Turn the app you're listening to up or down from any other app, open the pop-up with a key, and switch outputs with a switcher that works like ⌘Tab.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/switcher-dark.png">
    <img src="assets/switcher-light.png" alt="The output switcher with three outputs and three microphones" width="324">
  </picture>
</p>

<details>
<summary><strong>The full feature list</strong></summary>
<br>

**Volume**

- **Per-app volume and mute.** Every app that plays sound gets a slider and a mute button in the pop-up.
- **Boost.** 2x, 3x or 4x for apps that stay too quiet at full volume.
- **Pinned apps.** Right-click an app and choose **Pin App** to keep it in the list when it goes quiet. You can set its volume, output and EQ before it plays. Right-click again to unpin it.
- **Ignored apps.** Neo leaves an ignored app alone, and it plays as if Neo weren't running. On a TV or monitor without its own volume control, that means full volume.
- **Default volume.** The volume an app gets the first time it plays.
- **Skip apps on calls.** While an app uses the microphone, Neo leaves it untouched, which avoids quiet call audio and echo. On outputs without their own volume control the call app is still adjusted.
- **Scrolling.** Scroll over any slider to change it. With **Scroll to Change Volume** on, scrolling over the menu bar icon changes the volume of the current output.

**Keyboard**

- **Volume keys.** F10 to F12 control the current output, also on TVs and monitors where macOS greys them out. They're on by default and need the Accessibility permission, which macOS asks for once at launch.
- **Volume indicator.** Shows the new level when you press a volume key, in the style of macOS 26 (Tahoe) or in the older Classic style. Turn it off if another app already shows one.
- **Hotkeys for the app you're listening to.** **App Volume Up**, **App Volume Down** and **App Mute** act on the app that is playing, not the one in front. With a YouTube tab playing behind a Terminal window, the YouTube tab gets quieter. If nothing plays, they act on the app in front. Hold a key to keep changing the volume. Volume up on a muted app unmutes it.
- **The pop-up on a key**, also from full-screen apps.
- **Output switcher.** Hold the shortcut's modifier keys and press it again to move through the outputs, like ⌘Tab for apps, then let go to switch. A short press switches back to the output used before. A second row shows the microphones, which **Show Microphones** in Settings turns off.
- **Step size.** Coarse, Normal, Fine or Extra-Fine, for the volume keys, the hotkeys and the arrow keys in the pop-up.
- **The pop-up by keyboard.** **↑ / ↓** move between rows, **← / →** change the volume (with Shift in double steps), **M** mutes, **Return / Space** makes the selected output or microphone the one in use, **Tab** switches between outputs and microphones, **Esc** closes.

**Outputs and devices**

- **Where an app plays.** On one output of your choice, on several at once, such as the speakers and the headphones together, or on the output macOS uses.
- **Device order.** In edit mode, drag outputs into the order you want. When a device connects, Neo switches to it if it ranks higher than the current one. When it disconnects, the next one in the list takes over.
- **Apps come back.** When a device reconnects, apps return to it with their volume, output and EQ.
- **Switched-off displays.** A TV or monitor whose screen is disabled in macOS counts as disconnected while the cable stays plugged in, so the sound moves to the next output.
- **Names of your own.** Give an output a name in the device inspector, for example an HDMI display that macOS does not let you rename. The name applies inside Neo only.
- **Volume control per output.** Neo uses the output's own volume control, the monitor's control over DDC, or its own software volume. If an output's slider moves but the sound stays the same, switch that output to software volume in the device inspector. Neo remembers it.
- **Monitor speakers over DDC.** Changes the volume in the monitor itself, if the monitor supports it. If a display goes dark when Neo starts, turn this off in Settings.
- **Audio diagnostics.** If the sound breaks up, open **Settings → Audio** and click **Run Check**. The report shows the current default output and counts recent audio log entries across all outputs. **Copy Report** leaves out the device name and log messages.
- **Device inspector.** The info button on an output shows its connection, sample rate and ID, and lets you change the sample rate.
- **Hidden devices.** Hide outputs and microphones you never use, in edit mode with the eye icon.
- **Bluetooth.** Click anywhere on a paired device’s row to connect. Right-click to hide it from **Paired**. To show it again, click the pencil and then the eye next to the device. **Headphones as output only** keeps the built-in microphone as input, so Bluetooth headphones keep their better playback quality.
- **Microphones.** Set the input level of each microphone. **Lock Input Device** keeps macOS from switching the microphone when a device connects.
- **System sounds.** Choose where alerts and effects play, and how loud.

**EQ and sound**

- **10-band EQ per app.** 20 presets, plus presets of your own that you can save and rename.
- **AutoEQ.** Search thousands of headphone models for a profile that evens out their frequency response, or import a ParametricEQ.txt file. The profile belongs to the headphones, so it applies to every app that plays on them.
- **Loudness compensation.** At low volume the ear hears less bass. This adds it back, based on the ISO 226:2023 equal-loudness contours, and keeps the perceived loudness steady.

**Menu bar and appearance**

- **Menu bar icon.** Choose from seven styles. **Neo**, **Neo Waves** and **Speaker** can show your output volume, microphone volume or both. **Neo + Device** keeps your current output device visible next to the Neo icon. With any other style, the device icon appears briefly when you change the default output.
- **Theme.** Follow macOS, or keep Neo light or dark.
- **Pop-up size.** Compact fits more apps on a small screen, Spacious gives larger targets on a trackpad.
- **Automation.** URL schemes change volume, mute and outputs from Terminal, Shortcuts, Raycast or scripts. See [URL Schemes](guide/url-schemes.md).

</details>

## Share App Audio

Send the sound of a video as a voice message while you keep listening to it.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/share-app-audio-dark.png">
    <img src="assets/share-app-audio-light.png" alt="Message from Neo: Safari, shared through BlackHole 2ch" width="300">
  </picture>
</p>

1. Install a virtual audio device such as [BlackHole](https://github.com/ExistentialAudio/BlackHole), then set a shortcut in **Settings → Shortcuts → Share App Audio**.
2. Press the shortcut while the video plays. If it isn't clear which app you mean, Neo asks. Neo then also plays the app on the virtual device and makes that device your Mac's default microphone. The menu bar icon shows a red dot.
3. Record in your messaging app, then press the shortcut again to switch back.

The messaging app has to use the default microphone. Don't record in the browser that plays the video: browsers can filter their own sound out of a recording, which leaves it choppy. Use the messaging app or another browser.

Sharing does not start if the app only plays on an output with software volume, because the output would get louder.

## What Neo does differently

Neo is based on FineTune 1.9.0 and keeps its features. Most differences are fixes:

- **The start of playback.** Audio that starts before Neo processes it is held back instead of playing unprocessed.
- **Sleep while nothing plays.** The Mac can go to sleep. Silent apps keep their tap, but it stops running after 10 seconds and starts again within milliseconds when the app plays.
- **Short output dropouts.** When a TV drops off HDMI for a moment, apps and system sounds go back to it afterwards instead of staying on the MacBook speakers.
- **Displays that are switched off.** A TV or monitor that is disabled in macOS while its cable stays plugged in counts as disconnected. Apps move to the next output and return when the screen is back.
- **Outputs that accept sound and play none.** If a TV accepts sound and plays none of it, Neo moves to the next output and returns once the TV works again.
- **New helper processes.** A new browser tab or a sound played from Terminal joins the app's existing tap.
- **Outputs without their own volume.** A display keeps its volume after it powers back on, and calls follow that volume too.
- **Merged pull requests.** Over 20 open pull requests from the original, among them AirPlay selection, Bluetooth fixes, output format changes and the HUD over full-screen apps.
- **Tests for the audio lifecycle.** They run without touching your settings, permissions or the installed app.

The full list with issue numbers is in [FORK.md](FORK.md), the changes per release in [CHANGELOG.md](CHANGELOG.md).

## Install

Requires macOS 15.4 (Sequoia) or later, Apple silicon or Intel. Developed and tested on macOS 27.2.

1. Download [FineTune-Neo.dmg](https://github.com/adschfr/FineTune-Neo/releases/latest/download/FineTune-Neo.dmg), open it and drag **FineTune Neo** to Applications.
2. macOS blocks the first launch because the app is not notarized by Apple (see below). Open it once and click **Done**. Then open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. In Terminal, this does the same: `xattr -dr com.apple.quarantine "/Applications/FineTune Neo.app"`
3. Grant **Screen & System Audio Recording** when asked. You do this once, updates keep the permission.
4. Click the FineTune Neo icon in your menu bar. Apps playing audio appear automatically.

### Why Neo isn't notarized

Notarization needs a membership in Apple's paid developer program. Neo is a hobby project, and I haven't brought myself to join yet. Maybe at some point. For now, this is the compromise. macOS can't check the app with Apple, so it asks you once to allow it. Releases are signed with a certificate of their own, which lets macOS recognize updates as the same app and keep its permissions. The source is open, and you can also build the app yourself.

Good to know:

- Neo installs next to the original FineTune and keeps its own settings. Don't run the two at the same time, though: both would process the same apps.
- Neo updates itself if you let it. It asks on the second launch whether to check for new versions, and **Settings → Updates** has the switch and a **Check Now** button.
- The Homebrew cask `finetune` installs the original, not Neo.

### Coming from FineTune Fork

Until 2026.11.1 the app was called FineTune Fork. Install Neo and open it. It takes over your settings, asks to quit FineTune Fork if it's still open, and offers to move it to the Trash.

To macOS, Neo is a new app. So it asks for the audio permission once more, and for Accessibility unless you switched the media keys off. **Launch at Login** carries over. If the original FineTune is installed as well, switch it on again in Neo.

### Build from source

```bash
git clone https://github.com/adschfr/FineTune-Neo.git
cd FineTune-Neo
./scripts/install-neo.sh
```

This needs Xcode. It builds a Release, installs it as `/Applications/FineTune Neo.app` and launches it. [FORK.md](FORK.md) explains signing and the test script.

## Documentation

- **[AutoEQ & Headphone Correction](guide/autoeq.md)**: Apply frequency correction from the [AutoEQ](https://github.com/jaakkopasanen/AutoEq) project, import [EqualizerAPO](https://sourceforge.net/projects/equalizerapo/) profiles, or browse [autoeq.app](https://www.autoeq.app/)
- **[URL Schemes](guide/url-schemes.md)**: Automate Neo from Terminal, [Shortcuts](https://support.apple.com/guide/shortcuts-mac), [Raycast](https://raycast.com), or scripts
- **[Troubleshooting](guide/troubleshooting.md)**: Permission issues, missing apps, audio problems

## Known issues

- **Multi can bypass software volume and mute.** When an app plays through several outputs at once, an output that uses software volume ignores its volume and mute in Neo and plays at the app's volume. This can also happen when a selected TV reconnects. Choose **Single** for that app to keep the output's volume and mute in effect.
- **Screen recordings with system audio contain the sound twice**, which makes it sound tinny or hollow. Recorders capture each app's audio before Neo mutes it at the output, plus Neo's processed copy. While recording, quit FineTune Neo or ignore the app you record (edit mode, eye icon). On a TV or monitor without its own volume control, an ignored app plays at full volume. Details in [CHANGELOG.md](CHANGELOG.md).
- **AirPods can take the sound back.** With AirPods in your ears, macOS sometimes moves the sound back to them right after you pick another output in Neo, or when playback starts again after a pause. That's the system's automatic switching, which doesn't count a choice made in Neo as yours. I'm looking into it.

## Contributing

- **Report a bug:** [open an issue](https://github.com/adschfr/FineTune-Neo/issues). For audio problems, include your macOS version, the output device (for example "TV over HDMI") and which apps were playing.
- **Contribute code:** see [CONTRIBUTING.md](CONTRIBUTING.md).

## Support

FineTune was created by [Ronit Singh](https://github.com/ronitsingh10/FineTune). Neo builds on his work and is maintained by [adschfr](https://github.com/adschfr). It stays free and open source. If you want to support its maintenance, you can do that on Ko-fi.

[![Support on Ko-fi](https://img.shields.io/badge/Support_on_Ko--fi-FF5E5B?style=for-the-badge&logo=ko-fi&logoColor=white)](https://ko-fi.com/adschfr)

## License

[GPL v3](LICENSE). FineTune © 2026 Ronit Singh. Changes in FineTune Neo © 2026 adschfr.
