import 'package:material_ui/material_ui.dart';

import '../audio/sound_mixer.dart';
import 'theme.dart';

/// Compact transport above the navigation bar plus a sheet with per-sound
/// volume sliders.
class MixerBar extends StatelessWidget {
  const MixerBar({super.key, required this.mixer});

  final SoundMixer mixer;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: mixer,
      builder: (context, _) {
        if (!mixer.hasVoices) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final playing = mixer.isPlaying;
        final waiting = !playing && mixer.isWaiting;
        final count = mixer.activeCount;

        return Material(
          color: noiceSurfaceHigh,
          child: InkWell(
            onTap: () => _showMixerSheet(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  const Icon(Icons.graphic_eq_rounded, color: noiceAccent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$count ${count == 1 ? 'sound' : 'sounds'} in the mix',
                          style: theme.textTheme.titleSmall,
                        ),
                        Text(
                          playing
                              ? 'Playing'
                              : (waiting
                                    ? 'Waiting for the next clip'
                                    : 'Paused'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Stop all',
                    onPressed: mixer.stopAll,
                    icon: const Icon(Icons.stop_rounded),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filled(
                    tooltip: playing
                        ? 'Pause all'
                        : (waiting ? 'Play next clip' : 'Resume all'),
                    onPressed: playing ? mixer.pauseAll : mixer.resumeAll,
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showMixerSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: noiceSurface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return AnimatedBuilder(
          animation: mixer,
          builder: (context, _) {
            final voices = mixer.voices;
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.7,
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  children: [
                    Row(
                      children: [
                        Text(
                          'Mixer',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            mixer.stopAll();
                            Navigator.of(sheetContext).maybePop();
                          },
                          child: const Text('Stop all'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.tune_rounded, size: 18),
                        const SizedBox(width: 8),
                        const Text('Master'),
                        Expanded(
                          child: Slider(
                            value: mixer.masterVolume,
                            onChanged: mixer.setMasterVolume,
                          ),
                        ),
                        Text('${(mixer.masterVolume * 100).round()}%'),
                      ],
                    ),
                    const Divider(height: 24),
                    if (voices.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text('Nothing is playing yet.'),
                      ),
                    for (final voice in voices) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              voice.sound.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove ${voice.sound.name}',
                            onPressed: () => mixer.remove(voice.sound.id),
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          const Icon(Icons.volume_up_rounded, size: 18),
                          Expanded(
                            child: Slider(
                              value: voice.volume,
                              onChanged: (value) =>
                                  mixer.setVolume(voice.sound.id, value),
                            ),
                          ),
                          SizedBox(
                            width: 42,
                            child: Text(
                              '${(voice.volume * 100).round()}%',
                              textAlign: TextAlign.end,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
