package com.garage.service;

import com.garage.dto.MaintenanceReminderResponse;
import com.garage.dto.MaintenanceReminderScanResponse;
import com.garage.dto.MaintenanceReminderSummaryResponse;
import com.garage.entity.*;
import com.garage.exception.BadRequestException;
import com.garage.exception.ResourceNotFoundException;
import com.garage.repository.*;
import com.garage.security.BranchAuthorizationService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.*;
import java.util.stream.Collectors;

@Service
public class MaintenanceReminderService {

    public static final String STATUS_PENDING = "CHO_NHAC";
    public static final String STATUS_NOTIFIED = "DA_NHAC";
    public static final String STATUS_BOOKED = "DA_DAT_LICH";
    public static final String STATUS_OVERDUE = "QUA_HAN";
    public static final String STATUS_COMPLETED = "HOAN_TAT";
    public static final String STATUS_CANCELLED = "HUY";

    private static final Set<String> OPEN_STATUSES = Set.of(
            STATUS_PENDING, STATUS_NOTIFIED, STATUS_BOOKED, STATUS_OVERDUE
    );
    private static final Set<String> BOOKABLE_OPEN_STATUSES = Set.of(
            STATUS_PENDING, STATUS_NOTIFIED, STATUS_OVERDUE
    );
    private static final ZoneId VN_ZONE = ZoneId.of("Asia/Ho_Chi_Minh");
    private static final DateTimeFormatter DATE_FMT = DateTimeFormatter.ofPattern("dd/MM/yyyy");

    private final NhacBaoDuongRepository reminderRepository;
    private final PhieuSuaChuaRepository repairOrderRepository;
    private final PhieuSuaChuaDichVuRepository repairServiceRepository;
    private final PhieuSuaChuaPhuTungRepository repairPartRepository;
    private final NguoiDungRepository userRepository;
    private final KhachHangRepository customerRepository;
    private final BranchAuthorizationService branchAuthorizationService;
    private final NotificationService notificationService;

    private final int leadDays;
    private final int leadKm;
    private final int overdueDays;

    @Autowired
    public MaintenanceReminderService(
            NhacBaoDuongRepository reminderRepository,
            PhieuSuaChuaRepository repairOrderRepository,
            PhieuSuaChuaDichVuRepository repairServiceRepository,
            PhieuSuaChuaPhuTungRepository repairPartRepository,
            NguoiDungRepository userRepository,
            KhachHangRepository customerRepository,
            BranchAuthorizationService branchAuthorizationService,
            NotificationService notificationService,
            @Value("${garage.maintenance-reminder.lead-days:7}") int leadDays,
            @Value("${garage.maintenance-reminder.lead-km:500}") int leadKm,
            @Value("${garage.maintenance-reminder.overdue-days:14}") int overdueDays) {
        this.reminderRepository = reminderRepository;
        this.repairOrderRepository = repairOrderRepository;
        this.repairServiceRepository = repairServiceRepository;
        this.repairPartRepository = repairPartRepository;
        this.userRepository = userRepository;
        this.customerRepository = customerRepository;
        this.branchAuthorizationService = branchAuthorizationService;
        this.notificationService = notificationService;
        this.leadDays = Math.max(0, leadDays);
        this.leadKm = Math.max(0, leadKm);
        this.overdueDays = Math.max(1, overdueDays);
    }

