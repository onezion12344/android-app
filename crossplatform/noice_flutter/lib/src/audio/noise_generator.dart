import 'dart:math';
import 'dart:typed_data';

import 'wav.dart';

/// The three noise colours offered by the prototype.
enum NoiseColor { white, pink, brown }

extension NoiseColorDescription on NoiseColor {
  String get label => switch (this) {
    NoiseColor.white => 'White',
    NoiseColor.pink => 'Pink',
    NoiseColor.brown => 'Brown',
  };

  String get description => switch (this) {
    NoiseColor.white =>
      'Equal energy at every frequency. Bright and hissy, like a fan.',
    NoiseColor.pink =>
      'Equal energy per octave (-3 dB/octave). Balanced, like steady rain.',
    NoiseColor.brown =>
      'More energy at low frequencies (-6 dB/octave). Deep, like a waterfall.',
  };

  /// Stable cache key used for generated files/Blob URLs.
  String get cacheKey => 'noise_$name';
}

/// Synthesises a seamless noise loop as mono float samples.
///
/// The algorithms are intentionally simple and dependency-free so the same
/// code runs on the Dart VM and in JavaScript on the web. A production build
/// would move this into AVAudioSourceNode (Apple) and an AudioWorklet (web);
/// see docs/PLATFORM_AUDIO.md.
class NoiseGenerator {
  const NoiseGenerator._();

  static Float64List generate(
    NoiseColor color, {
    int sampleRate = 44100,
    Duration duration = const Duration(seconds: 20),
    int seed = 1,
    double peak = 0.7,
  }) {
    final length = (sampleRate * duration.inMilliseconds / 1000).round();
    final samples = Float64List(length);
    final random = Random(seed);

    switch (color) {
      case NoiseColor.white:
        for (var i = 0; i < length; i++) {
          samples[i] = random.nextDouble() * 2.0 - 1.0;
        }
      case NoiseColor.pink:
        _pink(samples, random);
        _dcBlock(samples);
      case NoiseColor.brown:
        _brown(samples, random);
        _dcBlock(samples);
    }

    normalize(samples, peak: peak);
    applyLoopFade(samples, sampleRate: sampleRate, fadeSeconds: 0.01);
    return samples;
  }

  /// A six-pole pink-noise filter. The constants approximate a -3 dB/octave
  /// slope with six one-pole sections plus a direct term.
  static void _pink(Float64List samples, Random random) {
    var b0 = 0.0, b1 = 0.0, b2 = 0.0, b3 = 0.0, b4 = 0.0, b5 = 0.0, b6 = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final white = random.nextDouble() * 2.0 - 1.0;
      b0 = 0.99886 * b0 + white * 0.0555179;
      b1 = 0.99332 * b1 + white * 0.0750759;
      b2 = 0.96900 * b2 + white * 0.1538520;
      b3 = 0.86650 * b3 + white * 0.3104856;
      b4 = 0.55000 * b4 + white * 0.5329522;
      b5 = -0.7616 * b5 - white * 0.0168980;
      samples[i] = b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362;
      b6 = white * 0.115926;
    }
  }

  /// Leaky integration of white noise produces a -6 dB/octave slope. The leak
  /// keeps the integrator from wandering off to a DC offset.
  static void _brown(Float64List samples, Random random) {
    var last = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final white = random.nextDouble() * 2.0 - 1.0;
      last = (last + 0.02 * white) / 1.02;
      samples[i] = last * 3.5;
    }
  }

  /// One-pole DC blocker: y[n] = x[n] - x[n-1] + R * y[n-1].
  static void _dcBlock(Float64List samples) {
    const r = 0.995;
    var previousInput = 0.0;
    var previousOutput = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final input = samples[i];
      final output = input - previousInput + r * previousOutput;
      samples[i] = output;
      previousInput = input;
      previousOutput = output;
    }
  }
}
