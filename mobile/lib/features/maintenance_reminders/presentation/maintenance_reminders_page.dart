import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../data/maintenance_reminder_service.dart';
import '../domain/maintenance_reminder_models.dart';

class MaintenanceRemindersPage extends StatefulWidget {
  const MaintenanceRemindersPage({
    super.key,
    this.gateway,
    this.initialVehicleId,
  });

  final MaintenanceReminderGateway? gateway;
  final int? initialVehicleId;

  @override
  State<MaintenanceRemindersPage> createState() =>
      _MaintenanceRemindersPageState();
}

class _MaintenanceRemindersPageState extends State<MaintenanceRemindersPage> {
  late MaintenanceReminderGateway _gateway;
  bool _initialized = false;
  bool _loading = true;
  String? _error;
  List<MaintenanceReminder> _reminders = const [];
  int? _selectedVehicleId;
  final Set<int> _dismissingIds = {};

  @override
  void initState() {
    super.initState();
    _selectedVehicleId = widget.initialVehicleId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _gateway = widget.gateway ?? context.read<MaintenanceReminderGateway>();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _gateway.loadReminders();
      if (!mounted) return;
      setState(() {
        _reminders = items;
        if (_selectedVehicleId != null &&
            !items.any((item) => item.vehicleId == _selectedVehicleId)) {
          _selectedVehicleId = null;
        }
      });
    } on MaintenanceReminderException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) {
        setState(() => _error = 'Không thể tải lịch bảo dưỡng.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _dismiss(MaintenanceReminder reminder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bỏ qua nhắc bảo dưỡng'),
        content: Text(
          'Bạn có chắc muốn bỏ qua mốc "${reminder.itemName}" cho xe ${reminder.licensePlate}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bỏ qua'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _dismissingIds.add(reminder.id));
    try {
      final updated = await _gateway.dismissReminder(reminder.id);
      if (!mounted) return;
      setState(() {
        _reminders = _reminders
            .map((item) => item.id == updated.id ? updated : item)
            .toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã bỏ qua nhắc bảo dưỡng.')),
      );
    } on MaintenanceReminderException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _dismissingIds.remove(reminder.id));
    }
  }

  void _bookFromReminder(MaintenanceReminder reminder) {
    final query = <String, String>{
      'vehicleId': '${reminder.vehicleId}',
    };
    if (reminder.branchId != null) {
      query['branchId'] = '${reminder.branchId}';
    }
    if (reminder.serviceId != null) {
      query['serviceIds'] = '${reminder.serviceId}';
    }
    final uri = Uri(path: '/appointments', queryParameters: query);
    context.push(uri.toString());
  }

  @override
  Widget build(BuildContext context) {
    final vehicleMap = <int, String>{};
    for (final item in _reminders) {
      vehicleMap.putIfAbsent(item.vehicleId, () => item.licensePlate);
    }

    final filtered = _selectedVehicleId == null
        ? _reminders
        : _reminders
            .where((item) => item.vehicleId == _selectedVehicleId)
            .toList();

    final attention = filtered.where((item) => item.needsAttention).toList();
    final upcoming = filtered.where((item) => item.isUpcoming).toList();
    final scheduledOrClosed = filtered
        .where((item) => item.isScheduled || item.isClosed)
        .toList();

    final totalAttention = _reminders.where((e) => e.needsAttention).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Lịch bảo dưỡng')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const ValueKey('maintenance-reminders-page'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.event_repeat_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Nhắc bảo dưỡng định kỳ',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _loading
                        ? 'Đang kiểm tra các mốc bảo dưỡng theo ngày & số km...'
                        : totalAttention > 0
                        ? '$totalAttention hạng mục cần chú ý đặt lịch sớm'
                        : '${_reminders.length} mốc bảo dưỡng đang được theo dõi',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
            if (vehicleMap.length > 1) ...[
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('Tất cả xe'),
                      selected: _selectedVehicleId == null,
                      onSelected: (_) =>
                          setState(() => _selectedVehicleId = null),
                    ),
                    const SizedBox(width: 8),
                    for (final entry in vehicleMap.entries) ...[
                      FilterChip(
                        label: Text(entry.value),
                        selected: _selectedVehicleId == entry.key,
                        onSelected: (_) =>
                            setState(() => _selectedVehicleId = entry.key),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      const Icon(Icons.cloud_off_rounded, size: 36),
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        key: const ValueKey('maintenance-reminders-error'),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              )
            else if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  children: [
                    Icon(
                      Icons.verified_outlined,
                      size: 48,
                      color: AppColors.primary,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Chưa có mốc bảo dưỡng nào',
                      key: ValueKey('maintenance-reminders-empty'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Sau khi hoàn tất sửa chữa/thay phụ tùng định kỳ, lịch nhắc bảo dưỡng sẽ tự động xuất hiện tại đây.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else ...[
              if (attention.isNotEmpty) ...[
                _SectionHeader(
                  title: 'Cần chú ý (${attention.length})',
                  color: AppColors.danger,
                ),
                for (final item in attention)
                  _ReminderCard(
                    reminder: item,
                    dismissing: _dismissingIds.contains(item.id),
                    onBook: () => _bookFromReminder(item),
                    onDismiss: () => _dismiss(item),
                  ),
                const SizedBox(height: 8),
              ],
              if (upcoming.isNotEmpty) ...[
                _SectionHeader(
                  title: 'Sắp tới (${upcoming.length})',
                  color: AppColors.primary,
                ),
                for (final item in upcoming)
                  _ReminderCard(
                    reminder: item,
                    dismissing: _dismissingIds.contains(item.id),
                    onBook: () => _bookFromReminder(item),
                    onDismiss: () => _dismiss(item),
                  ),
                const SizedBox(height: 8),
              ],
              if (scheduledOrClosed.isNotEmpty) ...[
                _SectionHeader(
                  title: 'Đã đặt lịch & Lịch sử (${scheduledOrClosed.length})',
                  color: AppColors.onSurfaceVariant,
                ),
                for (final item in scheduledOrClosed)
                  _ReminderCard(
                    reminder: item,
                    dismissing: _dismissingIds.contains(item.id),
                    onBook: () => _bookFromReminder(item),
                    onDismiss: () => _dismiss(item),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.color});

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    required this.reminder,
    required this.dismissing,
    required this.onBook,
    required this.onDismiss,
  });

  final MaintenanceReminder reminder;
  final bool dismissing;
  final VoidCallback onBook;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final badgeColor = _statusColor(reminder);
    return Card(
      key: ValueKey('reminder-${reminder.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reminder.itemName,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${reminder.licensePlate}${reminder.vehicleName != null && reminder.vehicleName!.trim().isNotEmpty ? ' · ${reminder.vehicleName}' : ''}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    reminder.statusLabel,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                if (reminder.dueDate != null)
                  _InfoChip(
                    icon: Icons.calendar_today_rounded,
                    label: _dateSummary(reminder),
                    highlight: reminder.overdue || reminder.dueSoon,
                  ),
                if (reminder.dueKm != null)
                  _InfoChip(
                    icon: Icons.speed_rounded,
                    label: _kmSummary(reminder),
                    highlight:
                        reminder.kmRemaining != null &&
                        reminder.kmRemaining! <= 500,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${reminder.sourceLabel}${reminder.branchName != null ? ' · ${reminder.branchName}' : ''}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            if (reminder.isActionable) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: ValueKey('book-reminder-${reminder.id}'),
                      onPressed: onBook,
                      icon: const Icon(Icons.event_available_rounded, size: 18),
                      label: const Text('Đặt lịch ngay'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    key: ValueKey('dismiss-reminder-${reminder.id}'),
                    onPressed: dismissing ? null : onDismiss,
                    child: Text(dismissing ? 'Đang xử lý...' : 'Bỏ qua'),
                  ),
                ],
              ),
            ] else if (reminder.isScheduled &&
                reminder.appointmentId != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () =>
                      context.push('/tracking/${reminder.appointmentId}'),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: Text('Xem lịch hẹn #${reminder.appointmentId}'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static Color _statusColor(MaintenanceReminder reminder) {
    if (reminder.status == 'QUA_HAN' || reminder.overdue) {
      return AppColors.danger;
    }
    if (reminder.status == 'DA_NHAC' || reminder.dueSoon) {
      return AppColors.warning;
    }
    if (reminder.status == 'DA_DAT_LICH') {
      return AppColors.tertiary;
    }
    if (reminder.status == 'HOAN_TAT') {
      return AppColors.success;
    }
    if (reminder.isClosed) {
      return AppColors.onSurfaceVariant;
    }
    return AppColors.primary;
  }

  static String _formatDate(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year}';
  }

  static String _formatNumber(int value) {
    final s = value.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final remaining = s.length - i;
      if (i > 0 && remaining % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return value < 0 ? '-${buf.toString()}' : buf.toString();
  }

  static String _dateSummary(MaintenanceReminder reminder) {
    final formatted = _formatDate(reminder.dueDate!);
    final days = reminder.daysRemaining;
    if (days == null) return 'Hạn: $formatted';
    if (days < 0) return '$formatted (Quá hạn ${days.abs()} ngày)';
    if (days == 0) return '$formatted (Hôm nay)';
    return '$formatted (Còn $days ngày)';
  }

  static String _kmSummary(MaintenanceReminder reminder) {
    final target = '${_formatNumber(reminder.dueKm!)} km';
    final remaining = reminder.kmRemaining;
    if (remaining == null) return 'Mốc: $target';
    if (remaining < 0) {
      return '$target (Vượt ${_formatNumber(remaining.abs())} km)';
    }
    return '$target (Còn ${_formatNumber(remaining)} km)';
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.icon,
    required this.label,
    required this.highlight,
  });

  final IconData icon;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final color = highlight ? AppColors.secondary : AppColors.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: color,
            fontWeight: highlight ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ],
    );
  }
}