    /**
     * Kích hoạt khi bàn giao xe:
     * 1) Đóng các nhắc cũ cùng Xe & Phụ tùng/Dịch vụ sang HOAN_TAT.
     * 2) Tạo nhắc chu kỳ mới (CHO_NHAC, DaGuiThongBao=false) theo ưu tiên PhuTung -> DichVu.
     */
    @Transactional
    public void handleVehicleHandover(PhieuTiepNhan reception, BanGiaoXe handover) {
        if (reception == null || reception.getXe() == null) {
            return;
        }
        Xe vehicle = reception.getXe();
        ChiNhanh branch = reception.getChiNhanh();
        LocalDate baseDate = (handover != null && handover.getThoiGianBanGiao() != null)
                ? handover.getThoiGianBanGiao().toLocalDate()
                : todayVn();
        Integer baseOdometer = resolveBaseOdometer(reception, vehicle);

        List<PhieuSuaChua> orders = repairOrderRepository.findAllByPhieuTiepNhanMaTiepNhan(reception.getMaTiepNhan())
                .stream()
                .filter(o -> !"HUY".equalsIgnoreCase(o.getTrangThai()))
                .toList();
        if (orders.isEmpty()) {
            return;
        }

        List<PhieuSuaChuaPhuTung> allParts = new ArrayList<>();
        List<PhieuSuaChuaDichVu> allServices = new ArrayList<>();
        for (PhieuSuaChua order : orders) {
            List<PhieuSuaChuaPhuTung> orderParts = repairPartRepository.findByPhieuSuaChuaMaPhieuSuaChua(order.getMaPhieuSuaChua());
            if (orderParts != null) {
                allParts.addAll(orderParts);
            }
            List<PhieuSuaChuaDichVu> orderServices = repairServiceRepository.findByPhieuSuaChuaMaPhieuSuaChua(order.getMaPhieuSuaChua());
            if (orderServices != null) {
                for (PhieuSuaChuaDichVu item : orderServices) {
                    if (!"HUY".equalsIgnoreCase(item.getTrangThai())) {
                        allServices.add(item);
                    }
                }
            }
        }

        Set<Integer> completedPartIds = allParts.stream()
                .map(PhieuSuaChuaPhuTung::getPhuTung)
                .filter(Objects::nonNull)
                .map(PhuTung::getMaPhuTung)
                .collect(Collectors.toSet());
        Set<Integer> completedServiceIds = allServices.stream()
                .map(PhieuSuaChuaDichVu::getDichVu)
                .filter(Objects::nonNull)
                .map(DichVu::getMaDichVu)
                .collect(Collectors.toSet());

        // 1. Đóng các nhắc cũ đang mở khớp phụ tùng hoặc dịch vụ vừa hoàn thành
        List<NhacBaoDuong> existingOpen = reminderRepository.findByXeMaXeAndTrangThaiIn(vehicle.getMaXe(), OPEN_STATUSES);
        for (NhacBaoDuong old : existingOpen) {
            boolean matchesPart = old.getPhuTung() != null && completedPartIds.contains(old.getPhuTung().getMaPhuTung());
            boolean matchesService = old.getDichVu() != null && completedServiceIds.contains(old.getDichVu().getMaDichVu());
            if (matchesPart || matchesService) {
                old.setTrangThai(STATUS_COMPLETED);
                reminderRepository.save(old);
            }
        }

        // 2. Ưu tiên 1: Tạo nhắc theo PhuTung thực tế đã lắp (nếu có chu kỳ)
        Set<Integer> servicesCoveredByPartReminder = new HashSet<>();
        Set<String> createdKeysInThisRun = new HashSet<>();

        for (PhieuSuaChuaPhuTung rp : allParts) {
            PhuTung part = rp.getPhuTung();
            PhieuSuaChua order = rp.getPhieuSuaChua();
            if (part == null || order == null) continue;

            int cycleDays = safeCycle(part.getChuKyBaoDuongNgay());
            int cycleKm = safeCycle(part.getChuKyBaoDuongKm());
            if (cycleDays == 0 && cycleKm == 0) continue;

            DichVu linkedService = (rp.getDichVuChiTiet() != null) ? rp.getDichVuChiTiet().getDichVu() : null;
            if (linkedService != null) {
                servicesCoveredByPartReminder.add(linkedService.getMaDichVu());
            }

            String dedupKey = "P:" + order.getMaPhieuSuaChua() + ":" + part.getMaPhuTung();
            if (!createdKeysInThisRun.add(dedupKey)) continue;
            if (reminderRepository.existsByPhieuSuaChuaMaPhieuSuaChuaAndPhuTungMaPhuTung(
                    order.getMaPhieuSuaChua(), part.getMaPhuTung())) {
                continue;
            }

            NhacBaoDuong reminder = new NhacBaoDuong();
            reminder.setXe(vehicle);
            reminder.setChiNhanh(branch);
            reminder.setPhieuSuaChua(order);
            reminder.setPhuTung(part);
            reminder.setDichVu(linkedService);
            reminder.setTenHangMuc(part.getTenPhuTung());
            reminder.setNgayDuKien(cycleDays > 0 ? baseDate.plusDays(cycleDays) : null);
            reminder.setKmDuKien(cycleKm > 0 && baseOdometer != null ? baseOdometer + cycleKm : null);
            reminder.setTrangThai(STATUS_PENDING);
            reminder.setDaGuiThongBao(false);
            reminder.setNgayTao(LocalDateTime.now());
            reminderRepository.save(reminder);
        }

        // 3. Ưu tiên 2: Tạo nhắc theo DichVu nếu dịch vụ không có phụ tùng đã sinh nhắc
        for (PhieuSuaChuaDichVu rs : allServices) {
            DichVu service = rs.getDichVu();
            PhieuSuaChua order = rs.getPhieuSuaChua();
            if (service == null || order == null) continue;
            if (servicesCoveredByPartReminder.contains(service.getMaDichVu())) continue;

            int cycleDays = safeCycle(service.getChuKyBaoDuongNgay());
            int cycleKm = safeCycle(service.getChuKyBaoDuongKm());
            if (cycleDays == 0 && cycleKm == 0) continue;

            String dedupKey = "S:" + order.getMaPhieuSuaChua() + ":" + service.getMaDichVu();
            if (!createdKeysInThisRun.add(dedupKey)) continue;
            if (reminderRepository.existsByPhieuSuaChuaMaPhieuSuaChuaAndDichVuMaDichVuAndPhuTungIsNull(
                    order.getMaPhieuSuaChua(), service.getMaDichVu())) {
                continue;
            }

            NhacBaoDuong reminder = new NhacBaoDuong();
            reminder.setXe(vehicle);
            reminder.setChiNhanh(branch);
            reminder.setPhieuSuaChua(order);
            reminder.setDichVu(service);
            reminder.setTenHangMuc(service.getTenDichVu());
            reminder.setNgayDuKien(cycleDays > 0 ? baseDate.plusDays(cycleDays) : null);
            reminder.setKmDuKien(cycleKm > 0 && baseOdometer != null ? baseOdometer + cycleKm : null);
            reminder.setTrangThai(STATUS_PENDING);
            reminder.setDaGuiThongBao(false);
            reminder.setNgayTao(LocalDateTime.now());
            reminderRepository.save(reminder);
        }
    }

