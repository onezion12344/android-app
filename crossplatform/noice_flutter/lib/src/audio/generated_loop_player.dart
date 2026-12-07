import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'generated_audio.dart';
import 'wav.dart';

/// Plays a generated, seamlessly looping buffer through just_audio.
///
/// One player is shared by every generated loop in a screen; generated
/// payloads are cached by key so switching noise colours does not re-synthesise
/// audio that has already been created.
class GeneratedLoopPlayer extends ChangeNotifier {
  GeneratedLoopPlayer({AudioPlayer Function()? playerFactory})
    : _playerFactory = playerFactory ?? AudioPlayer.new;

  final AudioPlayer Function() _playerFactory;
  final Map<String, GeneratedAudio> _cache = {};
  AudioPlayer? _player;
  String? _activeKey;
  double _volume = 0.6;
  bool _playing = false;
  bool _loading = false;
  int _generation = 0;
  bool _disposed = false;

  bool get isPlaying => _playing;
  bool get isLoading => _loading;
  String? get activeKey => _activeKey;
  double get volume => _volume;

  double get _scaledVolume => (_volume * _volume).clamp(0.0, 1.0);

  /// Toggles [key]. [generate] is only called when the loop is not cached.
  Future<void> toggleLoop({
    required String key,
    required Float64List Function() generate,
    required int sampleRate,
  }) async {
    if (_activeKey == key && _player != null) {
      if (_playing) {
        await pause();
      } else {
        await resume();
      }
      return;
    }

    await _startLoop(key: key, generate: generate, sampleRate: sampleRate);
  }

  Future<void> _startLoop({
    required String key,
    required Float64List Function() generate,
    required int sampleRate,
  }) async {
    final generation = ++_generation;
    _loading = true;
    _playing = false;
    _notify();

    try {
      var audio = _cache[key];
      if (audio == null) {
        // Let the loading indicator paint before the synchronous synthesis.
        await Future<void>.delayed(const Duration(milliseconds: 16));
        if (_disposed || generation != _generation) return;
        final samples = generate();
        final wav = encodeWav(samples, sampleRate: sampleRate);
        audio = await createGeneratedAudio(wav, key);
        _cache[key] = audio;
      }

      final player = _player ??= _playerFactory();
      await player.stop();
      await player.setAudioSource(audio.source);
      await player.setLoopMode(LoopMode.one);
      await player.setVolume(_scaledVolume);

      if (_disposed || generation != _generation) return;
      _activeKey = key;
      _playing = true;
      _loading = false;
      _notify();
      unawaited(player.play());
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _playing = false;
      _loading = false;
      _notify();
      rethrow;
    }
  }

  Future<void> pause() async {
    _playing = false;
    _notify();
    await _player?.pause();
  }

  Future<void> resume() async {
    final player = _player;
    if (player == null || _activeKey == null) return;
    _playing = true;
    _notify();
    unawaited(player.play());
  }

  Future<void> stop() async {
    _generation++;
    _playing = false;
    _loading = false;
    _activeKey = null;
    _notify();
    await _player?.stop();
  }

  void setVolume(double value) {
    _volume = value.clamp(0.0, 1.0);
    unawaited(_player?.setVolume(_scaledVolume));
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_player?.dispose());
    for (final audio in _cache.values) {
      audio.dispose();
    }
    _cache.clear();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}
