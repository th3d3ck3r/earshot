# Research notes

Findings from reading chiaki-ng's public headers (main branch, December 2026). Verify against the pinned tag after `scripts/bootstrap.sh`.

## The protocol

- Remote Play is proprietary; all open clients derive from Chiaki. Session setup: UDP discovery (9302 on PS5, 987 on PS4), one-time PIN registration (needs the PSN account ID), handshake on TCP 9295, then streaming over Takion (custom UDP) on 9296/9297.
- Chiaki-era clients speak protocol version 12; Sony's app and the P5M fork speak version 20.

## chiaki-ng library API that Earshot uses

| Need | API | Notes |
| --- | --- | --- |
| Start/stop | `chiaki_session_init/start/stop/join/fini` | `ChiakiConnectInfo` holds host, regist key, morning, PSN account ID, video profile |
| Smallest video | `ChiakiConnectVideoProfile {width, height, max_fps, bitrate, codec}` | Presets go down to 360p and 30 fps |
| **Disable video?** | `ChiakiConnectInfo.audio_video_disabled` (`ChiakiDisableAudioVideo`) | Field exists. Enum values not yet located. **Top Phase 0 test.** |
| Drop video | `chiaki_session_set_video_sample_cb` | Callback returns `bool`; return `true` without decoding |
| Audio | `chiaki_opus_decoder_init/set_cb/get_sink` + `chiaki_session_set_audio_sink` | Decoder hands back `int16_t` PCM + sample count; settings callback gives channels and rate |
| Haptics | `chiaki_session_set_haptics_sink` | A separate audio-like stream for the DualSense |
| Input | `chiaki_session_set_controller_state(ChiakiControllerState*)` | Buttons bitmask, L2/R2 0–255, sticks int16, touch, gyro/accel/orientation |
| Events | `ChiakiEventType` | CONNECTED, QUIT, RUMBLE, TRIGGER_EFFECTS, LED_COLOR, HAPTIC_INTENSITY, … |
| Ping | `ChiakiSession.rtt_us` | Round-trip time in microseconds |
| Loss | `ChiakiStreamConnection.packet_stats` (`ChiakiPacketStats`), `measured_bitrate` | Exact getter to confirm |
| Logging | `chiaki_log_init(log, mask, cb, user)` | |

## Build

- CMake options to turn off: `CHIAKI_ENABLE_GUI`, `CHIAKI_ENABLE_CLI`, `CHIAKI_ENABLE_TESTS`, `CHIAKI_ENABLE_FFMPEG_DECODER`, `CHIAKI_ENABLE_STEAMDECK_NATIVE`, `CHIAKI_ENABLE_SETSU`, `CHIAKI_ENABLE_STEAM_SHORTCUT`.
- Keep `CHIAKI_LIB_ENABLE_OPUS=ON`. Needs Python 3 with `protobuf` (nanopb codegen), OpenSSL, Opus, json-c, miniupnpc; curl, nanopb and jerasure build from submodules.

## Other clients on the Mac

Sony PS Remote Play (free), chiaki-ng (AGPL), P5M for Mac (AGPL, protocol v20), and App Store clients Asobi, Console Remote and RemoteLight. All are built around video; none has an audio-and-input-only mode.

## Sources

- https://github.com/streetpea/chiaki-ng (headers under `lib/include/chiaki/`, `CMakeLists.txt`)
- https://github.com/streetpea/chiaki-ng/issues/14 (haptics)
- https://patreon.com/gblandro (P5M for Mac)
- https://groups.google.com/g/quadstick/c/9VUt3-Zt1-o (input-only use by accessibility users)
