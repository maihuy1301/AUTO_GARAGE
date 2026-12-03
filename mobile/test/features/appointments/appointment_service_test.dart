import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_mobile/core/api/api_client.dart';
import 'package:garage_mobile/core/storage/secure_session_storage.dart';
import 'package:garage_mobile/features/appointments/data/appointment_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Dio dio;
  late AppointmentService service;
  late List<RequestOptions> requests;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'access_token': 'test-token'});
    dio = Dio(BaseOptions(baseUrl: 'http://localhost/api'));
    requests = [];
    const storage = SecureSessionStorage(FlutterSecureStorage());
    service = AppointmentService(ApiClient(dio, storage));
  });

  test('loadBranches reports a connection failure as a readable error', () async {
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.reject(DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      ));
    }));
    await expectLater(
      service.loadBranches(),
      throwsA(isA<AppointmentException>().having(
        (error) => error.message,
        'message',
        contains('Không thể kết nối'),
      )),
    );
  });

  test('tải xe thuộc customer, chi nhánh và dịch vụ qua API tập trung', () async {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          final data = switch (options.path) {
            '/vehicles' => {
              'success': true,
              'data': [
                {
                  'maXe': 7,
                  'bienSo': '51A-11111',
                  'hangXe': 'Toyota',
                  'model': 'Camry',
                },
                {
                  'maXe': 8,
                  'bienSo': '51A-22222',
                  'hangXe': 'Honda',
                  'model': 'Civic',
                  'trangThai': false,
                },
              ],
            },
            '/branches' => {
              'success': true,
              'data': [
                {
                  'maChiNhanh': 2,
                  'tenChiNhanh': 'Chi nhánh Bình Thạnh',
                  'diaChi': 'Bình Thạnh, TP.HCM',
                },
              ],
            },
            '/services' => {
              'success': true,
              'data': [
                {
                  'maDichVu': 1,
                  'tenDichVu': 'Bảo dưỡng định kỳ',
                  'donGia': 250000.0,
                  'thoiGianDuKien': 60,
                },
                {
                  'maDichVu': 2,
                  'tenDichVu': 'Dịch vụ ngưng hoạt động',
                  'trangThai': false,
                },
              ],
            },
            _ => <String, dynamic>{},
          };
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: data,
            ),
          );
        },
      ),
    );

    final options = await service.loadBookingOptions();

    expect(requests.map((request) => request.path), {'/vehicles', '/branches', '/services'});
    expect(options.vehicles.single.licensePlate, '51A-11111');
    expect(options.branches.single.id, 2);
    expect(options.services.single.id, 1);
    expect(options.services.single.name, 'Bảo dưỡng định kỳ');
  });

  test('payload tạo lịch không gửi mã khách hàng từ client và gửi maDichVuList nếu có', () async {
    Map<String, dynamic>? submittedData;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          submittedData = Map<String, dynamic>.from(options.data as Map);
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 201,
              data: {
                'success': true,
                'data': {
                  'maDatLich': 15,
                  'trangThai': 'CHO_XAC_NHAN',
                  'thoiGianHen': '2026-09-10T08:30:00',
                  'bienSoXe': '51A-11111',
                  'tenChiNhanh': 'Garage Trung tâm',
                  'dichVu': [
                    {
                      'maDichVu': 1,
                      'tenDichVu': 'Bảo dưỡng định kỳ',
                    }
                  ],
                },
              },
            ),
          );
        },
      ),
    );

    final result = await service.createAppointment(
      vehicleId: 7,
      branchId: 2,
      appointmentTime: DateTime(2026, 9, 10, 8, 30),
      note: '  Bảo dưỡng định kỳ  ',
      serviceIds: [1, 3],
    );

    expect(submittedData, isNot(contains('maKhachHang')));
    expect(submittedData?['maXe'], 7);
    expect(submittedData?['maChiNhanh'], 2);
    expect(submittedData?['ghiChu'], 'Bảo dưỡng định kỳ');
    expect(submittedData?['maDichVuList'], [1, 3]);
    expect(result.id, 15);
    expect(result.services.single.name, 'Bảo dưỡng định kỳ');
  });

  test('tải lịch của customer và ánh xạ quyền hủy theo trạng thái', () async {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.path, '/appointments');
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': [
                  {
                    'maDatLich': 16,
                    'trangThai': 'DA_TIEP_NHAN',
                    'thoiGianHen': '2026-09-09T09:00:00',
                    'bienSoXe': '51A-11111',
                    'hangXe': 'Toyota',
                    'modelXe': 'Camry',
                    'tenChiNhanh': 'Garage Trung tâm',
                    'ghiChu': 'Kiểm tra phanh',
                    'dichVu': [
                      {
                        'maDichVu': 2,
                        'tenDichVu': 'Kiểm tra phanh',
                      }
                    ],
                  },
                  {
                    'maDatLich': 15,
                    'trangThai': 'CHO_XAC_NHAN',
                    'thoiGianHen': '2026-09-10T08:30:00',
                    'bienSoXe': '51A-11111',
                    'tenChiNhanh': 'Garage Trung tâm',
                    'dichVu': [],
                  },
                ],
              },
            ),
          );
        },
      ),
    );

    final appointments = await service.loadMyAppointments();

    expect(appointments.first.id, 15);
    expect(appointments.first.canCancel, isTrue);
    expect(appointments.first.services, isEmpty);
    expect(appointments.last.canCancel, isFalse);
    expect(appointments.last.vehicleDescription, 'Toyota Camry');
    expect(appointments.last.services.single.name, 'Kiểm tra phanh');
  });

  test('tải chi tiết lịch hẹn bằng endpoint ownership backend', () async {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.method, 'GET');
          expect(options.path, '/appointments/16');
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {
                  'maDatLich': 16,
                  'trangThai': 'DA_TIEP_NHAN',
                  'thoiGianHen': '2026-09-09T09:00:00',
                  'bienSoXe': '51A-11111',
                  'hangXe': 'Toyota',
                  'modelXe': 'Camry',
                  'tenChiNhanh': 'Garage Trung tâm',
                  'dichVu': [
                    {
                      'maDichVu': 1,
                      'tenDichVu': 'Bảo dưỡng định kỳ',
                      'donGia': 300000,
                    }
                  ],
                },
              },
            ),
          );
        },
      ),
    );

    final appointment = await service.loadAppointment(16);

    expect(appointment.id, 16);
    expect(appointment.status, 'DA_TIEP_NHAN');
    expect(appointment.progressStep, 2);
    expect(appointment.services.single.name, 'Bảo dưỡng định kỳ');
    expect(appointment.services.single.price, 300000);
  });

  test(
    'hủy lịch bằng endpoint hiện có và nhận trạng thái từ backend',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.method, 'PATCH');
            expect(options.path, '/appointments/15/cancel');
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'success': true,
                  'data': {
                    'maDatLich': 15,
                    'trangThai': 'HUY',
                    'thoiGianHen': '2026-09-10T08:30:00',
                    'bienSoXe': '51A-11111',
                    'tenChiNhanh': 'Garage Trung tâm',
                  },
                },
              ),
            );
          },
        ),
      );

      final result = await service.cancelAppointment(15);

      expect(result.status, 'HUY');
      expect(result.canCancel, isFalse);
    },
  );

  test('ưu tiên thông báo lỗi nghiệp vụ từ backend', () async {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.reject(
            DioException(
              requestOptions: options,
              response: Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 409,
                data: {
                  'success': false,
                  'message': 'Xe đã có lịch hẹn vào thời điểm này',
                },
              ),
            ),
          );
        },
      ),
    );

    await expectLater(
      service.createAppointment(
        vehicleId: 7,
        branchId: 2,
        appointmentTime: DateTime.now().add(const Duration(days: 1)),
      ),
      throwsA(
        isA<AppointmentException>().having(
          (error) => error.message,
          'message',
          'Xe đã có lịch hẹn vào thời điểm này',
        ),
      ),
    );
  });
}