    /**
     * Đồng bộ sang DA_DAT_LICH khi khách đặt lịch có cùng Xe và Dịch vụ đang chờ nhắc.
     */
    @Transactional
    public void onAppointmentCreated(DatLich appointment, Collection<DichVu> services) {
        if (appointment == null || appointment.getXe() == null || services == null || services.isEmpty()) {
            return;
        }
        Set<Integer> serviceIds = services.stream()
                .filter(Objects::nonNull)
                .map(DichVu::getMaDichVu)
                .collect(Collectors.toSet());
        if (serviceIds.isEmpty()) return;

        List<NhacBaoDuong> open = reminderRepository.findByXeMaXeAndTrangThaiIn(
                appointment.getXe().getMaXe(), BOOKABLE_OPEN_STATUSES);
        for (NhacBaoDuong r : open) {
            if (r.getDichVu() != null && serviceIds.contains(r.getDichVu().getMaDichVu())) {
                r.setTrangThai(STATUS_BOOKED);
                r.setDatLich(appointment);
                reminderRepository.save(r);
            }
        }
    }

    /**
     * Trả lại trạng thái nhắc nếu lịch hẹn liên kết bị hủy.
     */
    @Transactional
    public void onAppointmentCancelled(DatLich appointment) {
        if (appointment == null || appointment.getMaDatLich() == null) {
            return;
        }
        List<NhacBaoDuong> linked = reminderRepository.findByDatLichMaDatLich(appointment.getMaDatLich());
        for (NhacBaoDuong r : linked) {
            if (STATUS_BOOKED.equals(r.getTrangThai())) {
                r.setDatLich(null);
                r.setTrangThai(Boolean.TRUE.equals(r.getDaGuiThongBao()) ? STATUS_NOTIFIED : STATUS_PENDING);
                reminderRepository.save(r);
            }
        }
    }

