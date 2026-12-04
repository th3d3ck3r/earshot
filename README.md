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
- Apple's Command Line Tools (`xcode-select --install`). Full Xcode is not needed.
- About 6 GB free disk space for the first build
- A PS4 or PS5 with Remote Play enabled, ideally on Ethernet

## Build

Easiest: download [`build-earshot.command`](build-earshot.command), put it in an empty folder (no spaces in the path) and double-click it. It checks your Mac, clones this repo with submodules, builds, runs the tests and offers to install the app.

From a clone:

```sh
git clone --recurse-submodules https://github.com/th3d3ck3r/earshot
cd earshot
./scripts/build.sh          # tools + OpenSSL + Opus + libchiaki + Earshot.app
for t in scripts/tests/*.sh; do "$t"; done
open build/Earshot.app
```

`scripts/build.sh` runs three steps, each safe to re-run and incremental:

| Script | Does |
| --- | --- |
| `scripts/bootstrap.sh` | Fetches submodules; installs CMake, Ninja, protobuf and protoc (via grpcio-tools) into a private `.tools/` venv (no Homebrew) |
| `scripts/build-chiaki.sh` | Builds OpenSSL, Opus, libevent and libchiaki as static arm64 libraries |
| `scripts/build-app.sh` | Compiles the Swift app with `swiftc` and signs it ad-hoc |

`project.yml` is kept for anyone who prefers working in Xcode via XcodeGen.

## Repository layout

```
App/            SwiftUI app entry, menu bar, stats window, settings
Core/           Bridging header + Swift wrapper around chiaki-ng's session
Audio/          Jitter buffer and AVAudioEngine output
Input/          GameController, keyboard and mouse to controller state
Feedback/       Adaptive triggers, rumble, DualSense haptics
Stats/          Latency/jitter/loss model with rolling history
Settings/       User preferences (@AppStorage)
scripts/        Build scripts; scripts/tests/ holds the test suite
Tests/          Swift unit tests
Vendor/         Submodules: chiaki-ng, Opus, OpenSSL, libevent (pinned)
docs/           Plan and research notes
```

## Licence

Earshot links chiaki-ng, which is licensed AGPL-3.0, so Earshot is licensed **AGPL-3.0-only** as well. See [LICENSE](LICENSE).

## Credits

- Live controller drawings: [DualShock Calibration GUI](https://github.com/dualshock-tools/dualshock-tools.github.io) by the_al (MIT).
- Controller icons: [Kenney Input Prompts](https://kenney.nl/assets/input-prompts) (CC0).
- Remote Play protocol: [chiaki-ng](https://github.com/streetpea/chiaki-ng) (AGPL-3.0).

Full licence texts: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
