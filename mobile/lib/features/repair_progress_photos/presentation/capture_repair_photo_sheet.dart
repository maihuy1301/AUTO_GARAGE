import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../data/repair_progress_photo_service.dart';

Uint8List? _prepareCameraImage(Uint8List bytes) {
  final decoded = image.decodeImage(bytes);
  if (decoded == null) return null;
  return image.encodeJpg(image.bakeOrientation(decoded), quality: 90);
}

class CaptureRepairPhotoSheet extends StatefulWidget {
  const CaptureRepairPhotoSheet({
    super.key,
    required this.service,
    required this.orderId,
    required this.plate,
  });

  final RepairProgressPhotoService service;
  final int orderId;
  final String plate;

  @override
  State<CaptureRepairPhotoSheet> createState() =>
      _CaptureRepairPhotoSheetState();
}

class _CaptureRepairPhotoSheetState extends State<CaptureRepairPhotoSheet> {
  final _picker = ImagePicker();
  final _description = TextEditingController();
  Uint8List? _bytes;
  String? _uploadId;
  String? _error;
  bool _shared = false;
  bool _uploadStarted = false;
  bool _capturing = false;
  bool _saving = false;
  double? _sendProgress;
  bool _openSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _capture();
    });
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  String _newUploadId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> _capture() async {
    setState(() {
      _capturing = true;
      _error = null;
      _openSettings = false;
    });
    try {
      final permission = await Permission.camera.request();
      if (!mounted) return;
      if (!permission.isGranted) {
        setState(() {
          _error = 'Hãy cấp quyền camera để chụp ảnh tiến độ.';
          _openSettings =
              permission.isPermanentlyDenied || permission.isRestricted;
        });
        return;
      }
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 84,
        requestFullMetadata: false,
      );
      if (photo == null || !mounted) return;
      if (await photo.length() > 8 * 1024 * 1024) {
        if (mounted) setState(() => _error = 'Ảnh tối đa 8 MB. Hãy chụp lại.');
        return;
      }
      final bytes = await compute(
        _prepareCameraImage,
        await photo.readAsBytes(),
      );
      if (!mounted) return;
      if (bytes == null || bytes.length > 8 * 1024 * 1024) {
        setState(
          () => _error =
              'Không đọc được ảnh hoặc ảnh vượt quá 8 MB. Hãy chụp lại.',
        );
        return;
      }
      setState(() {
        _bytes = bytes;
        _uploadId = _newUploadId();
        _shared = false;
        _uploadStarted = false;
      });
    } on Exception {
      if (mounted) setState(() => _error = 'Chưa mở được camera. Hãy thử lại.');
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _save() async {
    final bytes = _bytes;
    if (bytes == null || _saving) return;
    setState(() {
      _saving = true;
      _uploadStarted = true;
      _error = null;
      _sendProgress = null;
    });
    try {
      await widget.service.upload(
        orderId: widget.orderId,
        uploadId: _uploadId!,
        bytes: bytes,
        filename: 'tien-do.jpg',
        description: _description.text.trim(),
        sharedWithCustomer: _shared,
        onSendProgress: (sent, total) {
          if (!mounted || !_saving || total <= 0) return;
          setState(() => _sendProgress = (sent / total).clamp(0.0, 1.0));
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } on RepairPhotoException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final busy = _saving || _capturing;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    return PopScope(
      canPop: !busy,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + keyboard),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Chụp ảnh tiến độ',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: busy ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                [
                  widget.plate,
                  'Lệnh #${widget.orderId}',
                ].where((value) => value.isNotEmpty).join(' · '),
              ),
              const SizedBox(height: 12),
              if (bytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(bytes, height: 220, fit: BoxFit.contain),
                ),
              OutlinedButton.icon(
                onPressed: busy ? null : _capture,
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(bytes == null ? 'Mở camera' : 'Chụp lại'),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (_openSettings)
                TextButton(
                  onPressed: openAppSettings,
                  child: const Text('Mở cài đặt'),
                ),
              if (bytes != null) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _description,
                  enabled: !busy && !_uploadStarted,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú (tùy chọn)',
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Chia sẻ với khách'),
                  subtitle: Text(
                    _shared
                        ? 'Khách sẽ thấy ảnh và ghi chú.'
                        : 'Chỉ hiển thị cho nhân viên có quyền.',
                  ),
                  value: _shared,
                  onChanged: busy || _uploadStarted
                      ? null
                      : (value) => setState(() => _shared = value),
                ),
                if (_saving)
                  _UploadProgress(progress: _sendProgress)
                else
                  FilledButton(
                    onPressed: busy ? null : _save,
                    child: Text(
                      _uploadStarted
                          ? 'Thử gửi lại'
                          : _shared
                          ? 'Gửi ảnh cho khách'
                          : 'Lưu nội bộ',
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UploadProgress extends StatelessWidget {
  const _UploadProgress({required this.progress});

  final double? progress;

  @override
  Widget build(BuildContext context) {
    final value = progress;
    final text = switch (value) {
      null => 'Đang gửi ảnh…',
      1.0 => 'Đã gửi 100% · Đang lưu ảnh…',
      _ => 'Đang gửi ảnh ${(value * 100).floor()}%',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              value: value == 1 ? null : value,
              strokeWidth: 3,
              semanticsLabel: text,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(child: Text(text)),
        ],
      ),
    );
  }
}
