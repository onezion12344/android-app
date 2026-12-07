import 'package:flutter/widgets.dart';

import 'src/app.dart';
import 'src/audio/media_session.dart';
import 'src/audio/sound_mixer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final mixer = SoundMixer();

  try {
    await configureAudioSession();
  } catch (error, stack) {
    debugPrint('audio session configuration failed: $error\n$stack');
  }

  // A missing media session must never prevent playback; the UI controls the
  // mixer directly.
  await initMediaSession(mixer);

  runApp(NoiceApp(mixer: mixer));
}
