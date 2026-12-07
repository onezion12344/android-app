import 'dart:js_interop';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';
import 'package:web/web.dart' as web;

/// Creates a Blob URL for the WAV payload. The browser's HTML audio element
/// streams and loops it like any other URL.
class GeneratedAudio {
  GeneratedAudio._(this.source, this._url);

  final AudioSource source;
  final String _url;

  void dispose() {
    web.URL.revokeObjectURL(_url);
  }
}

Future<GeneratedAudio> createGeneratedAudio(Uint8List wav, String key) async {
  final blob = web.Blob(
    [wav.toJS].toJS,
    web.BlobPropertyBag(type: 'audio/wav'),
  );
  final url = web.URL.createObjectURL(blob);
  return GeneratedAudio._(AudioSource.uri(Uri.parse(url), tag: key), url);
}
