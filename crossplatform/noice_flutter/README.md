# Noice Flutter — cross-platform prototype

A prototype of the free Noice experience for **iPhone, iPad, macOS and the web**,
built as one Flutter/Dart codebase. It reads the same
`library-manifest.json` as the Android app, plays bundled free sound segments,
mixes several sounds with independent volume, and adds a small noise generator
and a generative focus pad.

This is a scaffold for evaluating the cross-platform direction, not a
production release. See [Status](#status) for exactly what has been built and
verified.

---

## Stack decision

**Flutter/Dart for all five targets** (iPhone and iPad share the iOS runner,
plus macOS desktop and web).

Why Flutter:

- One UI and audio codebase covers iOS, iPadOS, macOS and web without a second
  stack. The Android app stays untouched.
- `just_audio` has first-party implementations on Apple platforms and the web,
  and `audio_service`/`audio_session` provide the media session and audio
  session integration needed for background playback.
- Dart can synthesise PCM and wrap it in a WAV container, so the noise
  generator and focus pad use the same code on every platform while still
  playing through each platform's native audio pipeline (AVPlayer on Apple,
  HTML audio on web).

Kotlin Multiplatform + Compose Multiplatform was considered as the fallback.
It was not needed: no MVP requirement exceeded Flutter's capabilities. The
one area where Flutter is weaker — real-time audio synthesis and gapless web
playback — is documented in [docs/PLATFORM_AUDIO.md](docs/PLATFORM_AUDIO.md)
along with the native upgrade path. No second stack was started.

> **Note on Material:** this Flutter version ships Material as the separate
> official `material_ui` package (`package:material_ui/material_ui.dart`), which
> is what the generated runner and this code import.

---

## What the prototype does

- **Library** — groups and sounds parsed from the same manifest schema as the
  Android app (groups, tags, sounds, segments, `isFree`, `maxSilence`, inline
  SVG icons, per-clip attribution).
- **Playback** — one `just_audio` player per active sound, so sounds can be
  mixed. Play/pause per sound, per-sound volume, master volume, stop/remove.
- **Noise generator** — white, pink and brown noise, synthesised in Dart as a
  20 s seamless 16-bit PCM loop and played through the platform pipeline.
- **Focus pad** (optional scope) — an original generative A-minor-9 pad with
  slow LFOs and a low-passed noise bed, generated as a 60 s loop.
- **About** — platform status and in-app attribution for every bundled clip.

Deliberately absent: accounts, subscriptions, purchases, downloads, premium
badges, presets, alarms, casting, favourites and locale negotiation.

---

## Project layout

```
crossplatform/noice_flutter/
├── lib/
│   ├── main.dart                    # audio session + media session + app
│   └── src/
│       ├── app.dart                 # manifest gate, tabs, splash/error
│       ├── models/library_manifest.dart
│       ├── data/library_repository.dart
│       ├── audio/
│       │   ├── sound_mixer.dart     # per-sound voices, fades, gaps, bridges
│       │   ├── media_session.dart   # audio_service handler + audio_session
│       │   ├── noise_generator.dart
│       │   ├── focus_pad.dart
│       │   ├── wav.dart             # PCM → WAV, normalise, loop fade
│       │   ├── generated_loop_player.dart
│       │   └── generated_audio*.dart# temp file (io) / Blob URL (web)
│       └── ui/                      # library, tiles, mixer, noise, focus, about
├── assets/library/                  # trimmed manifest + bundled MP3 segments
├── docs/
│   ├── PLATFORM_AUDIO.md            # per-platform audio details and gaps
│   ├── ASSET_LICENSES.md            # generated per-clip attribution
│   └── pubspec_assets.yaml          # generated asset entries for --full sync
├── tool/sync_library_assets.py      # copies assets from the Android app
├── test/                            # 18 unit/asset-consistency tests
├── ios/ macos/ web/                 # generated runners
└── pubspec.yaml
```

The Android app, its assets and its Gradle files are not modified. The sync
script only reads them.

---

## Manifest parity with Android

The parser mirrors
`app/src/main/java/com/github/ashutoshgngwr/noice/repository/SoundRepository.kt`
and `engine/LocalSoundPlayer.kt`:

