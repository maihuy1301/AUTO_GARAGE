import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_mobile/features/vehicles/presentation/vehicle_form_sheet.dart';
import 'package:garage_mobile/features/vehicles/data/vehicle_service.dart';
import 'package:garage_mobile/features/vehicles/domain/vehicle_models.dart';

class Gateway implements VehicleGateway {
  bool noBrands = false, noModels = false;
  CreateCustomerVehicle? created;
  UpdateCustomerVehicle? updated;
  @override
  Future<List<VehicleBrand>> loadBrands() async =>
      noBrands ? [] : const [VehicleBrand(id: 1, name: 'Toyota')];
  @override
  Future<List<VehicleModel>> loadModels(int id) async =>
      noModels ? [] : const [VehicleModel(id: 10, brandId: 1, name: 'Camry')];
  @override
  Future<CustomerVehicle> createVehicle(CreateCustomerVehicle r) async {
    created = r;
    return CustomerVehicle(
      id: 9,
      licensePlate: r.licensePlate,
      brand: r.manualBrand ?? 'Toyota',
      model: r.manualModel ?? 'Camry',
    );
  }

  @override
  Future<CustomerVehicle> updateVehicle(int id, UpdateCustomerVehicle r) async {
    updated = r;
    return CustomerVehicle(
      id: id,
      licensePlate: '51A-12345',
      brand: r.manualBrand ?? 'Toyota',
      model: r.manualModel ?? 'Camry',
    );
  }

  @override
  Future<List<CustomerVehicle>> loadVehicles() async => [];
  @override
  Future<void> uploadVehicleImage(int id, String path) async {}
  @override
  Future<Uint8List?> loadVehicleImage(int id) async => null;
}

void main() {
  Future<void> open(
    WidgetTester t,
    Gateway gateway, {
    CustomerVehicle? vehicle,
  }) async {
    t.view.physicalSize = const Size(1000, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showVehicleFormSheet(context, gateway, vehicle: vehicle),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  Future<void> enter(WidgetTester t, String key, String value) async {
    final target = find.byKey(ValueKey(key));
    await t.ensureVisible(target);
    await t.enterText(target, value);
    await t.pump();
  }

  Future<void> submit(WidgetTester t) async {
    final button = find.byKey(const ValueKey('vehicle-submit-button'));
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pumpAndSettle();
  }

  testWidgets(
    'customer can create a vehicle manually without an image or catalogue IDs',
    (t) async {
      final gateway = Gateway();
      await open(t, gateway);
      await t.tap(find.byKey(const ValueKey('vehicle-manual-entry-toggle')));
      await t.pumpAndSettle();
      await enter(t, 'vehicle-license-plate-field', '51A-12345');
      await enter(t, 'vehicle-brand-manual-field', ' VinFast ');
      await enter(t, 'vehicle-model-manual-field', ' VF 6 ');
      await submit(t);
      expect(gateway.created, isNotNull);
      final json = gateway.created!.toJson();
      expect(json['hangXeNhapTay'], 'VinFast');
      expect(json['dongXeNhapTay'], 'VF 6');
      expect(json, isNot(contains('maModel')));
      expect(json, isNot(contains('maHangXe')));
      expect(find.text('Đăng ký xe mới'), findsNothing);
    },
  );
  testWidgets(
    'empty catalogue enables manual entry and validates missing model',
    (t) async {
      final gateway = Gateway()..noBrands = true;
      await open(t, gateway);
      expect(
        find.byKey(const ValueKey('vehicle-brand-manual-field')),
        findsOneWidget,
      );
      await enter(t, 'vehicle-license-plate-field', '51A-12345');
      await enter(t, 'vehicle-brand-manual-field', 'VinFast');
      await submit(t);
      expect(gateway.created, isNull);
      expect(find.text('Vui lòng nhập dòng xe.'), findsOneWidget);
    },
  );
  testWidgets(
    'brand without models switches to manual input and preserves brand',
    (t) async {
      final gateway = Gateway()..noModels = true;
      await open(t, gateway);
      final brand = find.byKey(const ValueKey('vehicle-brand-field'));
      await t.ensureVisible(brand);
      await t.tap(brand);
      await t.pumpAndSettle();
      await t.tap(find.text('Toyota').last);
      await t.pumpAndSettle();
      final field = t.widget<TextFormField>(
        find.byKey(const ValueKey('vehicle-brand-manual-field')),
      );
      expect(field.controller!.text, 'Toyota');
      expect(find.textContaining('Hãng này chưa có dòng xe'), findsOneWidget);
      await enter(t, 'vehicle-license-plate-field', '51A-12345');
      await enter(t, 'vehicle-model-manual-field', 'Veloz');
      await submit(t);
      expect(gateway.created!.manualModel, 'Veloz');
    },
  );
  testWidgets(
    'manual vehicle can be reopened and updated without converting the catalogue',
    (t) async {
      final gateway = Gateway();
      await open(
        t,
        gateway,
        vehicle: const CustomerVehicle(
          id: 9,
          licensePlate: '51A-12345',
          brand: 'VinFast',
          model: 'VF 6',
        ),
      );
      expect(find.text('VF 6'), findsOneWidget);
      await enter(t, 'vehicle-model-manual-field', 'VF 8');
      await submit(t);
      expect(gateway.updated!.manualBrand, 'VinFast');
      expect(gateway.updated!.manualModel, 'VF 8');
      expect(gateway.updated!.toJson(), isNot(contains('maModel')));
    },
  );
}
