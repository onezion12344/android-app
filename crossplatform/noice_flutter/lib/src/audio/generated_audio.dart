// Platform-specific plumbing for generated WAV payloads.
//
// Native platforms write the payload to a temporary file because AVPlayer and
// ExoPlayer seek reliably in files, which `LoopMode.one`/`all` requires. The
// web build hands the bytes to the browser as a Blob URL, which an HTML audio
// element can loop natively.
export 'generated_audio_stub.dart'
    if (dart.library.io) 'generated_audio_io.dart'
    if (dart.library.js_interop) 'generated_audio_web.dart';
