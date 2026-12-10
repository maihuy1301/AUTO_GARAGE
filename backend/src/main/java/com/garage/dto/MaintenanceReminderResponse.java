package com.garage.dto;

import java.time.LocalDate;
import java.time.LocalDateTime;

public record MaintenanceReminderResponse(
        Integer maNhac,
        Integer maXe,
        String bienSo,
        String tenXe,
        Integer soKmHienTai,
        Integer maKhachHang,
        String tenKhachHang,
        String soDienThoaiKhachHang,
        Integer maChiNhanh,
        String tenChiNhanh,
        Integer maDichVu,
        String tenDichVu,
        Integer maPhuTung,
        String tenPhuTung,
        Integer maPhieuSuaChua,
        Integer maDatLich,
        String tenHangMuc,
        String nguonChuKy, // PHU_TUNG | DICH_VU
        LocalDate ngayDuKien,
        Integer kmDuKien,
        String trangThai,
        Boolean daGuiThongBao,
        Boolean sapDenHan,
        Boolean quaHan,
        Long soNgayConLai,
        Integer soKmConLai,
        LocalDateTime ngayTao,
        LocalDateTime ngayGuiThongBao
) {}
