import 'package:material_ui/material_ui.dart';

import '../audio/sound_mixer.dart';
import '../models/library_manifest.dart';
import 'sound_tile.dart';
import 'theme.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, required this.manifest, required this.mixer});

  final LibraryManifest manifest;
  final SoundMixer mixer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grouped = manifest.soundsByGroup;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Text(
          'Noice',
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -1.2,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Free sound library',
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Pill(
              icon: Icons.library_music_rounded,
              label: '${manifest.freeSounds.length} sounds',
            ),
            const _Pill(icon: Icons.offline_bolt_rounded, label: 'Bundled'),
            const _Pill(icon: Icons.layers_rounded, label: 'Mix any sounds'),
          ],
        ),
        const SizedBox(height: 22),
        for (final entry in grouped.entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10, top: 6),
            child: Text(
              entry.key.name.toUpperCase(),
              style: theme.textTheme.labelMedium?.copyWith(
                color: noiceAccent.withValues(alpha: 0.85),
                letterSpacing: 1.6,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final sound in entry.value)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SoundTile(sound: sound, mixer: mixer),
            ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 8),
        Text(
          'Prototype library: a subset of the free Noice catalogue. '
          'See About for per-clip attribution.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: noiceSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: noiceAccent),
          const SizedBox(width: 7),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
