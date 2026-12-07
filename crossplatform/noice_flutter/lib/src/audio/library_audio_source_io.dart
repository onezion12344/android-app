import 'package:just_audio/just_audio.dart';

AudioSource libraryAudioSource(String assetPath, {dynamic tag}) {
  return AudioSource.asset(assetPath, tag: tag);
}