    /**
     * Khi ODO của xe được cập nhật, kiểm tra ngay các nhắc đang CHO_NHAC chạm ngưỡng KmDuKien - leadKm.
     */
    @Transactional
    public int onVehicleOdometerUpdated(Xe vehicle) {
        if (vehicle == null || vehicle.getMaXe() == null || vehicle.getSoKmHienTai() == null) {
            return 0;
        }
        if (Boolean.FALSE.equals(vehicle.getTrangThai())) {
            return 0;
        }
        int currentKm = vehicle.getSoKmHienTai();
        List<NhacBaoDuong> pending = reminderRepository.findByXeMaXeAndTrangThaiIn(
                vehicle.getMaXe(), List.of(STATUS_PENDING));
        List<NhacBaoDuong> dueByKm = pending.stream()
                .filter(r -> !Boolean.TRUE.equals(r.getDaGuiThongBao()))
                .filter(r -> r.getKmDuKien() != null && currentKm >= (r.getKmDuKien() - leadKm))
                .toList();
        if (dueByKm.isEmpty()) {
            return 0;
        }
        return sendGroupedVehicleReminder(vehicle, dueByKm) ? dueByKm.size() : 0;
    }

    /**
     * Hủy các nhắc đang mở nếu xe ngưng hoạt động.
     */
    @Transactional
    public void onVehicleDeactivated(Integer vehicleId) {
        if (vehicleId == null) return;
        List<NhacBaoDuong> open = reminderRepository.findByXeMaXeAndTrangThaiIn(vehicleId, OPEN_STATUSES);
        for (NhacBaoDuong r : open) {
            r.setTrangThai(STATUS_CANCELLED);
            reminderRepository.save(r);
        }
    }

    /**
     * Quét định kỳ (scheduler hoặc kích hoạt thủ công từ Web):
     * 1) Chuyển các nhắc DA_NHAC quá hạn > overdueDays sang QUA_HAN.
     * 2) Gom các nhắc CHO_NHAC sắp đến hạn theo MaXe và gửi 1 thông báo FCM + ThongBao duy nhất mỗi xe.
     */
    @Transactional
    public MaintenanceReminderScanResponse scanAndNotifyDueReminders(Integer requestedBranchId) {
        LocalDate today = todayVn();
        LocalDate leadCutoff = today.plusDays(leadDays);
        LocalDate overdueCutoff = today.minusDays(overdueDays);

        List<NhacBaoDuong> candidates = reminderRepository.findByTrangThaiIn(List.of(STATUS_PENDING, STATUS_NOTIFIED));
        if (requestedBranchId != null) {
            candidates = candidates.stream()
                    .filter(r -> r.getChiNhanh() != null && requestedBranchId.equals(r.getChiNhanh().getMaChiNhanh()))
                    .toList();
        }

        int transitionedOverdue = 0;
        Map<Integer, List<NhacBaoDuong>> dueByVehicle = new LinkedHashMap<>();

        for (NhacBaoDuong r : candidates) {
            Xe vehicle = r.getXe();
            if (vehicle == null || Boolean.FALSE.equals(vehicle.getTrangThai())) {
                continue;
            }
            if (STATUS_NOTIFIED.equals(r.getTrangThai())) {
                if (r.getNgayDuKien() != null && r.getNgayDuKien().isBefore(overdueCutoff)) {
                    r.setTrangThai(STATUS_OVERDUE);
                    reminderRepository.save(r);
                    transitionedOverdue++;
                }
                continue;
            }
            if (STATUS_PENDING.equals(r.getTrangThai()) && !Boolean.TRUE.equals(r.getDaGuiThongBao())) {
                boolean dueByDate = r.getNgayDuKien() != null && !r.getNgayDuKien().isAfter(leadCutoff);
                boolean dueByKm = r.getKmDuKien() != null
                        && vehicle.getSoKmHienTai() != null
                        && vehicle.getSoKmHienTai() >= (r.getKmDuKien() - leadKm);
                if (dueByDate || dueByKm) {
                    dueByVehicle.computeIfAbsent(vehicle.getMaXe(), k -> new ArrayList<>()).add(r);
                }
            }
        }

        int notificationsSent = 0;
        int remindersNotified = 0;
        for (List<NhacBaoDuong> group : dueByVehicle.values()) {
            Xe vehicle = group.get(0).getXe();
            if (sendGroupedVehicleReminder(vehicle, group)) {
                notificationsSent++;
                remindersNotified += group.size();
            }
        }

        return new MaintenanceReminderScanResponse(notificationsSent, remindersNotified, transitionedOverdue);
    }

