import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noice_flutter/src/models/library_manifest.dart';

const _sample = '''
{
  "groups": [
    {"id": "life", "name": "Life"},
    {"id": "weather", "name": "Weather"}
  ],
  "segmentsBasePath": "segments",
  "sounds": [
    {
      "groupId": "life",
      "icon": "data:image/svg+xml,%3Csvg%20xmlns%3D%22http%3A//www.w3.org/2000/svg%22%3E%3C/svg%3E",
      "id": "birds",
      "maxSilence": 0,
      "name": "Birds",
      "segments": [
        {"isFree": true, "name": "birds_3"},
        {"isFree": false, "name": "birds_0"}
      ],
      "sources": [
        {
          "author": {"name": "Kyster", "url": "https://freesound.org/people/Kyster/"},
          "license": "CC-BY-3.0",
          "name": "the morning comes",
          "url": "https://freesound.org/s/120905/"
        }
      ],
      "tags": ["animal"]
    },
    {
      "groupId": "weather",
      "icon": "",
      "id": "thunder",
      "maxSilence": 720,
      "name": "Thunder",
      "segments": [
        {"isFree": true, "name": "thunder_1"},
        {"isFree": true, "name": "thunder_3"}
      ],
      "sources": [],
      "tags": ["weather"]
    },
    {
      "groupId": "life",
      "icon": "",
      "id": "premium_only",
      "maxSilence": 0,
      "name": "Premium Only",
      "segments": [{"isFree": false, "name": "premium_0"}],
      "sources": [],
      "tags": []
    }
  ],
  "tags": [{"id": "animal", "name": "Animals"}],
  "updatedAt": 1722776619946
}
''';

void main() {
  group('LibraryManifest', () {
    late LibraryManifest manifest;

    setUp(() {
      manifest = LibraryManifest.fromJsonString(_sample);
    });

    test('parses top-level fields', () {
      expect(manifest.groups, hasLength(2));
      expect(manifest.groups.first.name, 'Life');
      expect(manifest.tags.single.name, 'Animals');
      expect(manifest.segmentsBasePath, 'segments');
      expect(manifest.updatedAt, 1722776619946);
      expect(manifest.sounds, hasLength(3));
    });

    test('decodes the inline SVG data URI', () {
      final birds = manifest.sounds.first;
      expect(birds.iconSvg, startsWith('<svg'));
      expect(birds.iconSvg, endsWith('</svg>'));
      expect(manifest.sounds[1].iconSvg, isEmpty);
    });

    test('marks sounds with no free segments as premium', () {
      expect(manifest.sounds[0].isPremium, isFalse);
      expect(manifest.sounds[1].isPremium, isFalse);
      expect(manifest.sounds[2].isPremium, isTrue);
      expect(manifest.freeSounds.map((sound) => sound.id), [
        'birds',
        'thunder',
      ]);
    });

    test('exposes free segments and segment asset paths', () {
      final birds = manifest.sounds.first;
      expect(birds.freeSegments.single.name, 'birds_3');
      expect(
        birds.assetPathFor('birds_3'),
        'assets/library/segments/birds/birds_3/128k.mp3',
      );
      expect(
        birds.assetPathFor('birds_3_birds_3'),
        'assets/library/segments/birds/birds_3_birds_3/128k.mp3',
      );
    });

    test('keeps contiguity and silence information', () {
      expect(manifest.sounds.first.isContiguous, isTrue);
      expect(manifest.sounds[1].isContiguous, isFalse);
      expect(manifest.sounds[1].maxSilence, 720);
    });

    test('groups sounds in manifest order and skips premium-only groups', () {
      final grouped = manifest.soundsByGroup;
      expect(grouped.keys.map((group) => group.id), ['life', 'weather']);
      expect(grouped.values.first.map((sound) => sound.id), ['birds']);
    });

    test('parses source attribution', () {
      final source = manifest.sounds.first.sources.single;
      expect(source.authorName, 'Kyster');
      expect(source.license, 'CC-BY-3.0');
    });
  });

  group('bundled library asset', () {
    test('manifest and every free segment are present on disk', () {
      final manifestFile = File('assets/library/library-manifest.json');
      expect(manifestFile.existsSync(), isTrue);
      final manifest = LibraryManifest.fromJsonString(
        manifestFile.readAsStringSync(),
      );

      expect(manifest.sounds, hasLength(10));
      for (final sound in manifest.sounds) {
        expect(sound.freeSegments, isNotEmpty, reason: sound.id);
        for (final segment in sound.freeSegments) {
          final file = File(
            'assets/library/segments/${sound.id}/${segment.name}/128k.mp3',
          );
          expect(file.existsSync(), isTrue, reason: file.path);
          expect(file.lengthSync(), greaterThan(1000), reason: file.path);
        }

        if (sound.isContiguous) {
          for (final segment in sound.freeSegments) {
            final bridge = File(
              'assets/library/segments/${sound.id}/'
              '${segment.name}_${segment.name}/128k.mp3',
            );
            expect(bridge.existsSync(), isTrue, reason: bridge.path);
          }
        }
      }
    });
  });
}
