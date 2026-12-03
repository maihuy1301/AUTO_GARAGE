import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../appointments/data/appointment_service.dart';
import '../../appointments/domain/appointment_models.dart';
import 'garage_map_link.dart';

class NearbyGaragesPage extends StatefulWidget {
  const NearbyGaragesPage({super.key});

  @override
  State<NearbyGaragesPage> createState() => _NearbyGaragesPageState();
}

class _NearbyGaragesPageState extends State<NearbyGaragesPage> {
  late Future<List<BranchOption>> _branches;
  Position? _position;
  bool _locating = false;
  bool _openingMap = false;
  String? _locationMessage;

  @override
  void initState() {
    super.initState();
    _branches = context.read<AppointmentService>().loadBranches();
  }

  Future<void> _offerLocationSettings({required bool permissionBlocked}) async {
    if (!mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          permissionBlocked ? 'Cho phép truy cập vị trí' : 'Bật vị trí',
        ),
        content: Text(
          permissionBlocked
              ? 'Hãy mở cài đặt ứng dụng và cho phép AutoCare truy cập vị trí khi sử dụng ứng dụng để tìm gara gần bạn.'
              : 'Hãy bật dịch vụ vị trí trên điện thoại để tìm gara gần bạn.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Để sau'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Mở cài đặt'),
          ),
        ],
      ),
    );
    if (!mounted || open != true) return;
    final opened = permissionBlocked
        ? await Geolocator.openAppSettings()
        : await Geolocator.openLocationSettings();
    if (!mounted) return;
    setState(() {
      _locationMessage = opened
          ? 'Sau khi bật vị trí và cấp quyền, quay lại rồi bấm Dùng vị trí của tôi.'
          : 'Chưa mở được cài đặt. Hãy bật vị trí và cấp quyền cho AutoCare trong cài đặt điện thoại.';
    });
  }

  Future<void> _findNearby() async {
    setState(() {
      _locating = true;
      _locationMessage = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        await _offerLocationSettings(permissionBlocked: false);
        return;
      }
      if (!mounted) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && mounted) {
        permission = await Geolocator.requestPermission();
      }
      if (!mounted) return;
      if (permission == LocationPermission.deniedForever) {
        await _offerLocationSettings(permissionBlocked: true);
        return;
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        setState(() {
          _locationMessage =
              'Bạn chưa cho phép truy cập vị trí. Hãy bấm Dùng vị trí của tôi để thử cấp quyền lại hoặc chọn gara theo địa chỉ.';
        });
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      setState(() => _position = position);
    } on Exception {
      if (mounted) {
        setState(() {
          _locationMessage =
              'Chưa lấy được vị trí. Hãy thử lại hoặc chọn theo địa chỉ.';
        });
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _showMapMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openMap(int branchId, {required bool directions}) async {
    if (_openingMap) return;
    setState(() => _openingMap = true);
    try {
      final request = context.read<AppointmentService>().loadBranches();
      final current = await request;
      if (!mounted) return;
      setState(() {
        _branches = request;
      });

      final branch = current.where((item) => item.id == branchId).firstOrNull;
      if (branch == null) {
        _showMapMessage(
          'Gara này không còn trong danh sách chi nhánh hoạt động.',
        );
        return;
      }
      if (directions && !branch.hasCoordinates) {
        _showMapMessage(
          'Gara chưa có tọa độ xác nhận. Bạn có thể tìm theo địa chỉ.',
        );
        return;
      }
      final url = garageMapLink(branch, directions: directions);
      if (url == null) {
        _showMapMessage('Gara chưa có địa chỉ để mở trên bản đồ.');
        return;
      }
      if (await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      )) {
        return;
      }
      _showMapMessage('Chưa mở được Google Maps. Hãy thử lại.');
    } on AppointmentException {
      _showMapMessage(
        'Chưa kiểm tra được vị trí mới nhất của gara. Hãy thử lại.',
      );
    } on Exception {
      _showMapMessage('Chưa mở được Google Maps. Hãy thử lại.');
    } finally {
      if (mounted) setState(() => _openingMap = false);
    }
  }

  Future<void> _reloadBranches() async {
    final next = context.read<AppointmentService>().loadBranches();
    setState(() {
      _branches = next;
      _position = null;
      _locationMessage = null;
    });
    try {
      await next;
    } on Exception {
      // FutureBuilder displays the loading error and offers a retry.
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _locating || _openingMap;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tìm gara gần tôi'),
        actions: [
          IconButton(
            tooltip: 'Tải lại danh sách',
            onPressed: busy ? null : _reloadBranches,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<BranchOption>>(
        future: _branches,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      snapshot.error is AppointmentException
                          ? (snapshot.error as AppointmentException).message
                          : 'Chưa tải được danh sách gara.',
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      onPressed: _reloadBranches,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            );
          }
          final branches = snapshot.data!;
          if (branches.isEmpty) {
            return const Center(
              child: Text('Chưa có chi nhánh đang hoạt động.'),
            );
          }
          final position = _position;
          final distances = {
            if (position != null)
              for (final branch in branches)
                if (branch.hasCoordinates)
                  branch.id: Geolocator.distanceBetween(
                    position.latitude,
                    position.longitude,
                    branch.latitude!,
                    branch.longitude!,
                  ),
          };
          final sorted = [...branches]
            ..sort((a, b) {
              final left = distances[a.id] ?? double.infinity;
              final right = distances[b.id] ?? double.infinity;
              final order = left.compareTo(right);
              return order == 0 ? a.id.compareTo(b.id) : order;
            });
          final canRank = branches.any((branch) => branch.hasCoordinates);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
            children: [
              FilledButton.icon(
                onPressed: !canRank || busy ? null : _findNearby,
                icon: const Icon(Icons.my_location),
                label: const Text('Dùng vị trí của tôi'),
              ),
              if (busy) const LinearProgressIndicator(),
              if (!canRank)
                const Text(
                  'Các gara chưa có vị trí xác nhận nên chưa thể tính khoảng cách. Bạn có thể tra địa chỉ trên bản đồ.',
                ),
              if (_locationMessage != null)
                Text(_locationMessage!)
              else if (canRank &&
                  position != null &&
                  distances.length < branches.length)
                const Text(
                  'Chỉ tính khoảng cách cho gara đã có tọa độ xác minh.',
                ),
              for (final branch in sorted)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          branch.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(branch.address),
                        if (!branch.hasCoordinates)
                          const Text('Chưa có vị trí xác nhận'),
                        if (distances[branch.id] case final distance?)
                          Text(
                            'Cách khoảng ${(distance / 1000).toStringAsFixed(1)} km theo đường thẳng',
                          ),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (branch.hasCoordinates)
                              TextButton.icon(
                                onPressed: busy
                                    ? null
                                    : () =>
                                          _openMap(branch.id, directions: true),
                                icon: const Icon(Icons.directions_outlined),
                                label: const Text('Chỉ đường'),
                              ),
                            TextButton.icon(
                              onPressed:
                                  busy ||
                                      (!branch.hasCoordinates &&
                                          branch.address.trim().isEmpty)
                                  ? null
                                  : () =>
                                        _openMap(branch.id, directions: false),
                              icon: const Icon(Icons.map_outlined),
                              label: Text(
                                branch.hasCoordinates
                                    ? 'Xem ghim'
                                    : 'Tìm trên bản đồ',
                              ),
                            ),
                            TextButton(
                              onPressed: () => context.go(
                                '/appointments?branchId=${branch.id}',
                              ),
                              child: const Text('Đặt lịch tại đây'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
