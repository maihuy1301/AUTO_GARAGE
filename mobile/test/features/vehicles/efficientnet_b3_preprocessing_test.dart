import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:garage_mobile/features/vehicles/data/efficientnet_b3_recognizer.dart';

void main() {
  test(
    'resize-short-edge 320 then center crop 300 preserves the expected ROI',
    () {
      final image = img.Image(width: 320, height: 640);
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          image.setPixelRgb(x, y, x % 256, y % 256, 128);
        }
      }
      final input = preprocessEfficientNetB3(
        Uint8List.fromList(img.encodePng(image)),
      );
      expect(input.length, 300 * 300 * 3);
      expect(input[0], closeTo((10 / 255 - .485) / .229, 1e-5));
      expect(input[1], closeTo((170 / 255 - .456) / .224, 1e-5));
      expect(input[2], closeTo((128 / 255 - .406) / .225, 1e-5));
      expect(input.every((n) => n.isFinite), isTrue);
    },
  );
  test('invalid image data fails explicitly', () {
    expect(
      () => preprocessEfficientNetB3(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
  });
  const classes = <Map<String, dynamic>>[
    {'make': 'Toyota', 'model': 'Vios'},
    {'make': 'Toyota', 'model': 'Yaris'},
    {'make': 'VinFast', 'model': 'VF 6'},
  ];
  const manifest = {
    'temperature': 1.0,
    'min_probability': .5,
    'min_margin': .1,
  };
  test('rejection retains a candidate without accepting its label', () {
    final result = classifyVehicleWithEfficientNetB3(
      [.1, 0, 0],
      classes,
      manifest,
      [],
    );
    expect(result.accepted, isFalse);
    expect(result.suggestion?.make, 'Khác');
    expect(result.topCandidate?.model, 'Vios');
    expect(result.topProbability, lessThan(.5));
    expect(result.topMargin, lessThan(.1));
  });
  test('nonfinite output and invalid policy cannot silently accept a car', () {
    for (final scores in [
      [double.nan, 0.0, 0.0],
      [double.infinity, 0.0, 0.0],
    ]) {
      expect(
        () => classifyVehicleWithEfficientNetB3(scores, classes, manifest, []),
        throwsArgumentError,
      );
    }
    for (final overrides in [
      {'temperature': 0.0},
      {'min_probability': double.nan},
      {'min_margin': -.1},
    ]) {
      expect(
        () => classifyVehicleWithEfficientNetB3(
          [8, 0, -8],
          classes,
          {...manifest, ...overrides},
          [],
        ),
        throwsArgumentError,
      );
    }
  });
}
