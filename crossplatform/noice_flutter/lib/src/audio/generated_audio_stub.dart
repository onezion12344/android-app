import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

/// Holds an [AudioSource] backed by generated audio and releases any platform
/// resources it owns (temporary file or Blob URL).
class GeneratedAudio {
  GeneratedAudio._(this.source);

  final AudioSource source;

  void dispose() {}
}

Future<GeneratedAudio> createGeneratedAudio(Uint8List wav, String key) {
  throw UnsupportedError('generated audio is not supported on this platform');
}
