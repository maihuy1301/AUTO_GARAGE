import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_mobile/core/api/api_client.dart';
import 'package:garage_mobile/core/storage/secure_session_storage.dart';
import 'package:garage_mobile/features/maintenance_reminders/data/maintenance_reminder_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Dio dio;
  late MaintenanceReminderService service;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'garage_access_token': 'test-token',
    });
    dio = Dio(BaseOptions(baseUrl: 'http://localhost/api'));
    service = MaintenanceReminderService(
      ApiClient(dio, const SecureSessionStorage(FlutterSecureStorage())),
    );
  });

  test('loads reminders and parses fields accurately', () async {
    final requests = <String>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add('${options.method} ${options.path}');
          expect(options.headers['Authorization'], 'Bearer test-token');
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              data: {
                'success': true,
                'data': [
                  {
                    'maNhac': 11,
                    'maXe': 5,
                    'bienSo': '51A-123.45',
                    'tenXe': 'Toyota Vios',
                    'soKmHienTai': 14600,
                    'maChiNhanh': 1,
                    'tenChiNhanh': 'Chi nhánh Quận 1',
                    'maDichVu': 2,
                    'tenDichVu': 'Thay dầu nhớt',
                    'maPhuTung': 7,
                    'tenPhuTung': 'Dầu nhớt 5W-30',
                    'tenHangMuc': 'Dầu nhớt 5W-30',
                    'nguonChuKy': 'PHU_TUNG',
                    'ngayDuKien': '2026-12-12',
                    'kmDuKien': 15000,
                    'trangThai': 'DA_NHAC',
                    'daGuiThongBao': true,
                    'sapDenHan': true,
                    'quaHan': false,
                    'soNgayConLai': 4,
                    'soKmConLai': 400,
                  },
                ],
              },
            ),
          );
        },
      ),
    );

    final items = await service.loadReminders(vehicleId: 5);
    expect(items, hasLength(1));
    final first = items.single;
    expect(first.id, 11);
    expect(first.vehicleId, 5);
    expect(first.licensePlate, '51A-123.45');
    expect(first.itemName, 'Dầu nhớt 5W-30');
    expect(first.cycleSource, 'PHU_TUNG');
    expect(first.dueKm, 15000);
    expect(first.kmRemaining, 400);
    expect(first.needsAttention, true);
    expect(requests, contains('GET /maintenance-reminders'));
  });

  test('dismisses reminder via PATCH endpoint', () async {
    String? capturedMethod;
    String? capturedPath;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          capturedMethod = options.method;
          capturedPath = options.path;
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              data: {
                'success': true,
                'data': {
                  'maNhac': 11,
                  'maXe': 5,
                  'bienSo': '51A-123.45',
                  'tenHangMuc': 'Dầu nhớt 5W-30',
                  'trangThai': 'DA_BO_QUA',
                  'daGuiThongBao': true,
                  'sapDenHan': false,
                  'quaHan': false,
                },
              },
            ),
          );
        },
      ),
    );

    final updated = await service.dismissReminder(11);
    expect(capturedMethod, 'PATCH');
    expect(capturedPath, '/maintenance-reminders/11/dismiss');
    expect(updated.status, 'DA_BO_QUA');
    expect(updated.isClosed, true);
  });
}
