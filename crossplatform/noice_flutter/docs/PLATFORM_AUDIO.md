# Platform audio notes

This document describes how the prototype maps onto each platform's audio
stack, what is configured, and what is still unverified. It deliberately does
**not** claim that Apple background audio works: the capability is declared and
configured, but no Apple device or simulator was available for this build.

## Signal paths

There are two kinds of audio:

1. **Bundled library loops** — MP3 segments from
   `assets/library/segments/<sound>/<segment>/128k.mp3`, played by
   `just_audio`. Contiguous sounds loop a two-item playlist
   `[segment, self-bridge]`; non-contiguous sounds play one clip and then wait a
   random silence before the next.
2. **Generated audio** — the noise generator and focus pad produce a
   `Float64List` of samples in Dart. `encodeWav()` adds a 44-byte RIFF/WAVE
   header (mono, 16-bit PCM), and `GeneratedLoopPlayer` loops it with
   `LoopMode.one`.

Volume is `volume² × masterVolume` before it reaches the sink, matching
`getScaledVolume()` in the Android `LocalSoundPlayer`. Play/pause ramps the
volume over 300–500 ms instead of hard-cutting.

## iOS and iPadOS

- **Playback engine.** `just_audio` uses AVFoundation (`AVPlayer` /
  `AVQueuePlayer`). Playlist items are `asset:///assets/...` URLs resolved by
  the plugin; `LoopMode.all` repeats the segment + bridge playlist.
- **Generated audio.** `generated_audio_io.dart` writes the WAV bytes to
  `Directory.systemTemp/noice_generated/<key>.wav` and gives AVPlayer a file
  URL. A file (rather than a Dart stream) is used because looping and seeking
  need a seekable source.
- **Audio session.** `audio_session` is configured with:
  - category `AVAudioSessionCategoryPlayback`
  - option `AVAudioSessionCategoryOptions.mixWithOthers`
  - mode `default`

  `playback` keeps audio alive when the screen locks; `mixWithOthers` means
  other apps' audio is not interrupted, matching the fork's decision never to
  request Android audio focus. `just_audio` activates the session on play.
- **Background audio.** `ios/Runner/Info.plist` now contains
  `UIBackgroundModes = [audio]`. Without it iOS suspends the app shortly after
  it leaves the foreground. With it, AVPlayer playback can continue; the app
  must still be tested on a device, including lock-screen controls.
- **Now Playing / remote commands.** `audio_service` creates an
  `MPNowPlayingInfoCenter` entry and handles play/pause/stop. The prototype
  reports a single synthetic item ("Noice — N sounds") because the mixer is not
  a queue.
- **Interruptions.** Calls, Siri and other interruptions are delivered by
  AVAudioSession. `audio_session`/`just_audio` handle the common cases; the
  prototype does not add custom resume-after-interruption policy. This needs
  device testing.
- **Known iOS gaps.** No CarPlay, no lock-screen artwork, no per-sound Now
  Playing metadata, no handling of route changes beyond the plugin defaults,
  and no verification on a physical device.

## macOS

- **Playback engine.** Same AVFoundation path as iOS via `just_audio`.
- **Generated audio.** Same temporary-file approach, inside the app sandbox
  container.
- **Background.** macOS apps keep running when unfocused; there is no
  `UIBackgroundModes` equivalent. `audio_service` integrates with the Now
  Playing panel and media keys.
- **Sandbox.** The generated macOS runner enables App Sandbox. Audio output and
  reading bundled assets require no additional entitlement; no microphone
  entitlement is requested. If the app is later distributed outside the App
  Store, notarisation and hardened runtime are separate release tasks.
- **Known macOS gaps.** Not compiled or run here (needs Xcode). The media-key
  and Now Playing behaviour is untested.

## Web

- **Playback engine.** `just_audio_web` drives an HTML `<audio>` element.
  `LoopMode.all` playlists are handled by swapping `src` on `ended`.
- **Library segments.** `library_audio_source_web.dart` resolves the segment to
  a same-origin HTTP URL (`<base>/assets/assets/library/...`) and lets the
  browser stream and range-request the MP3. This is deliberate: just_audio's
  cross-platform `AudioSource.asset` base64-encodes the whole file into a data
  URL on web, which is wasteful for 1–2 MB clips and can hit browser data-URL
  limits. Native builds keep using `AudioSource.asset`, which extracts to a
  cache file.
- **Generated audio.** `generated_audio_web.dart` creates a `Blob` from the WAV
  bytes and passes `URL.createObjectURL(blob)` to the player. The URL is revoked
  when the controller is disposed. This avoids base64 data-URI size limits and
  lets the browser stream the buffer.
- **Autoplay policy.** Browsers block audio until a user gesture. Every play
  control is a tap, so playback starts inside the gesture. `audio_service`
  initialisation itself does not start audio.
- **Media session.** `audio_service_web` maps the handler to the browser Media
  Session API (metadata, play/pause/stop action handlers) when available; it is
  a no-op otherwise. This gives a lock-screen/OS media overlay on supported
  browsers.
- **Background tabs.** Audio normally continues when a tab is backgrounded, but
  browsers may throttle timers or suspend tabs. The prototype has no
  non-contiguous sound in the bundled subset except thunder, whose gap timer
  could be delayed in a background tab. Media Session play/pause actions still
  reach the handler.
- **Known web gaps.** HTML audio is not gapless: the transition from a segment
  to its bridge (and back) can have a small audible gap. There is no Web Audio
  graph, no per-sample scheduling, and no crossfade. Safari's Media Session
  support and background behaviour differ from Chromium and were not tested.
- **No audio focus.** The web has no equivalent of Android audio focus; two
  tabs can play simultaneously. `mixWithOthers` has no meaning here.

## Android (not a target, for parity)

The existing app uses Media3/ExoPlayer with an `AssetDataSource` for bundled
segments and deliberately never requests audio focus. This prototype does not
build an Android runner, but `just_audio` and `audio_service` would map to the
same concepts if Android were added later.

## Why not real-time synthesis yet

Generating a finite WAV and looping it is simple, portable and easy to verify,
but it is not a true real-time generator:

- Parameters cannot change smoothly while playing (changing colour restarts the
  loop).
- The loop point is fixed; a 20 s white-noise loop and a 60 s pad loop repeat.
- It costs memory (about 1.8 MB per 20 s mono 44.1 kHz buffer) and a short
  generation pause on first use.

For production, the natural upgrade is a platform audio source node:

- **Apple:** `AVAudioEngine` + `AVAudioSourceNode` (or `AVAudioUnitGenerator`)
  producing samples on the audio thread, with lock-free parameter updates.
- **Web:** an `AudioWorkletProcessor` feeding the Web Audio graph; white/pink/
  brown filters and the pad oscillators run in the worklet.
- **Android (if added):** `AudioTrack` in streaming mode, or Oboe.

That upgrade would also remove the web segment-to-bridge gap by scheduling
buffers in Web Audio instead of relying on HTML `<audio>`.

## Generated algorithms

- **White:** uniform random samples in `[-1, 1]`.
- **Pink:** six one-pole sections plus a direct term approximating
  −3 dB/octave, followed by a DC blocker.
- **Brown:** leaky integration of white noise (−6 dB/octave), followed by a DC
  blocker.
- **Focus pad:** five chord tones (A2, C3, E3, G3, B3), each a pair of detuned
  sines, multiplied by slow LFOs that complete whole cycles over the 60 s loop;
  a one-pole low-passed noise bed is added. The buffer is peak-normalised and
  given a 20 ms loop fade.

All generators are deterministic for a fixed seed, which the tests rely on.
