class MaintenanceReminder {
  const MaintenanceReminder({
    required this.id,
    required this.vehicleId,
    required this.licensePlate,
    this.vehicleName,
    this.currentKm,
    this.branchId,
    this.branchName,
    this.serviceId,
    this.serviceName,
    this.partId,
    this.partName,
    this.repairOrderId,
    this.appointmentId,
    required this.itemName,
    this.cycleSource,
    this.dueDate,
    this.dueKm,
    required this.status,
    required this.notified,
    required this.dueSoon,
    required this.overdue,
    this.daysRemaining,
    this.kmRemaining,
    this.createdAt,
    this.notifiedAt,
  });

  final int id;
  final int vehicleId;
  final String licensePlate;
  final String? vehicleName;
  final int? currentKm;
  final int? branchId;
  final String? branchName;
  final int? serviceId;
  final String? serviceName;
  final int? partId;
  final String? partName;
  final int? repairOrderId;
  final int? appointmentId;
  final String itemName;
  final String? cycleSource;
  final DateTime? dueDate;
  final int? dueKm;
  final String status;
  final bool notified;
  final bool dueSoon;
  final bool overdue;
  final int? daysRemaining;
  final int? kmRemaining;
  final DateTime? createdAt;
  final DateTime? notifiedAt;

  bool get isActionable =>
      status == 'CHO_NHAC' || status == 'DA_NHAC' || status == 'QUA_HAN';

  bool get needsAttention =>
      isActionable && (status == 'QUA_HAN' || status == 'DA_NHAC' || overdue || dueSoon);

  bool get isUpcoming => status == 'CHO_NHAC' && !dueSoon && !overdue;

  bool get isScheduled => status == 'DA_DAT_LICH';

  bool get isClosed =>
      status == 'HOAN_TAT' || status == 'DA_BO_QUA' || status == 'HUY';

  String get statusLabel {
    switch (status) {
      case 'CHO_NHAC':
        return dueSoon ? 'Sắp đến hạn' : 'Chờ nhắc';
      case 'DA_NHAC':
        return 'Đã nhắc';
      case 'QUA_HAN':
        return 'Quá hạn';
      case 'DA_DAT_LICH':
        return 'Đã đặt lịch';
      case 'HOAN_TAT':
        return 'Hoàn tất';
      case 'DA_BO_QUA':
        return 'Đã bỏ qua';
      case 'HUY':
        return 'Đã hủy';
      default:
        return status;
    }
  }

  String get sourceLabel =>
      cycleSource == 'PHU_TUNG' ? 'Theo phụ tùng' : 'Theo dịch vụ';

  factory MaintenanceReminder.fromJson(Map<String, dynamic> json) {
    int? asInt(Object? value) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value);
      return null;
    }

    DateTime? asDate(Object? value) {
      if (value is String && value.isNotEmpty) {
        return DateTime.tryParse(value);
      }
      return null;
    }

    return MaintenanceReminder(
      id: asInt(json['maNhac']) ?? 0,
      vehicleId: asInt(json['maXe']) ?? 0,
      licensePlate: json['bienSo'] as String? ?? '',
      vehicleName: json['tenXe'] as String?,
      currentKm: asInt(json['soKmHienTai']),
      branchId: asInt(json['maChiNhanh']),
      branchName: json['tenChiNhanh'] as String?,
      serviceId: asInt(json['maDichVu']),
      serviceName: json['tenDichVu'] as String?,
      partId: asInt(json['maPhuTung']),
      partName: json['tenPhuTung'] as String?,
      repairOrderId: asInt(json['maPhieuSuaChua']),
      appointmentId: asInt(json['maDatLich']),
      itemName:
          (json['tenHangMuc'] as String?)?.trim().isNotEmpty == true
              ? (json['tenHangMuc'] as String).trim()
              : (json['tenPhuTung'] as String?) ??
                    (json['tenDichVu'] as String?) ??
                    'Bảo dưỡng định kỳ',
      cycleSource: json['nguonChuKy'] as String?,
      dueDate: asDate(json['ngayDuKien']),
      dueKm: asInt(json['kmDuKien']),
      status: json['trangThai'] as String? ?? 'CHO_NHAC',
      notified: json['daGuiThongBao'] as bool? ?? false,
      dueSoon: json['sapDenHan'] as bool? ?? false,
      overdue: json['quaHan'] as bool? ?? false,
      daysRemaining: asInt(json['soNgayConLai']),
      kmRemaining: asInt(json['soKmConLai']),
      createdAt: asDate(json['ngayTao']),
      notifiedAt: asDate(json['ngayGuiThongBao']),
    );
  }
}
