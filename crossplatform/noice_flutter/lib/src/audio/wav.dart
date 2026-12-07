import 'dart:typed_data';

/// Encodes mono float samples in `[-1, 1]` as a 16-bit PCM WAV file.
///
/// A WAV payload is used because it is the lowest-common-denominator format
/// accepted by AVPlayer (iOS/macOS), the HTML audio element (web) and
/// ExoPlayer (Android), so one generator can feed every platform's audio
/// pipeline.
Uint8List encodeWav(
  Float64List samples, {
  int sampleRate = 44100,
  int channels = 1,
}) {
  const bitsPerSample = 16;
  final bytesPerSample = bitsPerSample ~/ 8;
  final dataLength = samples.length * bytesPerSample;
  final byteData = ByteData(44 + dataLength);

  void writeAscii(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      byteData.setUint8(offset + i, value.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  byteData.setUint32(4, 36 + dataLength, Endian.little);
  writeAscii(8, 'WAVE');

  writeAscii(12, 'fmt ');
  byteData.setUint32(16, 16, Endian.little); // PCM chunk size
  byteData.setUint16(20, 1, Endian.little); // PCM format
  byteData.setUint16(22, channels, Endian.little);
  byteData.setUint32(24, sampleRate, Endian.little);
  byteData.setUint32(28, sampleRate * channels * bytesPerSample, Endian.little);
  byteData.setUint16(32, channels * bytesPerSample, Endian.little);
  byteData.setUint16(34, bitsPerSample, Endian.little);

  writeAscii(36, 'data');
  byteData.setUint32(40, dataLength, Endian.little);

  var offset = 44;
  for (var i = 0; i < samples.length; i++) {
    final clamped = samples[i].clamp(-1.0, 1.0);
    // 32767 rather than 32768 keeps -1.0 and 1.0 symmetric and in range.
    final value = (clamped * 32767.0).round();
    byteData.setInt16(offset, value, Endian.little);
    offset += 2;
  }

  return byteData.buffer.asUint8List();
}

/// Applies a short linear fade at both ends of a loop so that the wrap-around
/// point does not click. The fade is deliberately short (10 ms by default) and
/// inaudible inside noise or a dense pad.
void applyLoopFade(
  Float64List samples, {
  int sampleRate = 44100,
  double fadeSeconds = 0.01,
}) {
  final fadeSamples = (sampleRate * fadeSeconds).round();
  if (fadeSamples <= 0) return;
  final count = fadeSamples.clamp(0, samples.length ~/ 2);
  for (var i = 0; i < count; i++) {
    final gain = i / count;
    samples[i] *= gain;
    samples[samples.length - 1 - i] *= gain;
  }
}

/// Scales [samples] in place so the largest absolute value equals [peak].
void normalize(Float64List samples, {double peak = 0.7}) {
  var max = 0.0;
  for (final sample in samples) {
    final absolute = sample.abs();
    if (absolute > max) max = absolute;
  }
  if (max == 0) return;
  final gain = peak / max;
  for (var i = 0; i < samples.length; i++) {
    samples[i] *= gain;
  }
}
