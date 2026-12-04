# Earshot

Low-latency PlayStation Remote Play for Apple Silicon Macs, with **no video**.

Watch your PS4/PS5 on the TV as usual. Earshot turns your Mac into a wireless controller hub and headphone source: it sends controller (or keyboard + mouse) input to the console and plays the game audio, but never decodes or shows video. You mute the TV; the Mac is the only sound.

> Earshot is not affiliated with or endorsed by Sony Interactive Entertainment. "PlayStation", "PS4", "PS5" and "DualSense" are trademarks of Sony Interactive Entertainment Inc.

## Status

Pre-alpha. Phase 0 (prove the idea on stock chiaki-ng) is next. See [docs/PLAN.md](docs/PLAN.md).

## Features (planned)

- Menu bar app with a small floating stats window (full, compact or pill mode)
- Live stats with sparklines: round-trip ping, audio delay, jitter, packet loss
- Live controller view (PS5 or PS4 style, matching what is connected): presses, stick positions, L2/R2 pressure
- Adaptive audio jitter buffer: Tight / Balanced / Safe presets
- Controllers via Apple's GameController framework: DualSense, DualShock 4, Xbox, MFi
- Keyboard + mouse mapping (mouse drives the right stick; middle click or V = R3, Left Shift = L3)
- DualSense adaptive triggers (USB or Bluetooth) and haptics (USB); rumble for other pads
- Pair with the console's 8-digit PIN, find it on the network, wake it from rest
- Customizable look: accent colour, appearance, stats layout, window opacity
- Wake-on-LAN, PIN registration, optional microphone for party chat

## How it works

Earshot links [chiaki-ng](https://github.com/streetpea/chiaki-ng)'s C library, which implements the reverse-engineered Remote Play protocol (discovery, registration, session handshake, Takion over UDP). Earshot asks the console for the smallest video stream it allows and drops every video packet without decoding. Game audio (Opus) is decoded by chiaki-ng's Opus decoder, passed through a small adaptive jitter buffer, and played with `AVAudioEngine`.

```
Controller / keyboard / mouse ──▶ InputManager ──▶ chiaki session ──▶ PS5 ──HDMI──▶ TV (muted)
Headphones ◀── AudioEngine ◀── jitter buffer ◀── Opus decoder ◀────────┘
                                                 video packets ──▶ dropped
```

## Requirements

- Apple Silicon Mac, macOS 15 or later
- Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen), Homebrew
- A PS4 or PS5 with Remote Play enabled, ideally on Ethernet

## Build

```sh
./scripts/bootstrap.sh      # clones chiaki-ng at a pinned tag into Vendor/, installs brew deps
./scripts/build-chiaki.sh   # builds libchiaki (arm64, no GUI, no video decoder)
xcodegen generate           # creates Earshot.xcodeproj from project.yml
open Earshot.xcodeproj
```

## Repository layout

```
App/            SwiftUI app entry, menu bar, stats window, settings
Core/           Bridging header + Swift wrapper around chiaki-ng's session
Audio/          Jitter buffer and AVAudioEngine output
Input/          GameController, keyboard and mouse to controller state
Feedback/       Adaptive triggers, rumble, DualSense haptics
Stats/          Latency/jitter/loss model with rolling history
Settings/       User preferences (@AppStorage)
scripts/        Bootstrap and libchiaki build scripts
docs/           Plan and research notes
```

## Licence

Earshot links chiaki-ng, which is licensed AGPL-3.0, so Earshot is licensed **AGPL-3.0-only** as well. See [LICENSE](LICENSE).
