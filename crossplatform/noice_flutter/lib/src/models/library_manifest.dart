import 'dart:convert';

/// Dart mirror of the Android app's `library-manifest.json`.
///
/// The Android app parses the same document in
/// `app/src/main/java/com/github/ashutoshgngwr/noice/repository/SoundRepository.kt`
/// and stores it in Room. The schema is intentionally kept field-compatible:
///
/// ```json
/// {
///   "groups": [{"id": "life", "name": "Life"}],
///   "segmentsBasePath": "segments",
///   "sounds": [{
///     "groupId": "life",
///     "icon": "data:image/svg+xml,%3Csvg...",
///     "id": "birds",
///     "maxSilence": 0,
///     "name": "Birds",
///     "segments": [{"isFree": true, "name": "birds_3"}],
///     "sources": [{"author": {...}, "license": "CC-BY-3.0", ...}],
///     "tags": ["animal"]
///   }],
///   "tags": [{"id": "animal", "name": "Animals"}],
///   "updatedAt": 1722776619946
/// }
/// ```
class LibraryManifest {
  const LibraryManifest({
    required this.groups,
    required this.tags,
    required this.sounds,
    required this.segmentsBasePath,
    required this.updatedAt,
  });

  final List<SoundGroup> groups;
  final List<SoundTag> tags;
  final List<SoundInfo> sounds;
  final String segmentsBasePath;
  final int updatedAt;

  factory LibraryManifest.fromJsonString(String source) {
    final dynamic decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('library manifest must be a JSON object');
    }
    return LibraryManifest.fromJson(decoded);
  }

  factory LibraryManifest.fromJson(Map<String, dynamic> json) {
    final groups = _listOf(json['groups'], SoundGroup.fromJson);
    final tags = _listOf(json['tags'], SoundTag.fromJson);
    final sounds = _listOf(json['sounds'], SoundInfo.fromJson);
    return LibraryManifest(
      groups: groups,
      tags: tags,
      sounds: sounds,
      segmentsBasePath: json['segmentsBasePath'] as String? ?? 'segments',
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }

  /// Sounds that have at least one free segment, i.e. the sounds a free-tier
  /// user can actually play. The Android app filters premium-only sounds out of
  /// the library in `LibraryFragment`.
  List<SoundInfo> get freeSounds =>
      sounds.where((sound) => !sound.isPremium).toList(growable: false);

  SoundGroup? groupById(String id) {
    for (final group in groups) {
      if (group.id == id) return group;
    }
    return null;
  }

  /// Sounds grouped in manifest order, skipping empty groups.
  Map<SoundGroup, List<SoundInfo>> get soundsByGroup {
    final result = <SoundGroup, List<SoundInfo>>{};
    for (final group in groups) {
      final members = freeSounds
          .where((sound) => sound.groupId == group.id)
          .toList();
      if (members.isNotEmpty) result[group] = members;
    }
    return result;
  }
}

class SoundGroup {
  const SoundGroup({required this.id, required this.name});

  final String id;
  final String name;

  factory SoundGroup.fromJson(Map<String, dynamic> json) {
    return SoundGroup(
      id: json['id'] as String,
      name: json['name'] as String? ?? json['id'] as String,
    );
  }
}

class SoundTag {
  const SoundTag({required this.id, required this.name});

  final String id;
  final String name;

  factory SoundTag.fromJson(Map<String, dynamic> json) {
    return SoundTag(
      id: json['id'] as String,
      name: json['name'] as String? ?? json['id'] as String,
    );
  }
}

class SoundInfo {
  const SoundInfo({
    required this.id,
    required this.groupId,
    required this.name,
    required this.iconSvg,
    required this.maxSilence,
    required this.segments,
    required this.sources,
    required this.tags,
  });

  final String id;
  final String groupId;
  final String name;

  /// Raw SVG markup decoded from the manifest's `data:image/svg+xml,` icon.
  final String iconSvg;

  /// Upper bound, in seconds, for the silence between segments of a
  /// non-contiguous sound. Zero means the sound is contiguous.
  final int maxSilence;
  final List<SoundSegment> segments;
  final List<SoundSource> sources;
  final List<String> tags;

  bool get isContiguous => maxSilence == 0;

  /// A sound is premium-only when none of its segments are free. Mirrors
  /// `isPremium = apiSound.segments.none { it.isFree }` in SoundRepository.kt.
  bool get isPremium => segments.every((segment) => !segment.isFree);

  List<SoundSegment> get freeSegments =>
      segments.where((segment) => segment.isFree).toList(growable: false);

  /// Asset path for any segment of this sound, including bridge segments that
  /// are not listed in the manifest (for example `rain_moderate_rain_moderate`).
  String assetPathFor(String segmentName, {String bitrate = '128k'}) =>
      'assets/library/segments/$id/$segmentName/$bitrate.mp3';

  factory SoundInfo.fromJson(Map<String, dynamic> json) {
    final icon = json['icon'] as String? ?? '';
    return SoundInfo(
      id: json['id'] as String,
      groupId: json['groupId'] as String? ?? '',
      name: json['name'] as String? ?? json['id'] as String,
      iconSvg: _decodeSvgDataUri(icon),
      maxSilence: (json['maxSilence'] as num?)?.toInt() ?? 0,
      segments: _listOf(json['segments'], SoundSegment.fromJson),
      sources: _listOf(json['sources'], SoundSource.fromJson),
      tags: (json['tags'] as List<dynamic>? ?? const [])
          .map((tag) => tag as String)
          .toList(growable: false),
    );
  }
}

class SoundSegment {
  const SoundSegment({required this.name, required this.isFree});

  final String name;
  final bool isFree;

  /// Asset path relative to the Flutter asset bundle. Matches the Android
  /// layout `assets/library/segments/<sound>/<segment>/128k.mp3`.
  String assetPath(String soundId, {String bitrate = '128k'}) =>
      'assets/library/segments/$soundId/$name/$bitrate.mp3';

  factory SoundSegment.fromJson(Map<String, dynamic> json) {
    return SoundSegment(
      name: json['name'] as String,
      isFree: json['isFree'] as bool? ?? false,
    );
  }
}

class SoundSource {
  const SoundSource({
    required this.name,
    required this.url,
    required this.license,
    this.authorName,
    this.authorUrl,
  });

  final String name;
  final String url;
  final String license;
  final String? authorName;
  final String? authorUrl;

  factory SoundSource.fromJson(Map<String, dynamic> json) {
    final author = json['author'];
    return SoundSource(
      name: json['name'] as String? ?? '',
      url: json['url'] as String? ?? '',
      license: json['license'] as String? ?? 'unknown',
      authorName: author is Map<String, dynamic>
          ? author['name'] as String?
          : null,
      authorUrl: author is Map<String, dynamic>
          ? author['url'] as String?
          : null,
    );
  }
}

String _decodeSvgDataUri(String icon) {
  const prefix = 'data:image/svg+xml,';
  if (!icon.startsWith(prefix)) return icon;
  try {
    return Uri.decodeComponent(icon.substring(prefix.length));
  } on ArgumentError {
    return '';
  } on FormatException {
    return '';
  }
}

List<T> _listOf<T>(dynamic value, T Function(Map<String, dynamic>) convert) {
  if (value is! List) return const [];
  return value
      .whereType<Map<String, dynamic>>()
      .map(convert)
      .toList(growable: false);
}