    /**
     * Quét thủ công qua API (kiểm tra quyền chi nhánh cho MANAGER/FRONT_DESK).
     */
    @Transactional
    public MaintenanceReminderScanResponse scanAndNotifyAuthorized(Integer branchId) {
        Authentication auth = requireAuthenticated();
        Integer effectiveBranch = resolveEffectiveStaffBranch(auth, branchId);
        return scanAndNotifyDueReminders(effectiveBranch);
    }

    /**
     * Gửi nhắc thủ công 1 mục bảo dưỡng (CSKH trên Web).
     */
    @Transactional
    public MaintenanceReminderResponse notifySingleReminder(Integer reminderId) {
        Authentication auth = requireAuthenticated();
        NhacBaoDuong reminder = reminderRepository.findById(reminderId)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lịch nhắc bảo dưỡng #" + reminderId));
        authorizeStaffOnReminder(auth, reminder);

        if (STATUS_COMPLETED.equals(reminder.getTrangThai()) || STATUS_CANCELLED.equals(reminder.getTrangThai())) {
            throw new BadRequestException("Không thể gửi nhắc cho lịch bảo dưỡng đã hoàn tất hoặc đã hủy");
        }
        Xe vehicle = reminder.getXe();
        if (vehicle == null || Boolean.FALSE.equals(vehicle.getTrangThai())) {
            throw new BadRequestException("Xe không còn hoạt động");
        }
        boolean sent = sendGroupedVehicleReminder(vehicle, List.of(reminder));
        if (!sent) {
            throw new BadRequestException("Không thể gửi thông báo do tài khoản khách hàng không hoạt động");
        }
        return toResponse(reminder, todayVn());
    }

    /**
     * Bỏ qua / Hủy 1 lịch nhắc (Khách cho xe mình, hoặc Nhân sự chi nhánh).
     */
    @Transactional
    public MaintenanceReminderResponse dismissReminder(Integer reminderId) {
        Authentication auth = requireAuthenticated();
        NhacBaoDuong reminder = reminderRepository.findById(reminderId)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lịch nhắc bảo dưỡng #" + reminderId));

        if (isCustomerOnly(auth)) {
            Integer customerId = resolveCurrentCustomerId(auth);
            if (reminder.getXe() == null || reminder.getXe().getKhachHang() == null
                    || !customerId.equals(reminder.getXe().getKhachHang().getMaKhachHang())) {
                throw new AccessDeniedException("Bạn không có quyền thao tác lịch nhắc của xe khác");
            }
        } else {
            authorizeStaffOnReminder(auth, reminder);
        }

        if (STATUS_COMPLETED.equals(reminder.getTrangThai())) {
            throw new BadRequestException("Lịch nhắc đã hoàn tất, không thể hủy");
        }
        reminder.setTrangThai(STATUS_CANCELLED);
        reminder.setDatLich(null);
        NhacBaoDuong saved = reminderRepository.save(reminder);
        return toResponse(saved, todayVn());
    }