| Android behaviour | Prototype behaviour |
| --- | --- |
| `isPremium = segments.none { isFree }` | `SoundInfo.isPremium` |
| Free users hear only `isFree` segments | `freeSegments` used for every playlist |
| Segment path `segments/<sound>/<segment>/128k.mp3` | `assetPathFor()` |
| Bridge segments `<a>_<b>` generated, not in manifest | self-bridge `<seg>_<seg>` queued after each contiguous segment |
| Contiguous sound: segment → random bridge → segment | two-item loop `[segment, self-bridge]` |
| Non-contiguous: wait `30 + rand(maxSilence - 30)` seconds | same timer logic, `VoicePhase.waiting` |
| Volume is squared before the audio sink | `volume² × masterVolume` |
| Fade in/out | 300–500 ms volume ramps |
| No audio focus request | `.mixWithOthers` on Apple; web has no focus concept |

Every contiguous sound in the bundled library has exactly one free segment, so
the self-bridge is the only bridge needed. This was verified against the
assets by `test/library_manifest_test.dart`.

The prototype bundles a **trimmed manifest** containing 10 of the 31 sounds.
The segment lists (including non-free entries and their `isFree` flags) are
kept intact so the free-tier filtering is exercised, but only free segment
files are bundled. Non-free entries are never played.

---

## Platform matrix

| Platform | Runner | Playback | Generated audio | Background / focus | Verified here |
| --- | --- | --- | --- | --- | --- |
| iPhone / iPad (iOS 15+) | `ios/` | `just_audio` → AVPlayer / AVQueuePlayer | WAV in temp dir, looped by AVPlayer | `AVAudioSession.playback` + `.mixWithOthers`; `UIBackgroundModes=audio` added; Now Playing via `audio_service` | **No** — needs Xcode/macOS |
| macOS 12+ | `macos/` | same AVFoundation path | same | playback continues when unfocused; media keys via `audio_service` | **No** — needs Xcode/macOS |
| Web | `web/` | `just_audio_web` → HTML audio element | WAV bytes → Blob URL | Media Session API via `audio_service_web`; browser autoplay requires a user gesture (all controls are taps) | **Build yes** — release build on x86_64 Linux (GitHub Codespaces); browser runtime not tested |
| Android (not targeted) | — | Media3/ExoPlayer in the existing app | — | fork never requests focus | — |

Detailed differences, including what "background audio" actually requires on
each platform, are in [docs/PLATFORM_AUDIO.md](docs/PLATFORM_AUDIO.md).

---

## Build and run

Prerequisites: Flutter 3.50.x (Dart 3.14), Xcode 16+ for Apple targets, a
modern browser for web.

```bash
cd crossplatform/noice_flutter
flutter pub get

# Web (works on Linux)
flutter run -d chrome
# or a release build:
flutter build web --release
python3 -m http.server 8080 --directory build/web
# open http://localhost:8080
```

Apple targets must be built on macOS with Xcode:

```bash
# iOS / iPadOS (simulator or device)
flutter build ios --release
# or run on a simulator:
flutter run -d "iPhone 16"

# macOS
flutter build macos --release
flutter run -d macos
```

Notes:

- `flutter create` generated `ios/`, `macos/` and `web/`; no CocoaPods lockfiles
  are committed. The first Apple build runs `pod install` automatically.
- Signing/team configuration is required for a device build. For a
  simulator-only check, `flutter build ios --simulator` needs no signing.
- The iOS background mode is already in `ios/Runner/Info.plist`. This only
  declares the capability; background behaviour still needs device testing.
- On macOS the app is sandboxed by the generated entitlements. Audio output and
  reading bundled assets need no extra entitlement; the generated WAV is
  written inside the sandbox container's temporary directory.

### Tests and analysis

```bash
flutter analyze
flutter test
```

The tests cover manifest parsing, free/premium filtering, asset-path
consistency (every free segment and required self-bridge exists on disk), the
noise/pad generators, and WAV encoding.

---

## Bundled audio and licensing

The prototype bundles **10 sounds / 20 MP3 files (~10.8 MB)** covering all six
manifest groups: white, pink and brown noise; rain; thunder; soft wind; fan;
campfire; birds; train.

To restore or expand the library, run the sync script from
`crossplatform/noice_flutter`:

```bash
# current prototype subset
python3 tool/sync_library_assets.py

# complete bundled library: 31 sounds, 61 MP3 segments (~59 MB)
python3 tool/sync_library_assets.py --full

# also copy localized manifests (implies --full)
python3 tool/sync_library_assets.py --full --all-locales
```

The script reads only from `app/src/main/assets/library/` and writes to
`assets/library/`. It never modifies the Android app.

**Important:** Flutter asset directory entries are not recursive. After
`--full`, replace the `assets:` list in `pubspec.yaml` with the contents of the
regenerated `docs/pubspec_assets.yaml` (the script prints its path). The
committed list matches the 10-sound subset.

### Licensing

