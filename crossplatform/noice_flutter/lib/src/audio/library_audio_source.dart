// Builds an AudioSource for a bundled library segment.
//
// Native platforms use just_audio's asset loader (which extracts the asset to a
// cache file). On the web, just_audio's asset loader base64-encodes the whole
// MP3 into a data URL; for 1-2 MB segments that is wasteful and can hit
// browser data-URL limits. The web implementation therefore points the HTML
// audio element at the asset's HTTP URL and lets the browser stream it.
export 'library_audio_source_stub.dart'
    if (dart.library.io) 'library_audio_source_io.dart'
    if (dart.library.js_interop) 'library_audio_source_web.dart';
