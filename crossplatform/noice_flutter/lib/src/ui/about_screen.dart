import 'package:material_ui/material_ui.dart';

import '../models/library_manifest.dart';
import 'theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, required this.manifest});

  final LibraryManifest manifest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Text(
          'About',
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -1.2,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Cross-platform Noice prototype',
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 22),
        const _InfoCard(
          title: 'What this is',
          body:
              'A prototype of the free Noice experience for iPhone, iPad, '
              'macOS and the web. It reads the same library-manifest.json as '
              'the Android app, plays bundled free segments, and can mix '
              'several sounds with independent volume. There is no account, '
              'subscription, download or premium UI.',
        ),
        const SizedBox(height: 12),
        const _InfoCard(
          title: 'Stack',
          body:
              'One Flutter codebase targets iOS, iPadOS, macOS and web. '
              'Playback uses just_audio; the media session uses audio_service '
              'and audio_session. Icons are rendered from the manifest SVG '
              'with flutter_svg. Noise and the focus pad are synthesised in '
              'Dart and looped through the same platform audio pipeline.',
        ),
        const SizedBox(height: 12),
        const _PlatformCard(),
        const SizedBox(height: 12),
        const _InfoCard(
          title: 'Known gaps',
          body:
              '• Apple builds were not compiled here: they need Xcode on '
              'macOS. The iOS/macOS runners are generated and committed.\n'
              '• Background audio is configured but unverified on Apple '
              'hardware. iOS also needs UIBackgroundModes=audio (already in '
              'Info.plist).\n'
              '• Web playback is HTML audio, not Web Audio; loop transitions '
              'between segment and bridge may have a small gap.\n'
              '• The prototype bundles 10 of 31 free sounds. Run the sync '
              'script with --full for the complete library.\n'
              '• No locale negotiation, favourites, presets, alarms, casting '
              'or downloads.',
        ),
        const SizedBox(height: 22),
        Text(
          'Audio attribution',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Every bundled sound is made from clips listed in the manifest. '
          'Tap a sound to see its sources and licences.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        for (final sound in manifest.sounds)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _AttributionTile(sound: sound),
          ),
        const SizedBox(height: 16),
        const _InfoCard(
          title: 'Licence',
          body:
              'This fork and the original Noice Android app are licensed '
              'under the GNU General Public License v3.0. Audio clips keep '
              'their original licences (mostly CC-BY 3.0) and must be '
              'attributed as shown above when redistributed. The full text is '
              'in the repository LICENSE file and in docs/ASSET_LICENSES.md.',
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
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformCard extends StatelessWidget {
  const _PlatformCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const rows = [
      ('iPhone / iPad', 'Runner generated · Xcode required · not built here'),
      ('macOS', 'Runner generated · Xcode required · not built here'),
      ('Web', 'Built and run on Linux · verified'),
    ];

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
          Text('Platform status', style: theme.textTheme.titleSmall),
          const SizedBox(height: 10),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 104,
                    child: Text(
                      row.$1,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.$2,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _AttributionTile extends StatelessWidget {
  const _AttributionTile({required this.sound});

  final SoundInfo sound;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: noiceSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        title: Text(sound.name, style: theme.textTheme.titleSmall),
        subtitle: Text(
          '${sound.sources.length} source${sound.sources.length == 1 ? '' : 's'}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        children: [
          for (var i = 0; i < sound.sources.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}. ${sound.sources[i].name}',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  SelectableText(
                    _sourceLine(sound.sources[i]),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _sourceLine(SoundSource source) {
    final author = source.authorName == null
        ? ''
        : ' by ${source.authorName} (${source.authorUrl ?? 'no url'})';
    return '${source.url}$author · ${source.license}';
  }
}
