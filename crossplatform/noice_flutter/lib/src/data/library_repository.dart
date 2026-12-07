import 'package:flutter/services.dart' show rootBundle;

import '../models/library_manifest.dart';

/// Loads the bundled library manifest.
///
/// The Android app negotiates a locale-specific manifest first and falls back
/// to the CDN (`SoundRepository.loadLibraryManifest`). The prototype bundles a
/// single, trimmed manifest; adding locale negotiation is a next step noted in
/// the README.
class LibraryRepository {
  const LibraryRepository({
    this.manifestAsset = 'assets/library/library-manifest.json',
  });

  final String manifestAsset;

  Future<LibraryManifest> loadBundled() async {
    final source = await rootBundle.loadString(manifestAsset);
    return LibraryManifest.fromJsonString(source);
  }
}
