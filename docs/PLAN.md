# Plan

Full plan and research: https://claude.ai/artifact/STtxM46ZSgZxHvkwjQ1NdP
UI mockup: https://claude.ai/artifact/BwBnU2asuMMP1Z2rNzpUwT

## Decisions

- Apple Silicon only, macOS 15+.
- The TV keeps showing the game; the user mutes the TV, so the Mac is the only sound.
- Menu bar app plus a small floating stats window (full / compact / pill).
- Stats: round-trip ping, audio delay, jitter, packet loss, with live sparklines.
- Customizable: look, controller mapping, keyboard + mouse mapping, audio tuning.
- Free and open source (AGPL-3.0), built on chiaki-ng.

## Phase 0: prove it (1–2 days)

- [ ] Register the PS5 with stock chiaki-ng; stream at 360p/30
- [ ] Find `ChiakiDisableAudioVideo` values; does the console accept video disabled?
- [ ] Otherwise: skip decode in the video callback; does the session stay up 30+ minutes?
- [ ] Measure Mac audio lag vs TV picture (240 fps phone video, count frames)
- [ ] Measure button-to-TV reaction, normal client vs patched

Gate: stable session without decoding, and Mac audio within ~50 ms of the TV picture on Ethernet.

## Phase 1: minimal app (2–3 weeks)

- [ ] `build-chiaki.sh` produces a linkable libchiaki for arm64
- [x] Discovery and PIN pairing (`Registration`, `PairSheet`); Wake-on-LAN
- [ ] PSN sign-in to fetch the account ID automatically; regist keys in Keychain
- [ ] Session start/stop, video dropped, audio playing (`StreamSession`, `AudioEngine`)
- [ ] Controller input (`InputManager`)
- [ ] Menu bar UI and stats window wired to real data

## Phase 2: polish (3–4 weeks)

- [ ] Real packet-loss stat from `ChiakiPacketStats`
- [ ] Full button remapping UI; keyboard/mouse rebinding
- [x] First pass: adaptive triggers, rumble, DualSense haptics over USB (`DualSenseFeedback`)
- [ ] Test trigger effects game by game; confirm haptics stream format; light bar
- [ ] Mic upstream, Wake-on-LAN, connect at login
- [ ] Notarized build, Sparkle updates, Homebrew cask

## Phase 3: release

Public GitHub release under AGPL-3.0; announce to accessibility controller users and remote-play communities.
