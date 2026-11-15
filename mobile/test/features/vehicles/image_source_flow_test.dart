import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:garage_mobile/features/vehicles/data/autovision_recognizer.dart';
import 'package:garage_mobile/features/vehicles/presentation/vehicle_form_sheet.dart';

import 'manual_vehicle_form_test.dart' as fixtures;

class _Recognizer implements AutoVisionRecognizer {
  final calls = <String>[];
  bool reject = false;
  bool includeCandidate = false;
  @override
  Future<AutoVisionResult> recognize(String path) async {
    calls.add(path);
    return AutoVisionResult(
      suggestion: VehicleRecognitionSuggestion(
        make: reject ? 'Khác' : 'VinFast',
        model: reject ? 'Khác' : 'VF 6',
        confidence: reject ? .1 : .9,
      ),
      reason: reject ? 'unknown_or_low_confidence' : null,
      topCandidate: reject && includeCandidate
          ? const VehicleRecognitionSuggestion(
              make: 'VinFast',
              model: 'VF 3',
              confidence: .2,
            )
          : null,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pickerChannel = MethodChannel('plugins.flutter.io/image_picker');
  const permissionChannel = MethodChannel(
    'flutter.baseflow.com/permissions/methods',
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory directory;
  late File photo;
  late _Recognizer recognizer;
  late fixtures.Gateway gateway;
  final picks = <MethodCall>[];
  var cameraAllowed = true;
  var cancelled = false;
  var pickerFails = false;
  var permissionCalls = 0;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('vehicle-image-flow-');
    photo = File('${directory.path}/fixture.png');
    await photo.writeAsBytes(img.encodePng(img.Image(width: 24, height: 24)));
  });
  tearDownAll(() async => directory.delete(recursive: true));
  setUp(() {
    picks.clear();
    cameraAllowed = true;
    cancelled = false;
    pickerFails = false;
    permissionCalls = 0;
    recognizer = _Recognizer();
    gateway = fixtures.Gateway();
    messenger.setMockMethodCallHandler(pickerChannel, (call) async {
      picks.add(call);
      if (pickerFails) throw PlatformException(code: 'unavailable');
      return cancelled ? null : photo.path;
    });
    messenger.setMockMethodCallHandler(permissionChannel, (call) async {
      permissionCalls++;
      if (call.method == 'requestPermissions') {
        return {
          for (final permission in call.arguments as List)
            permission: cameraAllowed ? 1 : 0,
        };
      }
      return false;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(pickerChannel, null);
    messenger.setMockMethodCallHandler(permissionChannel, null);
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showVehicleFormSheet(
                context,
                gateway,
                recognizer: recognizer,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String label) async {
    final image = find.byKey(const ValueKey('vehicle-image-placeholder'));
    await tester.ensureVisible(image);
    await tester.tap(image);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text(label));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
  }

  Future<void> recognize(WidgetTester tester) async {
    final button = find.byKey(const ValueKey('vehicle-autovision-recognize'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  for (final source in {'Chụp ảnh': 0, 'Chọn từ thư viện': 1}.entries) {
    testWidgets(
      '${source.key}: selected file reaches recognizer and editable manual fields',
      (tester) async {
        await open(tester);
        await choose(tester, source.key);
        expect(picks.single.arguments['source'], source.value);
        expect(permissionCalls, source.value == 0 ? 1 : 0);
        await recognize(tester);
        expect(recognizer.calls, [photo.path]);
        final apply = find.byKey(const ValueKey('vehicle-autovision-apply'));
        await tester.ensureVisible(apply);
        await tester.tap(apply);
        await tester.pumpAndSettle();
        final brand = tester.widget<TextFormField>(
          find.byKey(const ValueKey('vehicle-brand-manual-field')),
        );
        final model = tester.widget<TextFormField>(
          find.byKey(const ValueKey('vehicle-model-manual-field')),
        );
        expect(brand.controller!.text, 'VinFast');
        expect(model.controller!.text, 'VF 6');
        expect(gateway.created, isNull);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('${source.key}: cancellation does not invoke recognition', (
      tester,
    ) async {
      cancelled = true;
      await open(tester);
      await choose(tester, source.key);
      expect(recognizer.calls, isEmpty);
      expect(
        find.byKey(const ValueKey('vehicle-autovision-recognize')),
        findsNothing,
      );
      expect(gateway.created, isNull);
    });
  }

  testWidgets('camera denial leaves gallery and manual input available', (
    tester,
  ) async {
    cameraAllowed = false;
    await open(tester);
    await choose(tester, 'Chụp ảnh');
    expect(find.text('Cần quyền sử dụng camera'), findsOneWidget);
    expect(picks, isEmpty);
    await tester.tap(find.text('Để sau'));
    await tester.pumpAndSettle();
    await choose(tester, 'Chọn từ thư viện');
    await recognize(tester);
    expect(recognizer.calls, [photo.path]);
  });

  testWidgets(
    'rejected prediction opens manual entry without copying unconfirmed label',
    (tester) async {
      recognizer.reject = true;
      await open(tester);
      await choose(tester, 'Chọn từ thư viện');
      await recognize(tester);
      final apply = find.byKey(const ValueKey('vehicle-autovision-apply'));
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await tester.pumpAndSettle();
      final brand = tester.widget<TextFormField>(
        find.byKey(const ValueKey('vehicle-brand-manual-field')),
      );
      expect(brand.controller!.text, isEmpty);
      expect(gateway.created, isNull);
    },
  );

  for (final confirm in [false, true]) {
    testWidgets(
      'unconfirmed candidate requires explicit review: confirm=$confirm',
      (tester) async {
        recognizer.reject = true;
        recognizer.includeCandidate = true;
        await open(tester);
        await choose(tester, 'Chọn từ thư viện');
        await recognize(tester);
        expect(
          find.text('Bạn kiểm tra giúp hãng và dòng xe được gợi ý bên dưới.'),
          findsOneWidget,
        );
        final apply = find.byKey(const ValueKey('vehicle-autovision-apply'));
        await tester.ensureVisible(apply);
        await tester.tap(apply);
        await tester.pumpAndSettle();
        expect(find.text('Kiểm tra thông tin xe'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('vehicle-brand-manual-field')),
          findsNothing,
        );
        if (confirm) {
          await tester.tap(
            find.byKey(const ValueKey('vehicle-confirm-candidate-button')),
          );
          await tester.pumpAndSettle();
          final brand = tester.widget<TextFormField>(
            find.byKey(const ValueKey('vehicle-brand-manual-field')),
          );
          final model = tester.widget<TextFormField>(
            find.byKey(const ValueKey('vehicle-model-manual-field')),
          );
          expect(brand.controller!.text, 'VinFast');
          expect(model.controller!.text, 'VF 3');
        } else {
          await tester.tap(find.text('Quay lại'));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('vehicle-brand-manual-field')),
            findsNothing,
          );
        }
        expect(gateway.created, isNull);
        expect(recognizer.calls, hasLength(1));
      },
    );
  }

  testWidgets(
    'user can ignore unconfirmed candidate and enter a different car',
    (tester) async {
      recognizer.reject = true;
      recognizer.includeCandidate = true;
      await open(tester);
      await choose(tester, 'Chọn từ thư viện');
      await recognize(tester);
      final manual = find.byKey(
        const ValueKey('vehicle-recognition-enter-manually'),
      );
      await tester.ensureVisible(manual);
      await tester.tap(manual);
      await tester.pumpAndSettle();
      final brand = tester.widget<TextFormField>(
        find.byKey(const ValueKey('vehicle-brand-manual-field')),
      );
      expect(brand.controller!.text, isEmpty);
      expect(find.text('Kiểm tra thông tin xe'), findsNothing);
      expect(gateway.created, isNull);
    },
  );

  testWidgets('picker failure shows retry message without running model', (
    tester,
  ) async {
    pickerFails = true;
    await open(tester);
    await choose(tester, 'Chọn từ thư viện');
    expect(find.text('Không thể mở ảnh. Vui lòng thử lại.'), findsOneWidget);
    expect(recognizer.calls, isEmpty);
  });
}