- The Noice Android app and this fork are **GPL-3.0**. The full text is in the
  repository root `LICENSE`.
- Audio clips retain their original licences, mostly **CC-BY-3.0**; some icons
  are GPL-3.0-only. Per-sound sources, authors and licences are in the manifest
  and reproduced in [docs/ASSET_LICENSES.md](docs/ASSET_LICENSES.md) and in the
  app's **About** tab. Attribution must be preserved when redistributing.
- The noise generator, focus-pad synthesis, WAV encoder and all Dart UI code in
  this directory are original to this prototype.

---

## Status

### Verified

The final build ran natively on an **x86_64 GitHub Codespace** (2 vCPU, Ubuntu
22.04) with the official Flutter 3.50.2 / Dart 3.14.2 stable SDK. An earlier
session ran the analyzer and tests with the same x86_64 SDK under qemu/binfmt
on an aarch64 host; both runs agree.

- `flutter analyze` — **No issues found**.
- `flutter test` — **18 tests passed** (manifest parsing, free/premium
  filtering, asset-path consistency, noise/pad generators, WAV encoding).
- `dart format --output=none --set-exit-if-changed lib test` — clean
  (29 files, 0 changed).
- `flutter build web --release --no-wasm-dry-run --no-web-resources-cdn` —
  **succeeded** (dart2js 47.4 s). `build/web/` contains `index.html`,
  `flutter_bootstrap.js`, `main.dart.js` (3,044,730 bytes, SHA-256
  `a24adb1e…`) and all 20 bundled MP3 segments.
- Serving `build/web` with `python3 -m http.server`: `/`, `main.dart.js`,
  `flutter_bootstrap.js`, `manifest.json`, `AssetManifest.bin.json`, the
  library manifest and a segment all returned **HTTP 200**.

### Not verified

- **Browser runtime.** The build host had no Chromium/Chrome, so the app was
  not loaded in a browser: no screenshot, click-through, play/pause or
  audio-output test. Build integrity and static analysis are verified; the
  DOM/audio runtime path is not.
- **iOS / iPadOS / macOS.** The runners are generated and committed, but Apple
  targets require macOS + Xcode (CocoaPods, signing), which was not available.
  Nothing was compiled or run for Apple platforms.
- **Background audio, audio focus/interruptions, device playback.** Configured
  (audio session category, `.mixWithOthers`, `UIBackgroundModes=audio`) but
  completely unverified on hardware.
- **Runtime audio on any platform.** Only unit-level DSP and manifest tests ran;
  no sound was played back during this session.

To re-run the web check on any x86_64/arm64 host, use the commands in
[Build and run](#build-and-run); the release build took 47 s on 2 vCPUs.

---

## Next steps for a real iOS / iPadOS / macOS release

1. **Build and run on Apple hardware.** `flutter build ios --release
   --no-codesign` on macOS, then run on a simulator and a device. Repeat for
   macOS. Fix any plugin/Xcode version drift; commit `Podfile.lock`.
2. **Verify the audio session and background behaviour.** Test lock-screen
   controls, calls/Siri interruptions, route changes (headphones, AirPlay),
   and backgrounding with the screen locked. The category, mixing option and
   `UIBackgroundModes=audio` are configured, but only device testing can prove
   them.
3. **Decide the distribution licence.** This fork is GPL-3.0. App Store terms
   and GPLv3 have historically been incompatible; a real App Store release
   needs a legal review or a different licensing arrangement consistent with
   the original project. Direct distribution (TestFlight/internal, notarised
   DMG, F-Droid-style) avoids some of this.
4. **Complete the library and localisation.** Run
   `tool/sync_library_assets.py --full --all-locales`, update the pubspec asset
   list, and add the Android app's primary-locale manifest negotiation
   (`library-manifest.json.<tag>` with fallback to the base manifest).
5. **Production audio.** Replace the generated WAV loop with
   `AVAudioSourceNode` on Apple and an `AudioWorklet` on web for real-time
   parameter changes and gapless playback; keep the WAV path as a fallback.
6. **Product features.** Presets, favourites, alarms, sleep timer, persistence
   of the mix and volumes, accessibility labels, iPad/macOS layouts, and a
   proper Now Playing item per mix.
7. **Web deployment.** Serve over HTTPS with correct MP3 MIME types, verify
   Media Session support in Safari and Chromium, and decide between the
   CanvasKit and HTML renderers for text-heavy accessibility.
8. **Release engineering.** App icons, launch screens, privacy manifest
   (`PrivacyInfo.xcprivacy`), versioning, CI on macOS runners, and screenshot
   tests.
