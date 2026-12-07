import 'package:material_ui/material_ui.dart';

import '../audio/generated_loop_player.dart';
import '../audio/noise_generator.dart';
import 'play_orb.dart';
import 'theme.dart';

class NoiseScreen extends StatefulWidget {
  const NoiseScreen({super.key});

  @override
  State<NoiseScreen> createState() => _NoiseScreenState();
}

class _NoiseScreenState extends State<NoiseScreen> {
  final GeneratedLoopPlayer _player = GeneratedLoopPlayer();
  NoiseColor _color = NoiseColor.white;

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      await _player.toggleLoop(
        key: _color.cacheKey,
        generate: () => NoiseGenerator.generate(_color),
        sampleRate: 44100,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not start the noise generator: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _select(NoiseColor color) async {
    if (color == _color) return;
    final wasPlaying = _player.isPlaying;
    setState(() => _color = color);
    if (!wasPlaying) return;
    try {
      await _player.toggleLoop(
        key: color.cacheKey,
        generate: () => NoiseGenerator.generate(color),
        sampleRate: 44100,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not switch noise colour: $error'),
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
              'Noise',
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -1.2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'A generated, seamless noise loop',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            SegmentedButton<NoiseColor>(
              segments: [
                for (final color in NoiseColor.values)
                  ButtonSegment(value: color, label: Text(color.label)),
              ],
              selected: {_color},
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              onSelectionChanged: _player.isLoading
                  ? null
                  : (selection) => _select(selection.first),
            ),
            const SizedBox(height: 28),
            Center(
              child: PlayOrb(
                playing: _player.isPlaying,
                loading: _player.isLoading,
                onPressed: _toggle,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _color.description,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 24),
            _VolumeRow(value: _player.volume, onChanged: _player.setVolume),
            const SizedBox(height: 24),
            const _InfoCard(
              title: 'How this works',
              body:
                  'The prototype synthesises 20 seconds of 16-bit PCM noise in '
                  'Dart, wraps it in a WAV header, and loops it through '
                  'just_audio. iOS and macOS hand the buffer to AVPlayer via a '
                  'temporary file; the web build hands it to an HTML audio '
                  'element as a Blob URL. White noise is uniform random '
                  'samples, pink uses a six-pole filter (-3 dB/octave) and '
                  'brown a leaky integrator (-6 dB/octave).',
            ),
          ],
        );
      },
    );
  }
}

class _VolumeRow extends StatelessWidget {
  const _VolumeRow({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.volume_up_rounded, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Slider(value: value, onChanged: onChanged),
        ),
        SizedBox(
          width: 44,
          child: Text('${(value * 100).round()}%', textAlign: TextAlign.end),
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: noiceSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          Text(
            body,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
