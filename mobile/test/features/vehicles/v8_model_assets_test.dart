import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_mobile/features/vehicles/data/efficientnet_b3_recognizer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> manifest;
  late List<Map<String, dynamic>> classes;

  setUpAll(() async {
    manifest =
        jsonDecode(
              await rootBundle.loadString(
                'asset/autovision/model_manifest.json',
              ),
            )
            as Map<String, dynamic>;
    classes =
        (jsonDecode(
                  await rootBundle.loadString(
                    'asset/autovision/class_mapping.json',
                  ),
                )
                as List)
            .cast<Map<String, dynamic>>();
  });

  test('bundled V8 has its evaluated checkpoint and 920 aligned class IDs', () {
    expect(manifest['version'], 'efficientnet_b3_basic_v8');
    expect(
      manifest['source_checkpoint_sha256'],
      '426dda45a6a17298bb4a94fcfa5fe1028ccefc9522145fe08c298c5549ce3afb',
    );
    expect(classes, hasLength(920));
    expect(classes.map((c) => c['class_id']).toSet(), hasLength(920));
    expect(
      () => validateEfficientNetB3Assets(manifest, classes),
      returnsNormally,
    );
  });

  test('stale V5 manifest and reordered V8 labels fail before inference', () {
    expect(
      () => validateEfficientNetB3Assets({
        ...manifest,
        'num_classes': 870,
      }, classes),
      throwsStateError,
    );
    expect(
      () => validateEfficientNetB3Assets(manifest, classes.reversed.toList()),
      throwsStateError,
    );
    expect(
      () => validateEfficientNetB3Assets({
        ...manifest,
        'output_type': 'probabilities',
      }, classes),
      throwsStateError,
    );
  });

  test(
    'new class Ranger resolves by V8 index and remains confirmable at low score',
    () {
      final ranger = classes.indexWhere(
        (c) => c['make'] == 'Ford' && c['model'] == 'Ranger',
      );
      expect(ranger, greaterThanOrEqualTo(0));
      final logits = List<double>.filled(classes.length, 0);
      logits[ranger] = .1;
      final weak = classifyVehicleWithEfficientNetB3(
        logits,
        classes,
        manifest,
        [],
      );
      expect(weak.accepted, isFalse);
      expect(weak.topCandidate?.make, 'Ford');
      expect(weak.topCandidate?.model, 'Ranger');
      logits[ranger] = 12;
      final strong = classifyVehicleWithEfficientNetB3(
        logits,
        classes,
        manifest,
        [],
      );
      expect(strong.accepted, isTrue);
      expect(strong.suggestion?.model, 'Ranger');
    },
  );
}
