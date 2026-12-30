# Notchus v1.14

A native SwiftUI command center for your MacBook notch.

[Try the interactive demo](https://notchus.site/) · [Download for Apple Silicon](https://github.com/Vdcds/notchus/releases/download/v1.14.0/Notchus-1.14-macOS-arm64.zip) · [Release notes](https://github.com/Vdcds/notchus/releases/tag/v1.14.0)

Requires macOS 15 or later. The ZIP contains an ad-hoc signed app without Apple notarization. macOS may block it. You can also build from source with Swift 6 and the macOS SDK.

## What's new in 1.14

- **Clean Mode (Free, built right into the notch)**: Open **All tools → Clean Mac** or **System → Clean** to set a timer (30s–15m) and clean your Mac safely without paying for separate utilities:
  - **Display**: Blacks out every connected display to pure `#000000` (auto-hiding the HUD after 2.6s) so dust, streaks, and fingerprints jump out clearly on glossy glass.
  - **Keyboard**: Locks all keypresses and media keys globally via `CGEventTap` while keeping your screen usable, with a live **Keyboard Locked** notch pill showing the countdown and blocked-key counter.
  - **Whole Mac**: Combines pitch-black screens across all displays with full keyboard and trackpad click/scroll blocking.
  - **Safe early wake**: Hold **Esc** for 1.5s or press & hold **Hold to Unlock** anytime to wake up mid-clean — brief cloth swipes never unlock by mistake.

## Previous highlights (1.13)

- **Universal Drop Workbench (100% local)**: Drag any file toward your MacBook notch — even when collapsed — to wake the Drop workbench with instant, file-aware local tools. Hold **⌥ Option** while dropping to batch files together.
  - **Excel / CSV / TSV**: Native `.xlsx` ↔ CSV, JSON, GitHub Markdown table, styled multi-page PDF, deduplicate rows, and transpose.
  - **PDF**: Compress with before/after size savings, extract text with automatic Vision OCR on scanned pages, export 2× PNG pages, split, rotate, reverse, strip metadata, and merge multiple PDFs.
  - **Photos**: Compress, on-device Vision **Remove Background** cutout PNG, Vision OCR text extraction, convert (PNG / JPG / HEIC / WebP / PDF), resize (50% / 1280px / Square 1024), strip EXIF/GPS, grayscale, rotate, and multi-photo Combine to PDF.
  - **Video / Audio / JSON / Docs**: Compress MP4, Video → Animated GIF, extract audio, mute video, grab poster frame, 2× speed, on-device speech transcription, JSON → TypeScript interfaces, DOCX/HTML/MD → PDF, ZIP/Extract, SHA-256, and Base64.
  - **Drag out & Chain**: Grab any output chip straight out of the notch into Slack, Chrome, Figma, or Finder, or click **Copy**, **Reveal**, **Share / AirDrop**, or **Chain** to run another tool on the result.
- **Live Recent Screenshots in the Notch**: Watches your macOS screenshot folder automatically so fresh captures appear right inside Drop — click any thumbnail to edit/OCR/remove background, or drag it straight into any app.

## Previous highlights (1.12)

- **Multi-display Spaces clarity**: Color-coded monitor sections in the Spaces tab with display filter pills, physical desk position tags (`TOP`, `BOTTOM`, `LEFT`, `RIGHT`), active `LIVE` badges, and `FULL`/`DESK` labels for every connected display.
- **Click any Space → jump your cursor there**: Clicking a Space card, app icon, or Quick Search Space result warps your cursor straight onto that Space's window or monitor while switching focus cleanly.
- **Stacked-display hover fix**: Clamped notch hover hitboxes strictly to the MacBook display edge so vertically stacked monitors never falsely trigger the notch across the shared border.

## Previous highlights (1.11)

- **Full-screen depth artwork & synced lyrics**: Click album artwork or a YouTube thumbnail in Media for an edge-to-edge lock-screen-style view with on-device Vision subject depth and cursor parallax, or press **L** / click the quote bubble for synced LRCLIB lyrics with click-to-seek and manual alignment.
- **System tab (Battery, RAM & Storage)**: One-glance 1h/24h/7d battery graphs with unusual drain warnings and a 14-day uptime shutdown reminder, a GitHub-style app-colored RAM grid, and a storage donut chart.
- **Downloads & Screenshots cleanup**: Rank your largest Downloads files and folders, browse your macOS screenshot library with thumbnails, multi-select items, and safely **Move to Trash** after a review step.
- **MiniCDS & UI polish**: Fluid idle breathing, blinking, sipping, and tap spring animations, refined materials, and Spotify playback timing fixes.

## Features

- **Hardware-Merged Living Notch**: Anchors dynamically to your MacBook's physical notch (`NSScreen.safeAreaInsets` & auxiliary top areas), shows ultra-minimal ambient live wings when audio is playing, dictation is active, or T3 Code agents are running, and expands on hover (or `⌃⌥N`) with smooth Apple spring physics while keeping the physical camera housing completely unobstructed.
- **Music & YouTube Media Control**: Native playback controls (`MediaRemote`), CoreAudio output volume & mute, instant Spotify & Apple Music live metadata (`DistributedNotificationCenter`), and YouTube/browser title + HD thumbnail artwork sync via macOS Automation — presented in a rich ambient artwork standalone deck and compact Home view.
- **T3 Code Agent Limits & Live Progress**: Reads T3 Code's existing provider limit caches (`~/.t3/caches/*.json`) and local orchestration state (`~/.t3/userdata/statev2.sqlite`) read-only — displaying usage windows, reset countdowns, live running agents, pending approval alerts, and one-click jump to T3 Code.
- **Global On-Device Voice Dictation (`⌃⌥D`)**: Tap the mic in the notch header or press `⌃⌥D` from any app without losing cursor focus. Transcribes locally on Apple Silicon (`SFSpeechRecognizer` + `AVAudioEngine`), displays a reactive 9-bar waveform and live transcript right inside the notch, and inserts cleanly at your active cursor while preserving your clipboard.
- **Camera-Aligned Teleprompter Mode**: Scrolls your script smoothly at 60fps directly underneath the MacBook webcam with an eye-line focus guide, soft top/bottom fade masks, speed & font-size controls, slim eye-line strip toggle, clipboard paste, and an inline script editor — built for effortless eye contact while recording.
- **Virtual Desktops / Spaces Awareness**: Reads live Mission Control space ordering via CoreGraphics (`CGSCopyManagedDisplaySpaces` + `CGSCopySpacesForWindows`), automatically reflects Mission Control reordering, briefly peeks your other desktops when switching into full screen, and shows mini desktop preview cards you can click to jump directly to any space or app.
- **Monitors, TUCK & Menu Bar Apps Hub**: Hardware brightness control (`DisplayServices`), quick brightness presets, Night Shift toggle, and a unified dock for **TUCK** and all running/installed `LSUIElement` menu bar apps with optional Accessibility direct-click support.
- **Instant Quick Lookup**: Built-in spotlight search across virtual desktops, menu bar apps, T3 Code threads, and quick commands.

## Full-screen artwork and synced lyrics

In **Media**, click a cover or video thumbnail to fill the primary display. The clock sits behind the subject when there’s enough room. Notchus uses Vision on-device and requests a higher-resolution thumbnail from YouTube when available. Reduce Motion turns off pointer parallax.

Click the quote bubble in **Media** to go straight to lyrics. In the full-screen player, **L** switches between lyrics and artwork. Press **Space** to play or pause and **Esc** to close the player. Clicking the background also closes artwork mode. Your wallpaper and lock settings stay unchanged.

Lyrics follow the playback position when the player provides one. Click a line to jump to it on supported players. If the player withholds timing, click the line you hear to align the lyrics, then click again after seeking. Browser timing depends on the browser's existing Automation and JavaScript permissions. Notchus does not change those settings.

While Lyrics is open, Notchus sends the current title and available artist name to [LRCLIB](https://lrclib.net/docs). It checks the duration locally when available and caches matches in memory. Some tracks only have untimed words or no matching entry.

## System tab (Battery, RAM & Storage)

Click the battery icon next to the clock on Home or choose **All tools → System**.

- **RAM** shows a live grid of measured app memory. Each app gets a color and a share of the 160 squares proportional to its footprint. Hover over a square or scroll the ranked list for exact values, including apps too small for a square. Embedded helpers count toward their parent app. The grid excludes unreadable processes and services outside app bundles, so its total can differ from the system-wide RAM estimate. App names and footprints stay in memory.
- **Storage** shows used and free startup disk space and changes since the earliest available reading in the last week. Usage is based on the volume’s reported free space. Reclaimable caches can make other availability estimates differ.
- **Battery** opens directly on a 24-hour graph with measured lows and highs. Switch to the last hour or week, or hover to inspect a reading. Mint marks along the baseline show external power. Gaps indicate more than 45 minutes between readings. If a live reading disappears, a recent value is labeled with its time and the app retries.

In Storage, choose **Downloads** to review the largest files, including nested downloads. **Folders** ranks top-level folders by the combined sizes of eligible files. Select a folder to inspect it. The scanner skips hidden items, links, app packages and common unfinished downloads. File sizes are logical sizes. Select individual files or the largest ten and review the list before confirming **Move to Trash**. The app rechecks identity, size, modification time and location first. It never empties the Trash.

**Screenshots** combines the configured macOS capture folder with screenshots found by Spotlight in your home folder. Click thumbnails to select one or more screenshots, or choose **Select all**. The magnifier reveals the original in Finder. **Review selection** shows the filenames, locations and sizes. **Move to Trash** rechecks that each original is unchanged and still in the screenshot library before moving it. macOS may request access to Downloads, Desktop or Documents. Screenshots missing from the index and outside the configured folder may not appear.

System totals refresh every five seconds while the tab is open. Notchus stores a local sample about every five minutes while running and keeps seven days in Application Support. App footprints are queried only while the RAM view is open.

On first open, Notchus reads the local macOS power log for available history. It keeps up to seven days of charge readings in Application Support and samples about every five minutes while running. Remaining time comes from macOS when available.

- Drain warnings use uninterrupted time awake on battery. After four earlier half-hour windows, the comparison uses their median rate. A warning requires at least twice the usual loss, a difference of at least four percentage points, and a drop of at least six points. While learning, the fallback threshold is 15 points in 30 minutes.
- After 14 days since startup, including sleep, the tab suggests shutting down. The reminder never triggers a shutdown.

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
