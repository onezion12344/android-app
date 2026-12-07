import 'package:material_ui/material_ui.dart';

import '../audio/focus_pad.dart';
import '../audio/generated_loop_player.dart';
import 'play_orb.dart';
import 'theme.dart';

/// Optional part of the MVP: a small generative focus pad.
class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key});

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  final GeneratedLoopPlayer _player = GeneratedLoopPlayer();

  static const List<String> _noteNames = ['A2', 'C3', 'E3', 'G3', 'B3'];

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      await _player.toggleLoop(
        key: 'focus_pad',
        generate: FocusPadGenerator.generate,
        sampleRate: 22050,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not start the focus pad: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedBuilder(
      animation: _player,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            Text(
              'Focus',
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -1.2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'A slow generative pad, original to this prototype',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 28),
            Center(
              child: PlayOrb(
                playing: _player.isPlaying,
                loading: _player.isLoading,
                onPressed: _toggle,
                accent: const Color(0xFFB9A7F5),
              ),
            ),
            const SizedBox(height: 26),
            Center(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final note in _noteNames)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFB9A7F5).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: const Color(0xFFB9A7F5).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        note,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: const Color(0xFFD8CCFF),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'A minor 9 · 60 second loop',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Icon(Icons.volume_up_rounded, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Slider(
                    value: _player.volume,
                    onChanged: _player.setVolume,
                  ),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    '${(_player.volume * 100).round()}%',
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: noiceSurface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Synthesis', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Text(
                    'Five chord tones, each a pair of slightly detuned sines, '
                    'are shaped by slow amplitude LFOs that complete whole '
                    'cycles over the loop. A low-passed noise bed adds air. '
                    'The whole 60 second buffer is generated in Dart and '
                    'looped through the same audio path as the library.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
