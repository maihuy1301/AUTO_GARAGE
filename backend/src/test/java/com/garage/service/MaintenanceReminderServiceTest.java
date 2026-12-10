package com.garage.service;

import com.garage.dto.MaintenanceReminderResponse;
import com.garage.dto.MaintenanceReminderScanResponse;
import com.garage.entity.*;
import com.garage.repository.*;
import com.garage.security.BranchAuthorizationService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.List;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class MaintenanceReminderServiceTest {

    @Mock private NhacBaoDuongRepository reminderRepository;
    @Mock private PhieuSuaChuaRepository repairOrderRepository;
    @Mock private PhieuSuaChuaDichVuRepository repairServiceRepository;
    @Mock private PhieuSuaChuaPhuTungRepository repairPartRepository;
    @Mock private NguoiDungRepository userRepository;
    @Mock private KhachHangRepository customerRepository;
    @Mock private BranchAuthorizationService branchAuthorizationService;
    @Mock private NotificationService notificationService;

    private MaintenanceReminderService service;

    @BeforeEach
    void setUp() {
        service = new MaintenanceReminderService(
                reminderRepository,
                repairOrderRepository,
                repairServiceRepository,
                repairPartRepository,
                userRepository,
                customerRepository,
                branchAuthorizationService,
                notificationService,
                7,
                500,
                14
        );
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
    }

    private Xe sampleVehicle(int vehicleId, int customerId, int currentKm) {
        NguoiDung u = new NguoiDung();
        u.setMaNguoiDung(customerId * 10);
        u.setTenDangNhap("cust" + customerId);
        u.setHoTen("Khach " + customerId);
        u.setTrangThai(true);

        KhachHang kh = new KhachHang();
        kh.setMaKhachHang(customerId);
        kh.setNguoiDung(u);

        Xe xe = new Xe();
        xe.setMaXe(vehicleId);
        xe.setBienSo("51A-1111" + vehicleId);
        xe.setKhachHang(kh);
        xe.setSoKmHienTai(currentKm);
        xe.setTrangThai(true);
        return xe;
    }

    @Test
    void handleVehicleHandover_prioritizesPartCycleOverLinkedService_andClosesOldReminder() {
        ChiNhanh branch = new ChiNhanh();
        branch.setMaChiNhanh(1);
        branch.setTenChiNhanh("CN 1");

        Xe vehicle = sampleVehicle(10, 1, 20000);

        PhieuTiepNhan reception = new PhieuTiepNhan();
        reception.setMaTiepNhan(100);
        reception.setXe(vehicle);
        reception.setChiNhanh(branch);
        reception.setSoKm(20000);

        BanGiaoXe handover = new BanGiaoXe();
        handover.setMaTiepNhan(100);
        handover.setThoiGianBanGiao(LocalDateTime.of(2026, 12, 8, 10, 0));

        PhieuSuaChua order = new PhieuSuaChua();
        order.setMaPhieuSuaChua(200);
        order.setPhieuTiepNhan(reception);
        order.setChiNhanh(branch);
        order.setTrangThai("HOAN_TAT");

        // Service 1 (Thay nhớt): cycle 180d/5000km, linked to synthetic oil part (365d/10000km)
        DichVu oilService = new DichVu();
        oilService.setMaDichVu(1);
        oilService.setTenDichVu("Thay nhớt động cơ");
        oilService.setChuKyBaoDuongNgay(180);
        oilService.setChuKyBaoDuongKm(5000);

        PhieuSuaChuaDichVu roOil = new PhieuSuaChuaDichVu();
        roOil.setMaChiTiet(11);
        roOil.setPhieuSuaChua(order);
        roOil.setDichVu(oilService);
        roOil.setTrangThai("HOAN_TAT");

        PhuTung syntheticOil = new PhuTung();
        syntheticOil.setMaPhuTung(50);
        syntheticOil.setTenPhuTung("Nhớt tổng hợp 5W-30");
        syntheticOil.setChuKyBaoDuongNgay(365);
        syntheticOil.setChuKyBaoDuongKm(10000);

        PhieuSuaChuaPhuTung roPart = new PhieuSuaChuaPhuTung();
        roPart.setPhieuSuaChua(order);
        roPart.setPhuTung(syntheticOil);
        roPart.setDichVuChiTiet(roOil);
        roPart.setSoLuong(1);

        // Service 2 (Cân bằng động): no part, cycle 180d/10000km -> should create service-level reminder
        DichVu alignService = new DichVu();
        alignService.setMaDichVu(2);
        alignService.setTenDichVu("Cân bằng động");
        alignService.setChuKyBaoDuongNgay(180);
        alignService.setChuKyBaoDuongKm(10000);

        PhieuSuaChuaDichVu roAlign = new PhieuSuaChuaDichVu();
        roAlign.setMaChiTiet(12);
        roAlign.setPhieuSuaChua(order);
        roAlign.setDichVu(alignService);
        roAlign.setTrangThai("HOAN_TAT");

        // Existing old reminder for same part should be closed to HOAN_TAT
        NhacBaoDuong oldReminder = new NhacBaoDuong();
        oldReminder.setMaNhac(999);
        oldReminder.setXe(vehicle);
        oldReminder.setPhuTung(syntheticOil);
        oldReminder.setTrangThai(MaintenanceReminderService.STATUS_NOTIFIED);

        when(repairOrderRepository.findAllByPhieuTiepNhanMaTiepNhan(100)).thenReturn(List.of(order));
        when(repairPartRepository.findByPhieuSuaChuaMaPhieuSuaChua(200)).thenReturn(List.of(roPart));
        when(repairServiceRepository.findByPhieuSuaChuaMaPhieuSuaChua(200)).thenReturn(List.of(roOil, roAlign));
        when(reminderRepository.findByXeMaXeAndTrangThaiIn(eq(10), anyCollection())).thenReturn(List.of(oldReminder));
        when(reminderRepository.existsByPhieuSuaChuaMaPhieuSuaChuaAndPhuTungMaPhuTung(200, 50)).thenReturn(false);
        when(reminderRepository.existsByPhieuSuaChuaMaPhieuSuaChuaAndDichVuMaDichVuAndPhuTungIsNull(200, 2)).thenReturn(false);

        service.handleVehicleHandover(reception, handover);

        ArgumentCaptor<NhacBaoDuong> captor = ArgumentCaptor.forClass(NhacBaoDuong.class);
        verify(reminderRepository, times(3)).save(captor.capture());

        List<NhacBaoDuong> saved = captor.getAllValues();
        assertEquals(MaintenanceReminderService.STATUS_COMPLETED, saved.get(0).getTrangThai());

        // Created 1st: synthetic oil (365 days / 30000 km) — NOT duplicated by oilService!
        NhacBaoDuong createdPartReminder = saved.get(1);
        assertEquals(50, createdPartReminder.getPhuTung().getMaPhuTung());
        assertEquals(1, createdPartReminder.getDichVu().getMaDichVu());
        assertEquals(LocalDate.of(2027, 12, 8), createdPartReminder.getNgayDuKien());
        assertEquals(30000, createdPartReminder.getKmDuKien());
        assertEquals(MaintenanceReminderService.STATUS_PENDING, createdPartReminder.getTrangThai());
        assertFalse(createdPartReminder.getDaGuiThongBao());

        // Created 2nd: alignService (180 days / 30000 km)
        NhacBaoDuong createdServiceReminder = saved.get(2);
        assertNull(createdServiceReminder.getPhuTung());
        assertEquals(2, createdServiceReminder.getDichVu().getMaDichVu());
        assertEquals(LocalDate.of(2026, 12, 8).plusDays(180), createdServiceReminder.getNgayDuKien());
        assertEquals(30000, createdServiceReminder.getKmDuKien());
    }

    @Test
    void scanAndNotifyDueReminders_groupsMultipleDueItemsPerVehicleIntoOneNotification_andMarksOverdue() {
        Xe vehicle = sampleVehicle(10, 1, 24600);
        LocalDate today = LocalDate.now(ZoneId.of("Asia/Ho_Chi_Minh"));

        NhacBaoDuong dueByDate = new NhacBaoDuong();
        dueByDate.setMaNhac(1);
        dueByDate.setXe(vehicle);
        dueByDate.setTenHangMuc("Nhớt động cơ 5W-30");
        dueByDate.setNgayDuKien(today.plusDays(3));
        dueByDate.setTrangThai(MaintenanceReminderService.STATUS_PENDING);
        dueByDate.setDaGuiThongBao(false);

        NhacBaoDuong dueByKm = new NhacBaoDuong();
        dueByKm.setMaNhac(2);
        dueByKm.setXe(vehicle);
        dueByKm.setTenHangMuc("Lọc gió động cơ");
        dueByKm.setNgayDuKien(today.plusDays(60));
        dueByKm.setKmDuKien(25000); // 24600 >= 25000 - 500
        dueByKm.setTrangThai(MaintenanceReminderService.STATUS_PENDING);
        dueByKm.setDaGuiThongBao(false);

        NhacBaoDuong overdueNotified = new NhacBaoDuong();
        overdueNotified.setMaNhac(3);
        overdueNotified.setXe(vehicle);
        overdueNotified.setTenHangMuc("Má phanh trước");
        overdueNotified.setNgayDuKien(today.minusDays(20)); // > 14 days overdue
        overdueNotified.setTrangThai(MaintenanceReminderService.STATUS_NOTIFIED);
        overdueNotified.setDaGuiThongBao(true);

        when(reminderRepository.findByTrangThaiIn(anyCollection()))
                .thenReturn(List.of(dueByDate, dueByKm, overdueNotified));

        MaintenanceReminderScanResponse result = service.scanAndNotifyDueReminders(null);

        assertEquals(1, result.soThongBaoDaGui());
        assertEquals(2, result.soHangMucDaNhac());
        assertEquals(1, result.soHangMucChuyenQuaHan());
        assertEquals(MaintenanceReminderService.STATUS_NOTIFIED, dueByDate.getTrangThai());
        assertTrue(dueByDate.getDaGuiThongBao());
        assertEquals(MaintenanceReminderService.STATUS_NOTIFIED, dueByKm.getTrangThai());
        assertTrue(dueByKm.getDaGuiThongBao());
        assertEquals(MaintenanceReminderService.STATUS_OVERDUE, overdueNotified.getTrangThai());

        verify(notificationService, times(1)).sendNotification(
                eq(vehicle.getKhachHang().getNguoiDung()),
                contains("51A-111110"),
                argThat(msg -> msg.contains("Nhớt động cơ 5W-30") && msg.contains("Lọc gió động cơ")),
                eq("MAINTENANCE_REMINDER"),
                eq(10)
        );
    }

    @Test
    void appointmentCreatedAndCancelled_syncsReminderStatus() {
        Xe vehicle = sampleVehicle(10, 1, 20000);
        DichVu dv = new DichVu();
        dv.setMaDichVu(5);
        dv.setTenDichVu("Thay dầu máy");

        DatLich appointment = new DatLich();
        appointment.setMaDatLich(77);
        appointment.setXe(vehicle);

        NhacBaoDuong reminder = new NhacBaoDuong();
        reminder.setMaNhac(1);
        reminder.setXe(vehicle);
        reminder.setDichVu(dv);
        reminder.setTrangThai(MaintenanceReminderService.STATUS_NOTIFIED);
        reminder.setDaGuiThongBao(true);

        when(reminderRepository.findByXeMaXeAndTrangThaiIn(eq(10), anyCollection())).thenReturn(List.of(reminder));
        service.onAppointmentCreated(appointment, List.of(dv));
        assertEquals(MaintenanceReminderService.STATUS_BOOKED, reminder.getTrangThai());
        assertEquals(appointment, reminder.getDatLich());

        when(reminderRepository.findByDatLichMaDatLich(77)).thenReturn(List.of(reminder));
        service.onAppointmentCancelled(appointment);
        assertEquals(MaintenanceReminderService.STATUS_NOTIFIED, reminder.getTrangThai());
        assertNull(reminder.getDatLich());
    }

    @Test
    void dismissReminder_customerCannotDismissAnotherCustomersVehicle() {
        SecurityContextHolder.getContext().setAuthentication(
                new UsernamePasswordAuthenticationToken("cust1", "pw",
                        List.of(new SimpleGrantedAuthority("ROLE_CUSTOMER")))
        );

        NguoiDung u1 = new NguoiDung();
        u1.setMaNguoiDung(10);
        u1.setTrangThai(true);
        KhachHang kh1 = new KhachHang();
        kh1.setMaKhachHang(1);

        Xe otherVehicle = sampleVehicle(20, 2, 10000);
        NhacBaoDuong otherReminder = new NhacBaoDuong();
        otherReminder.setMaNhac(88);
        otherReminder.setXe(otherVehicle);
        otherReminder.setTrangThai(MaintenanceReminderService.STATUS_PENDING);

        when(reminderRepository.findById(88)).thenReturn(Optional.of(otherReminder));
        when(userRepository.findByTenDangNhapOrEmail("cust1", "cust1")).thenReturn(Optional.of(u1));
        when(customerRepository.findByNguoiDungMaNguoiDung(10)).thenReturn(Optional.of(kh1));

        assertThrows(AccessDeniedException.class, () -> service.dismissReminder(88));
        verify(reminderRepository, never()).save(any());
    }

    @Test
    void getReminders_customerSeesOnlyOwnReminders() {
        SecurityContextHolder.getContext().setAuthentication(
                new UsernamePasswordAuthenticationToken("cust1", "pw",
                        List.of(new SimpleGrantedAuthority("ROLE_CUSTOMER")))
        );
        NguoiDung u1 = new NguoiDung();
        u1.setMaNguoiDung(10);
        u1.setTrangThai(true);
        KhachHang kh1 = new KhachHang();
        kh1.setMaKhachHang(1);

        Xe vehicle = sampleVehicle(10, 1, 20000);
        NhacBaoDuong r = new NhacBaoDuong();
        r.setMaNhac(1);
        r.setXe(vehicle);
        r.setTenHangMuc("Thay dầu động cơ");
        r.setNgayDuKien(LocalDate.now(ZoneId.of("Asia/Ho_Chi_Minh")).plusDays(5));
        r.setKmDuKien(25000);
        r.setTrangThai(MaintenanceReminderService.STATUS_PENDING);
        r.setDaGuiThongBao(false);

        when(userRepository.findByTenDangNhapOrEmail("cust1", "cust1")).thenReturn(Optional.of(u1));
        when(customerRepository.findByNguoiDungMaNguoiDung(10)).thenReturn(Optional.of(kh1));
        when(reminderRepository.findByXeKhachHangMaKhachHangOrderByNgayDuKienAscMaNhacDesc(1))
                .thenReturn(List.of(r));

        List<MaintenanceReminderResponse> res = service.getReminders(null, null, null, null);
        assertEquals(1, res.size());
        assertTrue(res.get(0).sapDenHan());
        assertFalse(res.get(0).quaHan());
    }
}
