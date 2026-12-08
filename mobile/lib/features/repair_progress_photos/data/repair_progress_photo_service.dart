import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/api/api_client.dart';

class RepairProgressPhoto {
  RepairProgressPhoto.fromJson(Map<String, dynamic> json)
    : id = (json['id'] as num).toInt(),
      orderId = (json['orderId'] as num).toInt(),
      description = json['description'] as String?,
      recordedAt = DateTime.tryParse(json['recordedAt']?.toString() ?? ''),
      sharedWithCustomer = json['sharedWithCustomer'] == true,
      technicianName = json['technicianName'] as String?,
      canManage = json['canManage'] == true;

  final int id;
  final int orderId;
  final String? description;
  final DateTime? recordedAt;
  final bool sharedWithCustomer;
  final String? technicianName;
  final bool canManage;
}

class DirectRepairVisit {
  DirectRepairVisit.fromJson(Map<String, dynamic> json)
    : receptionId = (json['receptionId'] as num).toInt(),
      plate = json['plate'] as String,
      branchName = json['branchName'] as String,
      receivedAt = DateTime.tryParse(json['receivedAt']?.toString() ?? '');

  final int receptionId;
  final String plate;
  final String branchName;
  final DateTime? receivedAt;
}

class RepairPhotoException implements Exception {
  const RepairPhotoException(this.message);

  final String message;
}

class RepairProgressPhotoService {
  RepairProgressPhotoService(this._apiClient);

  static const _base = '/repair-progress-photos';
  final ApiClient _apiClient;

  Future<List<RepairProgressPhoto>> forOrder(int orderId) =>
      _list('$_base/orders/$orderId', RepairProgressPhoto.fromJson);

  Future<List<RepairProgressPhoto>> forAppointment(int appointmentId) =>
      _list('$_base/appointments/$appointmentId', RepairProgressPhoto.fromJson);

  Future<List<RepairProgressPhoto>> forDirectVisit(int receptionId) =>
      _list('$_base/direct-visits/$receptionId', RepairProgressPhoto.fromJson);

  Future<List<DirectRepairVisit>> directVisits() =>
      _list('$_base/direct-visits', DirectRepairVisit.fromJson);

  Future<List<T>> _list<T>(
    String path,
    T Function(Map<String, dynamic>) parse,
  ) async {
    try {
      final response = await _apiClient.dio.get<Map<String, dynamic>>(path);
      final data = response.data?['data'];
      if (response.data?['success'] != true || data is! List) {
        throw const RepairPhotoException('Không thể tải danh sách ảnh.');
      }
      return data
          .map((row) => parse(Map<String, dynamic>.from(row as Map)))
          .toList();
    } on DioException catch (error) {
      throw _error(error, 'Không thể tải dữ liệu. Vui lòng thử lại.');
    }
  }

  Future<Uint8List> download(
    RepairProgressPhoto photo, {
    required bool staffView,
  }) async {
    final path = staffView ? '$_base/orders' : '$_base/customer/orders';
    final response = await _apiClient.dio.get<List<int>>(
      '$path/${photo.orderId}/${photo.id}/content',
      options: Options(responseType: ResponseType.bytes),
    );
    final data = response.data;
    if (data == null || data.isEmpty) {
      throw const RepairPhotoException('Không thể mở ảnh.');
    }
    return Uint8List.fromList(data);
  }

  Future<void> upload({
    required int orderId,
    required String uploadId,
    required Uint8List bytes,
    required String filename,
    required String description,
    required bool sharedWithCustomer,
    ProgressCallback? onSendProgress,
  }) async {
    try {
      final response = await _apiClient.dio.post<Map<String, dynamic>>(
        '$_base/orders/$orderId',
        data: FormData.fromMap({
          'file': MultipartFile.fromBytes(bytes, filename: filename),
          'uploadId': uploadId,
          if (description.isNotEmpty) 'description': description,
          'sharedWithCustomer': sharedWithCustomer.toString(),
        }),
        onSendProgress: onSendProgress,
      );
      if (response.data?['success'] != true) {
        throw const RepairPhotoException('Không thể gửi ảnh.');
      }
    } on DioException catch (error) {
      throw _error(error, 'Chưa gửi được ảnh. Vui lòng thử lại.');
    }
  }

  Future<void> changeVisibility(RepairProgressPhoto photo, bool shared) =>
      _change(
        () => _apiClient.dio.patch<Map<String, dynamic>>(
          '$_base/orders/${photo.orderId}/${photo.id}/visibility',
          data: {'sharedWithCustomer': shared},
        ),
      );

  Future<void> remove(RepairProgressPhoto photo) => _change(
    () => _apiClient.dio.delete<Map<String, dynamic>>(
      '$_base/orders/${photo.orderId}/${photo.id}',
    ),
  );

  Future<void> _change(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) async {
    const fallback = 'Không thể cập nhật ảnh. Vui lòng thử lại.';
    try {
      final response = await request();
      if (response.data?['success'] != true) {
        throw const RepairPhotoException(fallback);
      }
    } on DioException catch (error) {
      throw _error(error, fallback);
    }
  }

  RepairPhotoException _error(DioException error, String fallback) {
    final data = error.response?.data;
    final message = data is Map ? data['message'] : null;
    return RepairPhotoException(message is String ? message : fallback);
  }
}
