import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';

import 'sound_mixer.dart';

/// Bridges the mixer to the platform media session (iOS/macOS Now Playing,
/// web Media Session API, Android notification). The prototype only needs
/// transport controls and a "now playing" title, so this is deliberately
/// smaller than the Android `SoundPlaybackService`.
class NoiceAudioHandler extends BaseAudioHandler {
  NoiceAudioHandler(this._mixer) {
    _mixer.addListener(_sync);
    _sync(force: true);
  }

  final SoundMixer _mixer;
  String _lastSignature = '';

  void _sync({bool force = false}) {
    final signature = '${_mixer.activeCount}:${_mixer.isPlaying}';
    if (!force && signature == _lastSignature) return;
    _lastSignature = signature;

    final playing = _mixer.isPlaying;
    final hasVoices = _mixer.hasVoices;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.stop,
        ],
        systemActions: const {MediaAction.stop},
        androidCompactActionIndices: const [0, 1],
        processingState: hasVoices
            ? AudioProcessingState.ready
            : AudioProcessingState.idle,
        playing: playing,
        updatePosition: Duration.zero,
      ),
    );

    mediaItem.add(
      hasVoices
          ? MediaItem(
              id: 'noice.mix',
              title: 'Noice',
              artist:
                  '${_mixer.activeCount} '
                  '${_mixer.activeCount == 1 ? 'sound' : 'sounds'}',
            )
          : null,
    );
  }

  @override
  Future<void> play() => _mixer.resumeAll();

  @override
  Future<void> pause() => _mixer.pauseAll();

  @override
  Future<void> stop() async {
    await _mixer.stopAll();
    await super.stop();
  }

  Future<void> setVolume(double volume) async {
    _mixer.setMasterVolume(volume);
  }
}

/// Configures the shared audio session.
///
/// The Android fork deliberately never requests audio focus; the closest Apple
/// equivalent is the `.mixWithOthers` category option, which lets music from
/// other apps keep playing. Background playback additionally requires
/// `UIBackgroundModes: audio` in Info.plist (documented in the README).
Future<void> configureAudioSession() async {
  if (kIsWeb) return;
  final session = await AudioSession.instance;
  await session.configure(
    const AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playback,
      avAudioSessionCategoryOptions:
          AVAudioSessionCategoryOptions.mixWithOthers,
      avAudioSessionMode: AVAudioSessionMode.defaultMode,
      androidAudioAttributes: AndroidAudioAttributes(
        contentType: AndroidAudioContentType.music,
        usage: AndroidAudioUsage.media,
      ),
    ),
  );
}

/// Initialises `audio_service` and returns the handler, or `null` when the
/// platform has no usable media session (for example a browser without the
/// Media Session API). Failure must never prevent audio playback.
Future<NoiceAudioHandler?> initMediaSession(SoundMixer mixer) async {
  try {
    return await AudioService.init(
      builder: () => NoiceAudioHandler(mixer),
      config: const AudioServiceConfig(
        androidNotificationChannelId:
            'com.github.ashutoshgngwr.noice.flutter.channel',
        androidNotificationChannelName: 'Noice playback',
        androidNotificationOngoing: true,
      ),
    );
  } catch (error, stack) {
    debugPrint('audio_service unavailable: $error\n$stack');
    return null;
  }
}
