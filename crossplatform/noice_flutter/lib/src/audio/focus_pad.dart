import 'dart:math';
import 'dart:typed_data';

import 'wav.dart';

/// A minimal generative focus pad: a slow A-minor-9 chord plus low-passed
/// noise. Original code written for this prototype.
///
/// Every amplitude LFO completes a whole number of cycles over the loop, so
/// the pad section wraps without a rhythmic seam. The noise layer and the
/// detuned oscillators are not exactly periodic; the short loop fade hides the
/// residual discontinuity.
class FocusPadGenerator {
  const FocusPadGenerator._();

  /// A2, C3, E3, G3, B3 — A minor 9 without the root doubled.
  static const List<double> chordHz = [
    110.0000,
    130.8128,
    164.8138,
    196.0000,
    246.9417,
  ];

  static const List<double> _weights = [0.22, 0.18, 0.15, 0.12, 0.10];

  static Float64List generate({
    int sampleRate = 22050,
    Duration duration = const Duration(seconds: 60),
    int seed = 7,
    double peak = 0.6,
  }) {
    final length = (sampleRate * duration.inMilliseconds / 1000).round();
    final seconds = duration.inMilliseconds / 1000.0;
    final samples = Float64List(length);

    // Chord voices. Each note is two slightly detuned sines, which produces a
    // slow beating instead of a static organ tone.
    for (var note = 0; note < chordHz.length; note++) {
      final frequency = chordHz[note];
      final detune = 1.0 + (note.isEven ? 0.0015 : -0.0012);
      final weight = _weights[note];
      final lfoCycles = 1 + note; // integer cycles across the loop
      final lfoPhase = note * 1.7;

      for (var i = 0; i < length; i++) {
        final t = i / sampleRate;
        final lfo =
            0.65 + 0.35 * sin(2 * pi * lfoCycles * t / seconds + lfoPhase);
        final tone =
            sin(2 * pi * frequency * t) +
            0.6 * sin(2 * pi * frequency * detune * t + 0.5);
        samples[i] += tone * weight * lfo;
      }
    }

    // Low-passed noise bed. One-pole low-pass at roughly 300 Hz at 22.05 kHz.
    final random = Random(seed);
    var lowPassed = 0.0;
    for (var i = 0; i < length; i++) {
      final t = i / sampleRate;
      final white = random.nextDouble() * 2.0 - 1.0;
      lowPassed += 0.08 * (white - lowPassed);
      final swell = 0.5 + 0.5 * sin(2 * pi * 2 * t / seconds + 1.1);
      samples[i] += lowPassed * 0.35 * swell;
    }

    normalize(samples, peak: peak);
    applyLoopFade(samples, sampleRate: sampleRate, fadeSeconds: 0.02);
    return samples;
  }
}
