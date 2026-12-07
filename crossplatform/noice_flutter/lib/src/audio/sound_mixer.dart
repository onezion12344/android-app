import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/library_manifest.dart';
import 'library_audio_source.dart';

/// Where a voice is in its playback lifecycle.
enum VoicePhase {
  /// Loading metadata/audio.
  loading,

  /// Audible.
  playing,

  /// Held by the user, but still part of the mix.
  paused,

  /// Non-contiguous sound waiting out its silence gap.
  waiting,
}

/// One active sound in the mix.
///
/// This mirrors the Android `LocalSoundPlayer`:
///  * free segments only (the prototype has no subscription),
///  * contiguous sounds loop `segment -> self-bridge -> segment ...`,
///  * non-contiguous sounds wait a random gap between clips,
///  * volume is squared before it reaches the audio sink.
class SoundVoice {
  SoundVoice._(this.sound, this._player, this._random);

  final SoundInfo sound;
  final AudioPlayer _player;
  final Random _random;

  double _volume = 1.0;
  double _currentVolume = 0;
  double _masterVolume = 1;
  VoicePhase _phase = VoicePhase.loading;
  bool _userPaused = false;
  bool _disposed = false;
  Timer? _gapTimer;
  int _fadeGeneration = 0;
  StreamSubscription<PlayerState>? _stateSubscription;

  VoidCallback? _onChanged;

  /// Per-sound volume in `[0, 1]`.
  double get volume => _volume;

  VoicePhase get phase => _phase;
  bool get isPlaying => _phase == VoicePhase.playing;
  bool get isLoading => _phase == VoicePhase.loading;
  bool get isWaiting => _phase == VoicePhase.waiting;

  /// Squared volume, matching `getScaledVolume()` in LocalSoundPlayer.kt.
  double get _targetVolume =>
      (_volume * _volume * _masterVolume).clamp(0.0, 1.0);

  Future<void> prepare() async {
    final free = sound.freeSegments;
    if (free.isEmpty) {
      throw StateError('sound ${sound.id} has no free segments');
    }

    if (sound.isContiguous) {
      // Android queues a random free segment followed by a bridge segment.
      // Every contiguous sound in the bundled library has exactly one free
      // segment, so the bridge is always the self-bridge.
      final segment = free[_random.nextInt(free.length)];
      final bridgeName = '${segment.name}_${segment.name}';
      await _player.setAudioSources([
        libraryAudioSource(sound.assetPathFor(segment.name), tag: sound.id),
        libraryAudioSource(sound.assetPathFor(bridgeName), tag: sound.id),
      ]);
      await _player.setLoopMode(LoopMode.all);
    } else {
      final segment = free[_random.nextInt(free.length)];
      await _player.setAudioSources([
        libraryAudioSource(sound.assetPathFor(segment.name), tag: sound.id),
      ]);
      await _player.setLoopMode(LoopMode.off);
    }

    _stateSubscription = _player.playerStateStream.listen(_handlePlayerState);
  }

  Future<void> start(double masterVolume) async {
    _masterVolume = masterVolume;
    // The user may have paused the tile while its assets were loading.
    if (_userPaused) {
      _phase = VoicePhase.paused;
      _notify();
      return;
    }
    _phase = VoicePhase.playing;
    _currentVolume = 0;
    await _player.setVolume(0);
    _notify();
    unawaited(_player.play());
    await _fadeTo(_targetVolume, const Duration(milliseconds: 500));
  }

  Future<void> pause() async {
    _userPaused = true;
    _gapTimer?.cancel();
    _phase = VoicePhase.paused;
    _notify();
    await _fadeTo(0, const Duration(milliseconds: 300));
    if (_disposed || !_userPaused) return;
    await _player.pause();
  }

  Future<void> resume() async {
    _userPaused = false;
    if (!sound.isContiguous &&
        _player.processingState == ProcessingState.completed) {
      await _playNextSegment();
      return;
    }

    _phase = VoicePhase.playing;
    _notify();
    unawaited(_player.play());
    await _fadeTo(_targetVolume, const Duration(milliseconds: 400));
  }

  Future<void> stop() async {
    _userPaused = true;
    _gapTimer?.cancel();
    await _fadeTo(0, const Duration(milliseconds: 200));
    if (_disposed) return;
    await _player.stop();
  }

  void setVolume(double value) {
    _volume = value.clamp(0.0, 1.0);
    _fadeGeneration++; // cancel an in-flight fade
    _currentVolume = _targetVolume;
    unawaited(_player.setVolume(_currentVolume));
    _notify();
  }

  void applyMasterVolume(double masterVolume) {
    _masterVolume = masterVolume;
    _fadeGeneration++;
    _currentVolume = _targetVolume;
    unawaited(_player.setVolume(_currentVolume));
  }

  void dispose() {
    _disposed = true;
    _gapTimer?.cancel();
    _fadeGeneration++;
    _stateSubscription?.cancel();
    unawaited(_player.dispose());
  }

  void _handlePlayerState(PlayerState state) {
    if (_disposed) return;

    if (state.processingState == ProcessingState.completed) {
      if (!sound.isContiguous && !_userPaused) {
        // The stream can report `completed` more than once; only arm the gap
        // timer on the transition into the waiting state.
        if (_phase != VoicePhase.waiting) {
          _phase = VoicePhase.waiting;
          _scheduleNextSegment();
        }
      } else {
        _phase = VoicePhase.paused;
      }
      _notify();
      return;
    }

    if (_userPaused) {
      if (_phase != VoicePhase.paused) {
        _phase = VoicePhase.paused;
        _notify();
      }
      return;
    }

    final next = switch (state.processingState) {
      ProcessingState.loading ||
      ProcessingState.buffering => VoicePhase.loading,
      ProcessingState.ready =>
        state.playing ? VoicePhase.playing : VoicePhase.paused,
      ProcessingState.idle || ProcessingState.completed => VoicePhase.paused,
    };
    if (next != _phase) {
      _phase = next;
      _notify();
    }
  }

