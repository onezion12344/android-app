import 'dart:io';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

/// Writes the WAV payload to the app's temporary directory and exposes it as a
/// seekable file source. Seekability matters for looped playback.
class GeneratedAudio {
  GeneratedAudio._(this.source, this._file);

  final AudioSource source;
  final File _file;

  void dispose() {
    // Best effort: the player may still hold the file open on some platforms.
    try {
      if (_file.existsSync()) _file.deleteSync();
    } on FileSystemException {
      // Ignore: the OS will clean up the temporary directory eventually.
    }
  }
}

Future<GeneratedAudio> createGeneratedAudio(Uint8List wav, String key) async {
  final directory = Directory('${Directory.systemTemp.path}/noice_generated');
  await directory.create(recursive: true);
  final file = File('${directory.path}/$key.wav');
  await file.writeAsBytes(wav, flush: true);
  return GeneratedAudio._(AudioSource.file(file.path), file);
}
