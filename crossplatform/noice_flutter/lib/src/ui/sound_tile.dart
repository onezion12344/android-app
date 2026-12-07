import 'package:material_ui/material_ui.dart';

import '../audio/sound_mixer.dart';
import '../models/library_manifest.dart';
import 'sound_icon.dart';
import 'theme.dart';

class SoundTile extends StatelessWidget {
  const SoundTile({super.key, required this.sound, required this.mixer});

  final SoundInfo sound;
  final SoundMixer mixer;

  Future<void> _toggle(BuildContext context) async {
    try {
      await mixer.toggle(sound);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not play ${sound.name}: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return AnimatedBuilder(
      animation: mixer,
      builder: (context, _) {
        final voice = mixer.voiceFor(sound.id);
        final active = voice != null;
        final playing = voice?.isPlaying ?? false;
        final loading = voice?.isLoading ?? false;
        final waiting = voice?.isWaiting ?? false;

        return Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: active ? noiceSurfaceHigh : noiceSurface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: active
                  ? noiceAccent.withValues(alpha: 0.45)
                  : Colors.white.withValues(alpha: 0.05),
            ),
          ),
          child: Column(
            children: [
              InkWell(
                onTap: () => _toggle(context),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: noiceAccent.withValues(
                            alpha: active ? 0.16 : 0.08,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: SoundIcon(sound: sound),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sound.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      if (active)
                        IconButton(
                          tooltip: 'Remove from mix',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => mixer.remove(sound.id),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: loading
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : IconButton.filledTonal(
                                tooltip: waiting
                                    ? 'Play next clip'
                                    : (playing ? 'Pause' : 'Play'),
                                onPressed: () => _toggle(context),
                                icon: Icon(
                                  waiting
                                      ? Icons.hourglass_top_rounded
                                      : (playing
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              if (active)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.volume_up_rounded,
                        size: 18,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Slider(
                          value: voice.volume,
                          onChanged: (value) =>
                              mixer.setVolume(sound.id, value),
                        ),
                      ),
                      SizedBox(
                        width: 38,
                        child: Text(
                          '${(voice.volume * 100).round()}%',
                          textAlign: TextAlign.end,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String get _subtitle {
    if (!sound.isContiguous) {
      return 'Intermittent · silences up to ${sound.maxSilence ~/ 60} min';
    }
    return 'Continuous loop';
  }
}
