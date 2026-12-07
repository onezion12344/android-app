import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noice_flutter/src/audio/focus_pad.dart';
import 'package:noice_flutter/src/audio/noise_generator.dart';
import 'package:noice_flutter/src/audio/wav.dart';

double _peak(Float64List samples) {
  var peak = 0.0;
  for (final sample in samples) {
    peak = max(peak, sample.abs());
  }
  return peak;
}

void main() {
  group('NoiseGenerator', () {
    test('produces the requested number of samples', () {
      for (final color in NoiseColor.values) {
        final samples = NoiseGenerator.generate(
          color,
          sampleRate: 8000,
          duration: const Duration(seconds: 1),
          seed: 7,
        );
        expect(samples, hasLength(8000), reason: color.name);
      }
    });

    test('is deterministic for a fixed seed', () {
      final first = NoiseGenerator.generate(
        NoiseColor.pink,
        sampleRate: 8000,
        duration: const Duration(seconds: 1),
        seed: 42,
      );
      final second = NoiseGenerator.generate(
        NoiseColor.pink,
        sampleRate: 8000,
        duration: const Duration(seconds: 1),
        seed: 42,
      );
      expect(first, orderedEquals(second));
    });

    test('different seeds produce different noise', () {
      final first = NoiseGenerator.generate(
        NoiseColor.white,
        sampleRate: 8000,
        duration: const Duration(seconds: 1),
        seed: 1,
      );
      final second = NoiseGenerator.generate(
        NoiseColor.white,
        sampleRate: 8000,
        duration: const Duration(seconds: 1),
        seed: 2,
      );
      expect(first, isNot(orderedEquals(second)));
    });

    test('stays finite and inside the requested peak', () {
      for (final color in NoiseColor.values) {
        final samples = NoiseGenerator.generate(
          color,
          sampleRate: 8000,
          duration: const Duration(seconds: 2),
          seed: 3,
          peak: 0.7,
        );
        expect(samples.every((sample) => sample.isFinite), isTrue);
        expect(_peak(samples), lessThanOrEqualTo(0.7 + 1e-9));
        expect(_peak(samples), greaterThan(0.6), reason: color.name);
      }
    });

    test('colours are distinct', () {
      final white = NoiseGenerator.generate(
        NoiseColor.white,
        sampleRate: 8000,
        duration: const Duration(seconds: 1),
        seed: 9,
      );
      final brown = NoiseGenerator.generate(
        NoiseColor.brown,
        sampleRate: 8000,
        duration: const Duration(seconds: 1),
        seed: 9,
      );
      expect(white, isNot(orderedEquals(brown)));
    });
  });

  group('FocusPadGenerator', () {
    test('produces a finite, normalised loop', () {
      final samples = FocusPadGenerator.generate(
        sampleRate: 8000,
        duration: const Duration(seconds: 2),
      );
      expect(samples, hasLength(16000));
      expect(samples.every((sample) => sample.isFinite), isTrue);
      expect(_peak(samples), lessThanOrEqualTo(0.6 + 1e-9));
      expect(_peak(samples), greaterThan(0.4));
    });

    test('is deterministic', () {
      final first = FocusPadGenerator.generate(
        sampleRate: 8000,
        duration: const Duration(seconds: 1),
      );
      final second = FocusPadGenerator.generate(
        sampleRate: 8000,
        duration: const Duration(seconds: 1),
      );
      expect(first, orderedEquals(second));
    });

    test('uses the documented chord', () {
      expect(FocusPadGenerator.chordHz, hasLength(5));
      expect(FocusPadGenerator.chordHz.first, 110.0);
    });
  });

  group('encodeWav', () {
    test('writes a valid mono 16-bit PCM header', () {
      final wav = encodeWav(
        Float64List.fromList([0.0, 0.5, -0.5]),
        sampleRate: 8000,
      );
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
      expect(wav.length, 44 + 3 * 2);

      final header = ByteData.sublistView(wav);
      expect(header.getUint16(20, Endian.little), 1); // PCM
      expect(header.getUint16(22, Endian.little), 1); // mono
      expect(header.getUint32(24, Endian.little), 8000);
      expect(header.getUint16(34, Endian.little), 16);
      expect(header.getUint32(40, Endian.little), 6);
    });

    test('clamps out-of-range samples', () {
      final wav = encodeWav(Float64List.fromList([2.0, -2.0]));
      final data = ByteData.sublistView(wav);
      expect(data.getInt16(44, Endian.little), 32767);
      expect(data.getInt16(46, Endian.little), -32767);
    });
  });
}
