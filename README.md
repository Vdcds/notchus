# Notchus v1.10

A native SwiftUI command center for your MacBook notch.

[Try the interactive demo](https://notchus-beta.vercel.app/) · [Download for Apple Silicon](https://github.com/Vdcds/notchus/releases/download/v1.10.0/Notchus-1.10-macOS-arm64.zip) · [Release notes](https://github.com/Vdcds/notchus/releases/tag/v1.10.0)

Requires macOS 15 or later. The ZIP contains an ad-hoc signed app without Apple notarization. macOS may block it. You can also build from source with Swift 6 and the macOS SDK.

## What's new in 1.10

- Home shows your Space or running timer, active T3 threads, open tasks and a play/pause control.
- Notchus warns you when a tracked AI usage window has less than 20% remaining.
- Start a timer, record stopwatch laps, manage tasks and set reminders from the notch.

## Features

- **Hardware-Merged Living Notch**: Anchors dynamically to your MacBook's physical notch (`NSScreen.safeAreaInsets` & auxiliary top areas), shows ultra-minimal ambient live wings when audio is playing, dictation is active, or T3 Code agents are running, and expands on hover (or `⌃⌥N`) with smooth Apple spring physics while keeping the physical camera housing completely unobstructed.
- **Music & YouTube Media Control**: Native playback controls (`MediaRemote`), CoreAudio output volume & mute, instant Spotify & Apple Music live metadata (`DistributedNotificationCenter`), and YouTube/browser title + HD thumbnail artwork sync via macOS Automation — presented in a rich ambient artwork standalone deck and compact Home view.
- **T3 Code Agent Limits & Live Progress**: Reads T3 Code's existing provider limit caches (`~/.t3/caches/*.json`) and local orchestration state (`~/.t3/userdata/statev2.sqlite`) read-only — displaying usage windows, reset countdowns, live running agents, pending approval alerts, and one-click jump to T3 Code.
- **Global On-Device Voice Dictation (`⌃⌥D`)**: Tap the mic in the notch header or press `⌃⌥D` from any app without losing cursor focus. Transcribes locally on Apple Silicon (`SFSpeechRecognizer` + `AVAudioEngine`), displays a reactive 9-bar waveform and live transcript right inside the notch, and inserts cleanly at your active cursor while preserving your clipboard.
- **Camera-Aligned Teleprompter Mode**: Scrolls your script smoothly at 60fps directly underneath the MacBook webcam with an eye-line focus guide, soft top/bottom fade masks, speed & font-size controls, slim eye-line strip toggle, clipboard paste, and an inline script editor — built for effortless eye contact while recording.
- **Virtual Desktops / Spaces Awareness**: Reads live Mission Control space ordering via CoreGraphics (`CGSCopyManagedDisplaySpaces` + `CGSCopySpacesForWindows`), automatically reflects Mission Control reordering, briefly peeks your other desktops when switching into full screen, and shows mini desktop preview cards you can click to jump directly to any space or app.
- **Monitors, TUCK & Menu Bar Apps Hub**: Hardware brightness control (`DisplayServices`), quick brightness presets, Night Shift toggle, and a unified dock for **TUCK** and all running/installed `LSUIElement` menu bar apps with optional Accessibility direct-click support.
- **Instant Quick Lookup**: Built-in spotlight search across virtual desktops, menu bar apps, T3 Code threads, and quick commands.

## Build & Run

```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open build/Notchus.app
```

Install permanently:

```bash
cp -R build/Notchus.app /Applications/
```
