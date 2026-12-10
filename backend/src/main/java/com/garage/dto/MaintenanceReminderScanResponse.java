package com.garage.dto;

public record MaintenanceReminderScanResponse(
        int soThongBaoDaGui,
        int soHangMucDaNhac,
        int soHangMucChuyenQuaHan
) {}
