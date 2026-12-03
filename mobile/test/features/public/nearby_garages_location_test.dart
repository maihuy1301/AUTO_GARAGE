import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:garage_mobile/core/api/api_client.dart';
import 'package:garage_mobile/core/storage/secure_session_storage.dart';
import 'package:garage_mobile/features/appointments/data/appointment_service.dart';
import 'package:garage_mobile/features/appointments/domain/appointment_models.dart';
import 'package:garage_mobile/features/public/presentation/nearby_garages_page.dart';

class _Branches extends AppointmentService {
  _Branches()
    : super(
        ApiClient(Dio(), const SecureSessionStorage(FlutterSecureStorage())),
      );

  List<BranchOption> branches = const [
    BranchOption(
      id: 1,
      name: 'Gara thử',
      address: 'Địa chỉ thử',
      latitude: 10.77,
      longitude: 106.70,
    ),
  ];
  bool offline = false;

  @override
  Future<List<BranchOption>> loadBranches() async {
    if (offline) throw const AppointmentException('Không có kết nối');
    return branches;
  }
}

class _Location extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.denied;
  int permissionRequests = 0;
  int appSettingsOpened = 0;
  int locationSettingsOpened = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return permission;
  }

  @override
  Future<bool> openAppSettings() async {
    appSettingsOpened++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettingsOpened++;
    return true;
  }
}

void main() {
  const mapsChannel = MethodChannel('plugins.flutter.io/url_launcher');
  final openedUrls = <Uri>[];
  late GeolocatorPlatform original;
  late _Location location;
  setUp(() {
    original = GeolocatorPlatform.instance;
    location = _Location();
    GeolocatorPlatform.instance = location;
  });
  tearDown(() {
    GeolocatorPlatform.instance = original;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(mapsChannel, null);
    openedUrls.clear();
  });

  Future<void> openPage(WidgetTester tester, {_Branches? service}) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(mapsChannel, (call) async {
          if (call.method == 'launch') {
            openedUrls.add(Uri.parse(call.arguments['url'] as String));
            return true;
          }
          return null;
        });
    await tester.pumpWidget(
      Provider<AppointmentService>(
        create: (_) => service ?? _Branches(),
        child: const MaterialApp(home: NearbyGaragesPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('requests location permission only after tapping the button', (
    tester,
  ) async {
    await openPage(tester);
    expect(location.permissionRequests, 0);
    await tester.tap(find.text('Dùng vị trí của tôi'));
    await tester.pumpAndSettle();
    expect(location.permissionRequests, 1);
    expect(
      find.textContaining('Bạn chưa cho phép truy cập vị trí'),
      findsOneWidget,
    );
    expect(find.text('Gara thử'), findsOneWidget);
  });

  testWidgets('GPS disabled offers location settings and respects cancel', (
    tester,
  ) async {
    location.enabled = false;
    await openPage(tester);
    await tester.tap(find.text('Dùng vị trí của tôi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Bật vị trí'), findsOneWidget);
    await tester.tap(find.text('Để sau'));
    await tester.pumpAndSettle();
    expect(location.locationSettingsOpened, 0);
    await tester.tap(find.text('Dùng vị trí của tôi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Mở cài đặt'));
    await tester.pumpAndSettle();
    expect(location.locationSettingsOpened, 1);
    expect(location.permissionRequests, 0);
  });

  testWidgets('blocked permission offers the application settings', (
    tester,
  ) async {
    location.permission = LocationPermission.deniedForever;
    await openPage(tester);
    await tester.tap(find.text('Dùng vị trí của tôi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Cho phép truy cập vị trí'), findsOneWidget);
    await tester.tap(find.text('Mở cài đặt'));
    await tester.pumpAndSettle();
    expect(location.appSettingsOpened, 1);
    expect(location.permissionRequests, 0);
  });

  testWidgets(
    'pin and directions use coordinates fetched after the page opened',
    (tester) async {
      final service = _Branches();
      await openPage(tester, service: service);
      service.branches = const [
        BranchOption(
          id: 1,
          name: 'Gara thử',
          address: 'Địa chỉ sau khi cập nhật ghim',
          latitude: 10.782356,
          longitude: 106.715623,
        ),
      ];

      await tester.tap(find.text('Xem ghim'));
      await tester.pumpAndSettle();
      expect(openedUrls.single.path, '/maps/search/');
      expect(
        openedUrls.single.queryParameters['query'],
        '10.782356,106.715623',
      );
      expect(find.text('Địa chỉ sau khi cập nhật ghim'), findsOneWidget);

      service.branches = const [
        BranchOption(
          id: 1,
          name: 'Gara thử',
          address: 'Địa chỉ sau khi cập nhật ghim',
          latitude: 10.782489,
          longitude: 106.715721,
        ),
      ];
      await tester.tap(find.text('Chỉ đường'));
      await tester.pumpAndSettle();
      expect(openedUrls.last.path, '/maps/dir/');
      expect(
        openedUrls.last.queryParameters['destination'],
        '10.782489,106.715721',
      );
    },
  );

  testWidgets('does not open a stale pin when the latest data is unavailable', (
    tester,
  ) async {
    final service = _Branches();
    await openPage(tester, service: service);
    service.offline = true;

    await tester.tap(find.text('Xem ghim'));
    await tester.pumpAndSettle();
    expect(openedUrls, isEmpty);
    expect(
      find.textContaining('Chưa kiểm tra được vị trí mới nhất'),
      findsOneWidget,
    );
    expect(find.text('Gara thử'), findsOneWidget);
  });

  testWidgets('refreshes the map actions when a stored pin is removed', (
    tester,
  ) async {
    final service = _Branches();
    await openPage(tester, service: service);
    service.branches = const [
      BranchOption(id: 1, name: 'Gara thử', address: 'Địa chỉ thử'),
    ];

    await tester.tap(find.text('Chỉ đường'));
    await tester.pumpAndSettle();
    expect(openedUrls, isEmpty);
    expect(find.text('Chỉ đường'), findsNothing);

    await tester.tap(find.text('Tìm trên bản đồ'));
    await tester.pumpAndSettle();
    expect(openedUrls.single.queryParameters['query'], 'Địa chỉ thử');
  });
}
