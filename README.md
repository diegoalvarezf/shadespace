# Shadespace

A native macOS app that turns the MacBook notch into a small, quiet island. It stays hidden inside the notch and opens when you hover over it.

## Features

- **Now Playing**: Spotify and Apple Music with artwork, play/pause, skip, shuffle, repeat and seeking. Swipe horizontally over the island to change track. The system volume slider follows the current output, keyboard volume keys included.
- **Synced lyrics**: the current line follows the song, from [LRCLib](https://lrclib.net).
- **Drop a file on the notch**: three zones appear.
  - **Summarize**: on-device summaries of PDFs, text and Word documents, plus questions about them, using Apple Intelligence. Nothing leaves the Mac.
  - **Convert**: PNG ↔ JPG, and HEIC, WebP, TIFF or GIF to PNG/JPG. The original is never overwritten.
  - **AirDrop**: send the files to a nearby device.
  - **Tray**: keep files for later, drag them out into any app or AirDrop them.
- **Pomodoro**: 15, 25 or 50-minute focus sessions with short breaks and a long break every fourth session. While it runs, the countdown sits beside the notch and the pixel bot reacts to it: it blinks while you focus, bounces on breaks, dozes when paused and celebrates when a session ends.
- **Claude Code sessions**: connect Claude Code from the menu and, while an agent works, the pixel bot shows a line describing the current step (for example "Edit · RootView.swift +12 −3"). It types while working, raises a "!" when the agent needs you, and celebrates when it's done. An Agents page lists every session and its last step. When Claude Code asks for permission, the island opens with what it wants to run and Allow, Always (saving the rule Claude Code suggests) and Deny; with no answer in two minutes, it asks in the terminal as usual. Questions Claude asks you (AskUserQuestion) show up the same way, with their options as buttons. Hooks are added to `~/.claude/settings.json` next to your existing ones, after a backup, and are sent only to a local server on `127.0.0.1`.
- **Dibo**: the pixel robot from [diegoalvarezf.dev](https://diegoalvarezf.dev) lives beside the notch. His eyes follow the pointer; he blinks, slides half behind the camera to peek, crosses behind it to the other side, sleeps when you're away and dresses up for the season. Open the island and he walks along it, jumps down to the bottom edge, eats data bits, flips and grows. He gets hungry: feed him from the button next to his food, mood and energy bars. Click him and he hops; keep clicking and he gets angry, then dizzy. Drag him out of the notch and drop him anywhere on the screen: he lands on the bottom edge (by parachute from high up) and lives there, riding springs, headbutting bricks for a battery that makes him grow, travelling through pipes and eating bits. Double-click him to teleport between the notch and the desktop, glitching as he goes. In the notch he only talks about your agents, in Spanish or English: what Claude is doing in plain words ("Editing RootView.swift"), and when it's done or needs you. During a Pomodoro he keeps still and quiet. He types while agents work, turns into a tomato when a Pomodoro starts and cheers when a summary is ready.
- **Alerts**: charger connected, low battery, fully charged, AirPods connected with their battery levels.
- **Home**: clock, date and local weather when nothing is playing.
- **Any display**: on Macs without a notch or on an external monitor, the island opens from the top edge of the screen.

Settings live in the menu bar icon: lyrics, weather units, alerts, the bot and its color, an optional activity strip below the notch, and launch at login.

## Requirements

- macOS 14 or later
- AI summaries need macOS 26 with Apple Intelligence turned on. Without it, Shadespace shows an excerpt of the document instead.

## Privacy

- No accounts, analytics or telemetry.
- Music is read locally from Spotify and Music through Apple Events.
- Summaries run on the Mac's on-device model.
- Claude Code hook events are received on `127.0.0.1` only and need a per-install token; nothing is reachable from the network.
- Network requests are limited to lyrics (song title, artist, album and duration sent to LRCLib) and weather (location rounded to about 1 km, sent to [Open-Meteo](https://open-meteo.com)). Both can be turned off.

macOS asks for permission the first time Shadespace controls Spotify or Music, reads your location for weather, and uses Bluetooth for AirPods.

## Building

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml`.

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project Shadespace.xcodeproj -scheme Shadespace -configuration Debug -derivedDataPath build build
open build/Build/Products/Debug/Shadespace.app
```

To build in Release and install it in /Applications:

```bash
./scripts/install.sh
```

Run the tests:

```bash
xcodebuild test -project Shadespace.xcodeproj -scheme Shadespace -derivedDataPath build
```

Signing uses the development team set in `project.yml`. Change `DEVELOPMENT_TEAM` to your own to build it yourself.

## Project layout

```
Sources/Shadespace/
  App/        App entry point and menu bar menu
  Window/     Notch panel, geometry, hover tracking and file drops
  State/      Island state, settings and module registry
  UI/         Island views and shared components
  Modules/    NowPlaying, AI, Files, Tray, Share, Pomodoro, Agents, Companion,
              Battery, AirPods, Weather
Tests/        Unit tests
```

## License

[MIT](LICENSE)