  void _scheduleNextSegment() {
    _gapTimer?.cancel();
    // Mirrors `30 + RANDOM.nextInt(maxSilence - 30)` in LocalSoundPlayer.kt.
    const minimumGap = 30;
    final span = sound.maxSilence - minimumGap;
    final seconds = span > 0 ? minimumGap + _random.nextInt(span) : 1;
    _gapTimer = Timer(Duration(seconds: seconds), () {
      if (_disposed || _userPaused) return;
      unawaited(_playNextSegment());
    });
  }

  Future<void> _playNextSegment() async {
    final free = sound.freeSegments;
    if (free.isEmpty) return;
    final segment = free[_random.nextInt(free.length)];
    try {
      await _player.setAudioSource(
        libraryAudioSource(sound.assetPathFor(segment.name), tag: sound.id),
      );
      if (_disposed || _userPaused) return;
      _phase = VoicePhase.playing;
      _currentVolume = 0;
      await _player.setVolume(0);
      _notify();
      unawaited(_player.play());
      await _fadeTo(_targetVolume, const Duration(milliseconds: 500));
    } catch (error, stack) {
      _phase = VoicePhase.paused;
      _notify();
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'noice audio',
          context: ErrorDescription('while starting the next segment'),
        ),
      );
    }
  }

  Future<void> _fadeTo(double target, Duration duration) async {
    final generation = ++_fadeGeneration;
    final steps = max(1, duration.inMilliseconds ~/ 25);
    final from = _currentVolume;
    final stepDelay = Duration(
      milliseconds: max(1, duration.inMilliseconds ~/ steps),
    );

    for (var step = 1; step <= steps; step++) {
      if (_disposed || generation != _fadeGeneration) return;
      final progress = step / steps;
      _currentVolume = from + (target - from) * progress;
      await _player.setVolume(_currentVolume);
      await Future<void>.delayed(stepDelay);
    }
    if (_disposed || generation != _fadeGeneration) return;
    _currentVolume = target;
  }

  void _notify() {
    if (!_disposed) _onChanged?.call();
  }
}

/// Holds every active voice. A sound can be mixed with any other sound, like
/// the Android app's sound mixer.
class SoundMixer extends ChangeNotifier {
  SoundMixer({
    AudioPlayer Function()? playerFactory,
    Random? random,
    double masterVolume = 1.0,
  }) : this._(
         playerFactory ?? AudioPlayer.new,
         random ?? Random(),
         masterVolume,
       );

  SoundMixer._(this._playerFactory, this._random, this._masterVolume);

  final Map<String, SoundVoice> _voices = {};
  final AudioPlayer Function() _playerFactory;
  final Random _random;
  double _masterVolume;
  bool _disposed = false;

  List<SoundVoice> get voices => List.unmodifiable(_voices.values);
  int get activeCount => _voices.length;
  bool get isPlaying => _voices.values.any((voice) => voice.isPlaying);
  bool get isWaiting => _voices.values.any((voice) => voice.isWaiting);
  bool get hasVoices => _voices.isNotEmpty;
  double get masterVolume => _masterVolume;

  SoundVoice? voiceFor(String soundId) => _voices[soundId];

  /// Play/pause a sound without removing it from the mix.
  Future<void> toggle(SoundInfo sound) async {
    final existing = _voices[sound.id];
    if (existing == null) {
      await add(sound);
      return;
    }

    if (existing.isPlaying || existing.isLoading) {
      await existing.pause();
    } else {
      await existing.resume();
    }
    _notify();
  }

  Future<void> add(SoundInfo sound) async {
    if (_disposed || _voices.containsKey(sound.id)) return;

    final voice = SoundVoice._(sound, _playerFactory(), _random);
    voice._onChanged = _notify;
    _voices[sound.id] = voice;
    _notify();

    try {
      await voice.prepare();
      if (_disposed || _voices[sound.id] != voice) {
        voice.dispose();
        return;
      }
      await voice.start(_masterVolume);
    } catch (_) {
      _voices.remove(sound.id);
      voice.dispose();
      _notify();
      rethrow;
    }
    _notify();
  }

  Future<void> remove(String soundId) async {
    final voice = _voices.remove(soundId);
    if (voice == null) return;
    _notify();
    await voice.stop();
    voice.dispose();
  }

  Future<void> pauseAll() async {
    await Future.wait(_voices.values.map((voice) => voice.pause()));
    _notify();
  }

  Future<void> resumeAll() async {
    await Future.wait(_voices.values.map((voice) => voice.resume()));
    _notify();
  }

  Future<void> stopAll() async {
    final voices = _voices.values.toList(growable: false);
    _voices.clear();
    _notify();
    for (final voice in voices) {
      await voice.stop();
      voice.dispose();
    }
  }

  void setVolume(String soundId, double volume) {
    _voices[soundId]?.setVolume(volume);
    _notify();
  }

  void setMasterVolume(double volume) {
    _masterVolume = volume.clamp(0.0, 1.0);
    for (final voice in _voices.values) {
      voice.applyMasterVolume(_masterVolume);
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final voice in _voices.values) {
      voice.dispose();
    }
    _voices.clear();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}