    /**
     * Danh sách lịch nhắc theo vai trò (Khách chỉ xem xe mình; Staff xem theo chi nhánh).
     */
    @Transactional(readOnly = true)
    public List<MaintenanceReminderResponse> getReminders(
            Integer vehicleId, String status, Integer branchId, Integer dueWithinDays) {
        Authentication auth = requireAuthenticated();
        LocalDate today = todayVn();
        List<NhacBaoDuong> rows = loadAuthorizedReminders(auth, branchId);

        return rows.stream()
                .filter(r -> vehicleId == null || (r.getXe() != null && vehicleId.equals(r.getXe().getMaXe())))
                .filter(r -> status == null || status.isBlank() || status.equalsIgnoreCase(r.getTrangThai()))
                .filter(r -> {
                    if (dueWithinDays == null) return true;
                    if (!OPEN_STATUSES.contains(r.getTrangThai())) return false;
                    boolean byDate = r.getNgayDuKien() != null && !r.getNgayDuKien().isAfter(today.plusDays(dueWithinDays));
                    boolean byKm = r.getKmDuKien() != null && r.getXe() != null
                            && r.getXe().getSoKmHienTai() != null
                            && r.getXe().getSoKmHienTai() >= (r.getKmDuKien() - leadKm);
                    return byDate || byKm;
                })
                .map(r -> toResponse(r, today))
                .toList();
    }

    /**
     * Số liệu KPI tổng hợp cho trang Web Nhắc bảo dưỡng.
     */
    @Transactional(readOnly = true)
    public MaintenanceReminderSummaryResponse getSummary(Integer branchId) {
        Authentication auth = requireAuthenticated();
        if (isCustomerOnly(auth)) {
            throw new AccessDeniedException("Khách hàng không có quyền xem thống kê quản trị");
        }
        LocalDate today = todayVn();
        List<MaintenanceReminderResponse> items = loadAuthorizedReminders(auth, branchId).stream()
                .map(r -> toResponse(r, today))
                .toList();

        long choNhac = items.stream().filter(i -> STATUS_PENDING.equals(i.trangThai())).count();
        long sapDenHan = items.stream().filter(i -> Boolean.TRUE.equals(i.sapDenHan()) && !Boolean.TRUE.equals(i.quaHan())).count();
        long daNhac = items.stream().filter(i -> STATUS_NOTIFIED.equals(i.trangThai())).count();
        long quaHan = items.stream().filter(i -> STATUS_OVERDUE.equals(i.trangThai()) || Boolean.TRUE.equals(i.quaHan())).count();
        long daDatLich = items.stream().filter(i -> STATUS_BOOKED.equals(i.trangThai())).count();
        long hoanTat = items.stream().filter(i -> STATUS_COMPLETED.equals(i.trangThai())).count();

        return new MaintenanceReminderSummaryResponse(
                items.size(), choNhac, sapDenHan, daNhac, quaHan, daDatLich, hoanTat
        );
    }

    // ==================== PRIVATE HELPERS ====================

    private boolean sendGroupedVehicleReminder(Xe vehicle, List<NhacBaoDuong> group) {
        NguoiDung customerUser = (vehicle.getKhachHang() != null) ? vehicle.getKhachHang().getNguoiDung() : null;
        if (customerUser == null || Boolean.FALSE.equals(customerUser.getTrangThai())) {
            return false;
        }

        String itemNames = group.stream()
                .map(this::resolveItemLabel)
                .distinct()
                .limit(4)
                .collect(Collectors.joining(", "));
        if (group.size() > 4) {
            itemNames += " và " + (group.size() - 4) + " hạng mục khác";
        }

        LocalDate earliestDate = group.stream()
                .map(NhacBaoDuong::getNgayDuKien)
                .filter(Objects::nonNull)
                .min(LocalDate::compareTo)
                .orElse(null);
        Integer earliestKm = group.stream()
                .map(NhacBaoDuong::getKmDuKien)
                .filter(Objects::nonNull)
                .min(Integer::compareTo)
                .orElse(null);

        StringBuilder content = new StringBuilder();
        content.append("Xe ").append(vehicle.getBienSo())
                .append(" sắp đến hạn bảo dưỡng: ").append(itemNames).append(".");
        if (earliestDate != null || earliestKm != null) {
            content.append(" Mốc dự kiến: ");
            if (earliestDate != null) {
                content.append("ngày ").append(DATE_FMT.format(earliestDate));
            }
            if (earliestDate != null && earliestKm != null) {
                content.append(" hoặc ");
            }
            if (earliestKm != null) {
                content.append(String.format("%,d km", earliestKm));
            }
            content.append(".");
        }
        content.append(" Mở ứng dụng để đặt lịch ngay.");

        notificationService.sendNotification(
                customerUser,
                "Nhắc lịch bảo dưỡng xe " + vehicle.getBienSo(),
                content.toString(),
                "MAINTENANCE_REMINDER",
                vehicle.getMaXe()
        );

        LocalDateTime now = LocalDateTime.now();
        for (NhacBaoDuong r : group) {
            r.setDaGuiThongBao(true);
            r.setNgayGuiThongBao(now);
            if (STATUS_PENDING.equals(r.getTrangThai())) {
                r.setTrangThai(STATUS_NOTIFIED);
            }
            reminderRepository.save(r);
        }
        return true;
    }

