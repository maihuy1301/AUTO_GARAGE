import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/repair_progress_photo_service.dart';

enum _PhotoAction { share, unshare, delete }

String repairPhotoDate(DateTime time) {
  final date = time.toLocal();
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${twoDigits(date.hour)}:${twoDigits(date.minute)} · '
      '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year}';
}

class RepairPhotoGallery extends StatefulWidget {
  const RepairPhotoGallery({
    super.key,
    required this.service,
    required this.loadPhotos,
    this.staffView = false,
    this.onCapture,
    this.showCaptureButton = false,
  });

  final RepairProgressPhotoService service;
  final Future<List<RepairProgressPhoto>> Function() loadPhotos;
  final bool staffView;
  final Future<bool> Function()? onCapture;
  final bool showCaptureButton;

  @override
  State<RepairPhotoGallery> createState() => _RepairPhotoGalleryState();
}

class _RepairPhotoGalleryState extends State<RepairPhotoGallery> {
  late Future<List<RepairProgressPhoto>> _photos;
  int _visible = 6;
  int? _editingPhotoId;

  @override
  void initState() {
    super.initState();
    _photos = widget.loadPhotos();
  }

  void _reload() {
    final next = widget.loadPhotos();
    setState(() {
      _photos = next;
    });
  }

  Future<void> _capture() async {
    if (await widget.onCapture!() && mounted) _reload();
  }

