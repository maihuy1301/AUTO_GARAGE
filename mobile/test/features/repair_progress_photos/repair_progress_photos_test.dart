import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_mobile/core/api/api_client.dart';
import 'package:garage_mobile/core/storage/secure_session_storage.dart';
import 'package:garage_mobile/features/appointments/data/appointment_service.dart';
import 'package:garage_mobile/features/appointments/presentation/appointment_detail_page.dart';
import 'package:garage_mobile/features/repair_progress_photos/data/repair_progress_photo_service.dart';
import 'package:garage_mobile/features/repair_progress_photos/presentation/direct_repair_photo_section.dart';
import 'package:garage_mobile/features/repair_progress_photos/presentation/repair_photo_gallery.dart';
import 'package:image/image.dart' as image;
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Dio dio;
  late ApiClient client;
  late RepairProgressPhotoService photos;
  final requests = <RequestOptions>[];
  final jpeg = image.encodeJpg(image.Image(width: 10, height: 10));
  const staffOrder = '/repair-progress-photos/orders/20';
  late List<Map<String, dynamic>> staffPhotos;
  Completer<void>? staffListGate;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'garage_access_token': 'test-token',
    });
    requests.clear();
    staffPhotos = [];
    staffListGate = null;
    dio = Dio(BaseOptions(baseUrl: 'http://localhost/api'));
    addTearDown(dio.close);
    client = ApiClient(dio, const SecureSessionStorage(FlutterSecureStorage()));
    photos = RepairProgressPhotoService(client);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          requests.add(request);
          if (request.path == staffOrder && request.method == 'GET') {
            await staffListGate?.future;
          }
          if (request.path == '$staffOrder/7/visibility') {
            staffPhotos[0]['sharedWithCustomer'] =
                (request.data as Map)['sharedWithCustomer'];
          } else if (request.path == '$staffOrder/7' &&
              request.method == 'DELETE') {
            staffPhotos.clear();
          }
          request.onSendProgress?.call(30, 60);
          final data = switch (request.path) {
            staffOrder => staffPhotos,
            '/appointments/16' => {
              'maDatLich': 16,
              'trangThai': 'DA_TIEP_NHAN',
              'thoiGianHen': '2026-12-07T09:00:00',
              'bienSoXe': '51A-11111',
            },
            '/repair-progress-photos/direct-visits' => [
              {
                'receptionId': 9,
                'plate': '51A-11111',
                'branchName': 'Garage Trung tâm',
                'receivedAt': '2026-12-07T09:00:00',
              },
            ],
            '/repair-progress-photos/appointments/16' ||
            '/repair-progress-photos/direct-visits/9' => [
              {
                'id': 7,
                'orderId': 20,
                'description': 'Đã thay má phanh',
                'recordedAt': '2026-12-07T10:00:00',
                'sharedWithCustomer': true,
              },
            ],
            _ => null,
          };
          handler.resolve(
            Response(
              requestOptions: request,
              data: request.responseType == ResponseType.bytes
                  ? jpeg
                  : {'success': true, 'data': data},
            ),
          );
        },
      ),
    );
  });

  testWidgets('khách mở ảnh đã chia sẻ ngay trong chi tiết lịch hẹn', (
    tester,
  ) async {
    await tester.pumpWidget(
      Provider.value(
        value: photos,
        child: MaterialApp(
          home: Scaffold(
            body: AppointmentDetailPage(
              appointmentId: 16,
              gateway: AppointmentService(client),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final caption = find.text('Đã thay má phanh');
    await tester.scrollUntilVisible(
      caption,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Ảnh tiến độ sửa chữa'), findsOneWidget);
    expect(caption, findsOneWidget);
    expect(find.text('Xóa ảnh'), findsNothing);
    await tester.tap(caption);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final binary = requests.singleWhere(
      (request) => request.path.endsWith('/content'),
    );
    expect(binary.path, '/repair-progress-photos/customer/orders/20/7/content');
    expect(binary.headers['Authorization'], 'Bearer test-token');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('khách có thể chọn xe sửa trực tiếp để xem ảnh', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DirectRepairPhotoSection(service: photos)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Xe sửa trực tiếp'), findsOneWidget);
    await tester.tap(find.text('51A-11111'));
    await tester.pumpAndSettle();
    expect(find.text('Đã thay má phanh'), findsOneWidget);
    expect(
      requests.map((request) => request.path),
      contains('/repair-progress-photos/direct-visits/9'),
    );
  });

  testWidgets('làm mới ảnh hiện vòng tải rồi hiển thị ảnh mới và thao tác', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RepairPhotoGallery(
            service: photos,
            staffView: true,
            loadPhotos: () => photos.forOrder(20),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chưa có ảnh tiến độ.'), findsOneWidget);

    staffPhotos.add({
      'id': 7,
      'orderId': 20,
      'description': 'Ảnh vừa tải lên',
      'sharedWithCustomer': true,
      'canManage': true,
    });
    final gate = staffListGate = Completer<void>();
    await tester.tap(find.byTooltip('Cập nhật ảnh'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Đang tải danh sách ảnh…'), findsOneWidget);

    gate.complete();
    staffListGate = null;
    await tester.pumpAndSettle();
    expect(find.text('Ảnh vừa tải lên'), findsOneWidget);
    expect(find.text('Đã gửi cho khách'), findsOneWidget);

    expect(find.text('Xóa ảnh'), findsOneWidget);
    await tester.tap(find.text('Gỡ chia sẻ'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Gỡ chia sẻ'));
    await tester.pumpAndSettle();
    expect(find.text('Nội bộ'), findsOneWidget);
    expect(find.text('Ảnh vừa tải lên'), findsOneWidget);

    await tester.tap(find.text('Xóa ảnh'));
    await tester.pumpAndSettle();
    expect(requests.where((request) => request.method == 'DELETE'), isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa ảnh'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có ảnh tiến độ.'), findsOneWidget);
    expect(
      requests.where((request) => request.method == 'DELETE').single.path,
      '$staffOrder/7',
    );
  });

  test('multipart gửi quyền hiển thị và mã gửi lại theo từng ảnh', () async {
    const key = '53ff633e-4b00-483a-bf9b-96163485238a';
    for (final shared in [false, true]) {
      double? progress;
      await photos.upload(
        orderId: 20,
        uploadId: key,
        bytes: jpeg,
        filename: 'tien-do.jpg',
        description: 'Đã thay má phanh',
        sharedWithCustomer: shared,
        onSendProgress: (sent, total) => progress = sent / total,
      );
      expect(progress, .5);
      final request = requests.last;
      final form = request.data as FormData;
      expect(request.method, 'POST');
      expect(request.path, '/repair-progress-photos/orders/20');
      expect(Map.fromEntries(form.fields), {
        'uploadId': key,
        'description': 'Đã thay má phanh',
        'sharedWithCustomer': shared.toString(),
      });
      expect(form.files.single.key, 'file');
    }
  });
}