    private List<NhacBaoDuong> loadAuthorizedReminders(Authentication auth, Integer requestedBranchId) {
        if (isCustomerOnly(auth)) {
            Integer customerId = resolveCurrentCustomerId(auth);
            return reminderRepository.findByXeKhachHangMaKhachHangOrderByNgayDuKienAscMaNhacDesc(customerId);
        }
        Integer effectiveBranch = resolveEffectiveStaffBranch(auth, requestedBranchId);
        if (effectiveBranch != null) {
            return reminderRepository.findByChiNhanhMaChiNhanhOrderByNgayDuKienAscMaNhacDesc(effectiveBranch);
        }
        return reminderRepository.findAllByOrderByNgayDuKienAscMaNhacDesc();
    }

    private Integer resolveEffectiveStaffBranch(Authentication auth, Integer requestedBranchId) {
        if (hasRole(auth, "ROLE_ADMIN")) {
            return requestedBranchId;
        }
        Integer staffBranch = branchAuthorizationService.resolveUserBranchId(auth)
                .orElseThrow(() -> new AccessDeniedException("Tài khoản chưa được gán chi nhánh"));
        if (requestedBranchId != null && !staffBranch.equals(requestedBranchId)) {
            throw new AccessDeniedException("Bạn không có quyền truy cập lịch nhắc của chi nhánh khác");
        }
        return staffBranch;
    }

    private void authorizeStaffOnReminder(Authentication auth, NhacBaoDuong reminder) {
        if (hasRole(auth, "ROLE_ADMIN")) return;
        if (reminder.getChiNhanh() == null
                || !branchAuthorizationService.isAllowedBranch(reminder.getChiNhanh().getMaChiNhanh())) {
            throw new AccessDeniedException("Bạn không có quyền thao tác lịch nhắc của chi nhánh khác");
        }
    }