  Future<void> _manage(RepairProgressPhoto photo, _PhotoAction action) async {
    if (_editingPhotoId != null) return;
    final label = switch (action) {
      _PhotoAction.share => 'Gửi cho khách',
      _PhotoAction.unshare => 'Gỡ chia sẻ',
      _PhotoAction.delete => 'Xóa ảnh',
    };
    final message = switch (action) {
      _PhotoAction.share => 'Khách hàng sẽ thấy ảnh và ghi chú.',
      _PhotoAction.unshare => 'Ảnh sẽ được giữ trong nội bộ garage.',
      _PhotoAction.delete => 'Ảnh sẽ bị xóa khỏi phiếu. Không thể khôi phục.',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$label?'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _editingPhotoId = photo.id);
    try {
      if (action == _PhotoAction.delete) {
        await widget.service.remove(photo);
      } else {
        await widget.service.changeVisibility(
          photo,
          action == _PhotoAction.share,
        );
      }
      if (!mounted) return;
      _reload();
      final result = switch (action) {
        _PhotoAction.share => 'Đã gửi ảnh cho khách.',
        _PhotoAction.unshare => 'Đã gỡ chia sẻ ảnh.',
        _PhotoAction.delete => 'Đã xóa ảnh.',
      };
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result)));
    } on RepairPhotoException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _editingPhotoId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<List<RepairProgressPhoto>>(
          key: ValueKey(_photos),
          future: _photos,
          builder: (context, snapshot) {
            final waiting = snapshot.connectionState != ConnectionState.done;
            final photos = snapshot.data ?? [];
            final error = snapshot.error;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.staffView
                            ? 'Ảnh tiến độ'
                            : 'Ảnh tiến độ sửa chữa',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      onPressed: waiting || _editingPhotoId != null
                          ? null
                          : _reload,
                      tooltip: 'Cập nhật ảnh',
                      icon: waiting
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                semanticsLabel: 'Đang tải ảnh tiến độ',
                              ),
                            )
                          : const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
                if (widget.showCaptureButton || widget.onCapture != null)
                  FilledButton.tonalIcon(
                    onPressed:
                        widget.onCapture == null || _editingPhotoId != null
                        ? null
                        : _capture,
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Chụp ảnh tiến độ'),
                  ),
                const SizedBox(height: 8),
                if (waiting)
                  const Text('Đang tải danh sách ảnh…')
                else if (error != null)
                  Text(
                    error is RepairPhotoException
                        ? error.message
                        : 'Không thể tải ảnh tiến độ.',
                  )
                else if (photos.isEmpty)
                  Text(
                    widget.staffView
                        ? 'Chưa có ảnh tiến độ.'
                        : 'Garage chưa chia sẻ ảnh tiến độ.',
                  )
                else ...[
                  for (final photo in photos.take(_visible))
                    _RepairPhotoTile(
                      key: ValueKey(photo.id),
                      photo: photo,
                      service: widget.service,
                      staffView: widget.staffView,
                      editing: _editingPhotoId == photo.id,
                      onManage:
                          widget.staffView &&
                              photo.canManage &&
                              _editingPhotoId == null
                          ? (action) => _manage(photo, action)
                          : null,
                    ),
                  if (photos.length > _visible)
                    TextButton(
                      onPressed: () => setState(() => _visible += 6),
                      child: const Text('Xem thêm ảnh'),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RepairPhotoTile extends StatefulWidget {
  const _RepairPhotoTile({
    super.key,
    required this.photo,
    required this.service,
    required this.staffView,
    required this.editing,
    this.onManage,
  });

  final RepairProgressPhoto photo;
  final RepairProgressPhotoService service;
  final bool staffView;
  final bool editing;
  final ValueChanged<_PhotoAction>? onManage;

  @override
  State<_RepairPhotoTile> createState() => _RepairPhotoTileState();
}

class _RepairPhotoTileState extends State<_RepairPhotoTile> {
  late Future<Uint8List> _image;

  @override
  void initState() {
    super.initState();
    _image = widget.service.download(widget.photo, staffView: widget.staffView);
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    final description = photo.description ?? 'Ảnh sửa chữa';
    final caption = [
      if (photo.recordedAt != null) repairPhotoDate(photo.recordedAt!),
      if (widget.staffView && photo.technicianName != null)
        photo.technicianName!,
      if (widget.staffView)
        photo.sharedWithCustomer ? 'Đã gửi cho khách' : 'Nội bộ',
    ].join('\n');

    return FutureBuilder<Uint8List>(
      future: _image,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        final tile = ListTile(
          contentPadding: EdgeInsets.zero,
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: bytes == null
                ? SizedBox(
                    width: 64,
                    height: 52,
                    child: Center(
                      child: snapshot.hasError
                          ? const Icon(Icons.broken_image_outlined)
                          : const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                semanticsLabel: 'Đang tải ảnh',
                              ),
                            ),
                    ),
                  )
                : Image.memory(
                    bytes,
                    width: 64,
                    height: 52,
                    fit: BoxFit.cover,
                    cacheWidth: 160,
                  ),
          ),
          title: Text(description),
          subtitle: caption.isEmpty ? null : Text(caption),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (snapshot.hasError)
                IconButton(
                  tooltip: 'Thử tải lại ảnh',
                  onPressed: () {
                    final next = widget.service.download(
                      photo,
                      staffView: widget.staffView,
                    );
                    setState(() {
                      _image = next;
                    });
                  },
                  icon: const Icon(Icons.refresh_rounded),
                ),
              if (widget.editing)
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    semanticsLabel: 'Đang cập nhật ảnh',
                  ),
                )
              else if (bytes != null)
                const Icon(Icons.chevron_right_rounded),
            ],
          ),
          onTap: bytes == null
              ? null
              : () => showDialog<void>(
                  context: context,
                  builder: (context) => Dialog(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: InteractiveViewer(
                            maxScale: 5,
                            child: Image.memory(
                              bytes,
                              semanticLabel: description,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Đóng'),
                        ),
                      ],
                    ),
                  ),
                ),
        );
        if (!widget.staffView || !photo.canManage) return tile;

        final manage = widget.onManage;
        final visibilityAction = photo.sharedWithCustomer
            ? _PhotoAction.unshare
            : _PhotoAction.share;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tile,
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: manage == null
                      ? null
                      : () => manage(visibilityAction),
                  child: Text(
                    photo.sharedWithCustomer ? 'Gỡ chia sẻ' : 'Gửi cho khách',
                  ),
                ),
                TextButton.icon(
                  onPressed: manage == null
                      ? null
                      : () => manage(_PhotoAction.delete),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Xóa ảnh'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
