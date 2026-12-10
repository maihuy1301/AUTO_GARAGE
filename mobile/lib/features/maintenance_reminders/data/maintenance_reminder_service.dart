import 'package:dio/dio.dart';

import '../../../core/api/api_client.dart';
import '../domain/maintenance_reminder_models.dart';

abstract interface class MaintenanceReminderGateway {
  Future<List<MaintenanceReminder>> loadReminders({
    int? vehicleId,
    String? status,
  });

  Future<MaintenanceReminder> dismissReminder(int id);
}

class MaintenanceReminderException implements Exception {
  const MaintenanceReminderException(this.message);
  final String message;
}

class MaintenanceReminderService implements MaintenanceReminderGateway {
  const MaintenanceReminderService(this._api);

  final ApiClient _api;

  @override
  Future<List<MaintenanceReminder>> loadReminders({
    int? vehicleId,
    String? status,
  }) async {
    final query = <String, dynamic>{};
    if (vehicleId != null) query['maXe'] = vehicleId;
    if (status != null && status.isNotEmpty) query['trangThai'] = status;

    final data = await _request(
      '/maintenance-reminders',
      queryParameters: query.isEmpty ? null : query,
    );
    try {
      return (data as List)
          .map(
            (item) =>
                MaintenanceReminder.fromJson(item as Map<String, dynamic>),
          )
          .toList();
    } on Object {
      throw const MaintenanceReminderException(
        'Dữ liệu lịch bảo dưỡng không hợp lệ.',
      );
    }
  }

  @override
  Future<MaintenanceReminder> dismissReminder(int id) async {
    final data = await _request(
      '/maintenance-reminders/$id/dismiss',
      method: 'PATCH',
    );
    try {
      return MaintenanceReminder.fromJson(data as Map<String, dynamic>);
    } on Object {
      throw const MaintenanceReminderException(
        'Không thể cập nhật trạng thái nhắc bảo dưỡng.',
      );
    }
  }

  Future<Object?> _request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _api.dio.request<Map<String, dynamic>>(
        path,
        queryParameters: queryParameters,
        options: Options(method: method),
      );
      final body = response.data;
      if (body?['success'] != true) {
        throw MaintenanceReminderException(
          body?['message']?.toString() ??
              'Không thể xử lý lịch bảo dưỡng. Vui lòng thử lại.',
        );
      }
      return body?['data'];
    } on MaintenanceReminderException {
      rethrow;
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        throw const MaintenanceReminderException(
          'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        );
      }
      if (error.response?.statusCode == 403) {
        throw const MaintenanceReminderException(
          'Bạn không có quyền truy cập lịch bảo dưỡng này.',
        );
      }
      final serverMsg = error.response?.data is Map<String, dynamic>
          ? (error.response!.data as Map<String, dynamic>)['message']
                ?.toString()
          : null;
      throw MaintenanceReminderException(
        serverMsg ?? 'Không thể kết nối đến máy chủ. Vui lòng thử lại.',
      );
    } on Object {
      throw const MaintenanceReminderException(
        'Dữ liệu lịch bảo dưỡng không hợp lệ.',
      );
    }
  }
}
