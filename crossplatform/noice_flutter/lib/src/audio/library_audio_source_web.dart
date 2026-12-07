import 'package:just_audio/just_audio.dart';

AudioSource libraryAudioSource(String assetPath, {dynamic tag}) {
  // Flutter serves declared assets under `<base href>/assets/<asset key>`; the
  // asset key itself starts with `assets/`, hence the doubled segment.
  final url = Uri.base.resolve('assets/$assetPath');
  return AudioSource.uri(url, tag: tag);
}