    private MaintenanceReminderResponse toResponse(NhacBaoDuong r, LocalDate today) {
        Xe xe = r.getXe();
        KhachHang kh = xe != null ? xe.getKhachHang() : null;
        NguoiDung nd = kh != null ? kh.getNguoiDung() : null;
        ChiNhanh cn = r.getChiNhanh();
        DichVu dv = r.getDichVu();
        PhuTung pt = r.getPhuTung();

        String vehicleName = "";
        if (xe != null) {
            String brand = xe.getTenHangXe();
            String model = xe.getTenModel();
            vehicleName = ((brand != null ? brand : "") + " " + (model != null ? model : "")).trim();
        }

        Long daysRemaining = r.getNgayDuKien() != null ? ChronoUnit.DAYS.between(today, r.getNgayDuKien()) : null;
        Integer currentKm = xe != null ? xe.getSoKmHienTai() : null;
        Integer kmRemaining = (r.getKmDuKien() != null && currentKm != null) ? (r.getKmDuKien() - currentKm) : null;

        boolean open = OPEN_STATUSES.contains(r.getTrangThai());
        boolean overdue = open && (STATUS_OVERDUE.equals(r.getTrangThai())
                || (daysRemaining != null && daysRemaining < 0)
                || (kmRemaining != null && kmRemaining <= 0));
        boolean dueSoon = open && (overdue
                || (daysRemaining != null && daysRemaining <= leadDays)
                || (kmRemaining != null && kmRemaining <= leadKm));

        return new MaintenanceReminderResponse(
                r.getMaNhac(),
                xe != null ? xe.getMaXe() : null,
                xe != null ? xe.getBienSo() : null,
                vehicleName,
                currentKm,
                kh != null ? kh.getMaKhachHang() : null,
                nd != null ? nd.getHoTen() : null,
                nd != null ? nd.getSoDienThoai() : null,
                cn != null ? cn.getMaChiNhanh() : null,
                cn != null ? cn.getTenChiNhanh() : null,
                dv != null ? dv.getMaDichVu() : null,
                dv != null ? dv.getTenDichVu() : null,
                pt != null ? pt.getMaPhuTung() : null,
                pt != null ? pt.getTenPhuTung() : null,
                r.getPhieuSuaChua() != null ? r.getPhieuSuaChua().getMaPhieuSuaChua() : null,
                r.getDatLich() != null ? r.getDatLich().getMaDatLich() : null,
                resolveItemLabel(r),
                pt != null ? "PHU_TUNG" : "DICH_VU",
                r.getNgayDuKien(),
                r.getKmDuKien(),
                r.getTrangThai(),
                Boolean.TRUE.equals(r.getDaGuiThongBao()),
                dueSoon,
                overdue,
                daysRemaining,
                kmRemaining,
                r.getNgayTao(),
                r.getNgayGuiThongBao()
        );
    }

    private String resolveItemLabel(NhacBaoDuong r) {
        if (r.getTenHangMuc() != null && !r.getTenHangMuc().isBlank()) return r.getTenHangMuc();
        if (r.getPhuTung() != null && r.getPhuTung().getTenPhuTung() != null) return r.getPhuTung().getTenPhuTung();
        if (r.getDichVu() != null && r.getDichVu().getTenDichVu() != null) return r.getDichVu().getTenDichVu();
        return "Bảo dưỡng định kỳ";
    }

    private Integer resolveBaseOdometer(PhieuTiepNhan reception, Xe vehicle) {
        Integer rKm = reception.getSoKm();
        Integer vKm = vehicle.getSoKmHienTai();
        if (rKm != null && rKm > 0 && vKm != null && vKm > 0) return Math.max(rKm, vKm);
        if (rKm != null && rKm > 0) return rKm;
        if (vKm != null && vKm > 0) return vKm;
        return null;
    }

    private int safeCycle(Integer value) {
        return (value != null && value > 0) ? value : 0;
    }

    private LocalDate todayVn() {
        return LocalDate.now(VN_ZONE);
    }

    private Authentication requireAuthenticated() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated()) {
            throw new AccessDeniedException("Chưa xác thực người dùng");
        }
        return auth;
    }

    private boolean hasRole(Authentication auth, String role) {
        return auth.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .anyMatch(role::equals);
    }

    private boolean isCustomerOnly(Authentication auth) {
        return hasRole(auth, "ROLE_CUSTOMER")
                && !hasRole(auth, "ROLE_ADMIN")
                && !hasRole(auth, "ROLE_MANAGER")
                && !hasRole(auth, "ROLE_FRONT_DESK");
    }

    private Integer resolveCurrentCustomerId(Authentication auth) {
        NguoiDung user = userRepository.findByTenDangNhapOrEmail(auth.getName(), auth.getName())
                .filter(u -> !Boolean.FALSE.equals(u.getTrangThai()))
                .orElseThrow(() -> new AccessDeniedException("Tài khoản không hoạt động"));
        return customerRepository.findByNguoiDungMaNguoiDung(user.getMaNguoiDung())
                .map(KhachHang::getMaKhachHang)
                .orElseThrow(() -> new AccessDeniedException("Không tìm thấy hồ sơ khách hàng"));
    }
}
