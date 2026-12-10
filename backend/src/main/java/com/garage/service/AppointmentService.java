package com.garage.service;

import com.garage.dto.AppointmentResponse;
import com.garage.dto.AppointmentServiceItemResponse;
import com.garage.dto.CreateAppointmentRequest;
import com.garage.dto.RealtimeEvent;
import com.garage.dto.ServicePartResponse;
import com.garage.entity.ChiNhanh;
import com.garage.entity.DatLich;
import com.garage.entity.DatLichDichVu;
import com.garage.entity.DichVu;
import com.garage.entity.DichVuPhuTung;
import com.garage.entity.KhachHang;
import com.garage.entity.NguoiDung;
import com.garage.entity.NhanVien;
import com.garage.entity.PhieuSuaChua;
import com.garage.entity.PhuTung;
import com.garage.entity.Xe;
import com.garage.exception.BadRequestException;
import com.garage.exception.DuplicateResourceException;
import com.garage.exception.ResourceNotFoundException;
import com.garage.repository.ChiNhanhRepository;
import com.garage.repository.DatLichDichVuRepository;
import com.garage.repository.DatLichRepository;
import com.garage.repository.DichVuPhuTungRepository;
import com.garage.repository.DichVuRepository;
import com.garage.repository.HoaDonRepository;
import com.garage.repository.KhachHangRepository;
import com.garage.repository.NguoiDungRepository;
import com.garage.repository.NhanVienRepository;
import com.garage.repository.PhieuSuaChuaRepository;
import com.garage.repository.PhieuTiepNhanRepository;
import com.garage.repository.XeRepository;
import com.garage.security.BranchAuthorizationService;
import com.garage.security.CustomUserDetails;
import com.garage.websocket.WebSocketEventPublisher;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.List;
import java.util.stream.Collectors;

@Service
public class AppointmentService {

    private final DatLichRepository datLichRepository;
    private final DatLichDichVuRepository datLichDichVuRepository;
    private final DichVuRepository dichVuRepository;
    private final DichVuPhuTungRepository dichVuPhuTungRepository;
    private final KhachHangRepository khachHangRepository;
    private final XeRepository xeRepository;
    private final ChiNhanhRepository chiNhanhRepository;
    private final NguoiDungRepository nguoiDungRepository;
    private final NhanVienRepository nhanVienRepository;
    private final BranchAuthorizationService branchAuthorizationService;
    private final WebSocketEventPublisher webSocketEventPublisher;
    private final CustomerProgressNotifier customerProgressNotifier;
    private MaintenanceReminderService maintenanceReminderService;
    private PhieuTiepNhanRepository phieuTiepNhanRepository;
    private PhieuSuaChuaRepository phieuSuaChuaRepository;
    private HoaDonRepository hoaDonRepository;

    public AppointmentService(DatLichRepository datLichRepository,
                              DatLichDichVuRepository datLichDichVuRepository,
                              DichVuRepository dichVuRepository,
                              DichVuPhuTungRepository dichVuPhuTungRepository,
                              KhachHangRepository khachHangRepository,
                              XeRepository xeRepository,
                              ChiNhanhRepository chiNhanhRepository,
                              NguoiDungRepository nguoiDungRepository,
                              NhanVienRepository nhanVienRepository,
                              BranchAuthorizationService branchAuthorizationService,
                              WebSocketEventPublisher webSocketEventPublisher,
                              CustomerProgressNotifier customerProgressNotifier) {
        this.datLichRepository = datLichRepository;
        this.datLichDichVuRepository = datLichDichVuRepository;
        this.dichVuRepository = dichVuRepository;
        this.dichVuPhuTungRepository = dichVuPhuTungRepository;
        this.khachHangRepository = khachHangRepository;
        this.xeRepository = xeRepository;
        this.chiNhanhRepository = chiNhanhRepository;
        this.nguoiDungRepository = nguoiDungRepository;
        this.nhanVienRepository = nhanVienRepository;
        this.branchAuthorizationService = branchAuthorizationService;
        this.webSocketEventPublisher = webSocketEventPublisher;
        this.customerProgressNotifier = customerProgressNotifier;
    }

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    public void setMaintenanceReminderService(MaintenanceReminderService maintenanceReminderService) {
        this.maintenanceReminderService = maintenanceReminderService;
    }

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    public void setPhieuTiepNhanRepository(PhieuTiepNhanRepository phieuTiepNhanRepository) {
        this.phieuTiepNhanRepository = phieuTiepNhanRepository;
    }

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    public void setPhieuSuaChuaRepository(PhieuSuaChuaRepository phieuSuaChuaRepository) {
        this.phieuSuaChuaRepository = phieuSuaChuaRepository;
    }

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    public void setHoaDonRepository(HoaDonRepository hoaDonRepository) {
        this.hoaDonRepository = hoaDonRepository;
    }

    /**
     * Lấy danh sách lịch hẹn dựa trên phân quyền:
     * - SYSTEM_ADMIN: Toàn bộ hệ thống
     * - BRANCH_MANAGER / RECEPTIONIST: Chỉ lịch hẹn thuộc chi nhánh của mình
     * - CUSTOMER: Chỉ lịch hẹn của chính mình
     */
    @Transactional(readOnly = true)
    public List<AppointmentResponse> getAppointments() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();

        if (isSystemAdmin(auth)) {
            return datLichRepository.findAll().stream()
                    .map(this::mapToAppointmentResponse)
                    .collect(Collectors.toList());
        }

        if (isBranchStaff(auth)) {
            Integer branchId = branchAuthorizationService.resolveUserBranchId(auth)
                    .orElseThrow(() -> new AccessDeniedException("Forbidden: Nhân viên chưa được phân công chi nhánh"));
            return datLichRepository.findByChiNhanhMaChiNhanh(branchId).stream()
                    .map(this::mapToAppointmentResponse)
                    .collect(Collectors.toList());
        }

        if (isCustomer(auth)) {
            KhachHang customer = getAuthenticatedCustomer(auth);
            return datLichRepository.findByKhachHangMaKhachHang(customer.getMaKhachHang()).stream()
                    .map(this::mapToAppointmentResponse)
                    .collect(Collectors.toList());
        }

        throw new AccessDeniedException("Forbidden: Bạn không có quyền truy cập danh sách lịch hẹn");
    }

    /**
     * Lấy chi tiết lịch hẹn theo ID kèm theo kiểm tra quyền truy cập:
     * - SYSTEM_ADMIN: Được xem bất kỳ
     * - BRANCH_MANAGER / RECEPTIONIST: Chỉ được xem nếu thuộc chi nhánh mình
     * - CUSTOMER: Chỉ được xem nếu là lịch hẹn của mình
     */
    @Transactional(readOnly = true)
    public AppointmentResponse getAppointmentById(Integer id) {
        DatLich datLich = datLichRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lịch hẹn với ID: " + id));

        validateViewPermission(datLich);
        return mapToAppointmentResponse(datLich);
    }

    /**
     * Tạo lịch hẹn mới:
     * - CUSTOMER: Khách hàng được trích xuất từ JWT SecurityContext, chỉ được đặt lịch cho xe của mình
     * - SYSTEM_ADMIN: Có thể chỉ định maKhachHang
     * - Kiểm tra thời gian hẹn (không ở quá khứ)
     * - Kiểm tra xung đột lịch hẹn (trùng xe và thời điểm)
     */
    @Transactional
    public AppointmentResponse createAppointment(CreateAppointmentRequest request) {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();

        KhachHang customer;
        if (isSystemAdmin(auth)) {
            if (request.getMaKhachHang() == null) {
                throw new BadRequestException("ADMIN phải cung cấp maKhachHang khi tạo lịch hẹn");
            }
            customer = khachHangRepository.findById(request.getMaKhachHang())
                    .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy khách hàng với ID: " + request.getMaKhachHang()));
        } else if (isCustomer(auth)) {
            customer = getAuthenticatedCustomer(auth);
        } else {
            throw new AccessDeniedException("Forbidden: Chỉ khách hàng hoặc admin mới có thể tạo lịch hẹn");
        }

        // 1. Kiểm tra Xe & Quyền sở hữu xe
        Xe xe = xeRepository.findById(request.getMaXe())
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy xe với ID: " + request.getMaXe()));

        if (!xe.getKhachHang().getMaKhachHang().equals(customer.getMaKhachHang())) {
            throw new AccessDeniedException("Forbidden: Bạn chỉ có thể tạo lịch hẹn cho xe thuộc sở hữu của mình");
        }

        // 2. Kiểm tra Chi nhánh
        ChiNhanh chiNhanh = chiNhanhRepository.findById(request.getMaChiNhanh())
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy chi nhánh với ID: " + request.getMaChiNhanh()));

        if (Boolean.FALSE.equals(chiNhanh.getTrangThai())) {
            throw new BadRequestException("Chi nhánh hiện đang tạm ngưng hoạt động");
        }

        // 3. Kiểm tra Thời gian
        if (request.getThoiGianHen() == null || request.getThoiGianHen().isBefore(LocalDateTime.now())) {
            throw new BadRequestException("Thời gian hẹn phải ở tương lai");
        }

        // 4. Kiểm tra Xung đột lịch hẹn cho xe
        boolean hasConflict = datLichRepository.existsByXeMaXeAndThoiGianHenAndTrangThaiNotIn(
                xe.getMaXe(),
                request.getThoiGianHen(),
                List.of("HUY", "HOAN_TAT", "KHONG_DEN")
        );
        if (hasConflict) {
            throw new DuplicateResourceException("Xe '" + xe.getBienSo() + "' đã có lịch hẹn vào thời điểm: " + request.getThoiGianHen());
        }

        DatLich datLich = new DatLich();
        datLich.setKhachHang(customer);
        datLich.setXe(xe);
        datLich.setChiNhanh(chiNhanh);
        datLich.setThoiGianHen(request.getThoiGianHen());
        datLich.setTrangThai("CHO_XAC_NHAN");
        datLich.setGhiChu(request.getGhiChu());

        DatLich saved = datLichRepository.save(datLich);

        // 5. Lưu danh sách dịch vụ đã chọn nếu có
        List<DichVu> selectedServices = new java.util.ArrayList<>();
        if (request.getMaDichVuList() != null && !request.getMaDichVuList().isEmpty()) {
            List<Integer> distinctServiceIds = request.getMaDichVuList().stream()
                    .filter(java.util.Objects::nonNull)
                    .distinct()
                    .collect(Collectors.toList());

            for (Integer maDichVu : distinctServiceIds) {
                DichVu dichVu = dichVuRepository.findById(maDichVu)
                        .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy dịch vụ với ID: " + maDichVu));

                if (Boolean.FALSE.equals(dichVu.getTrangThai()) ||
                        (dichVu.getLoaiDichVu() != null && Boolean.FALSE.equals(dichVu.getLoaiDichVu().getTrangThai()))) {
                    throw new BadRequestException("Dịch vụ '" + dichVu.getTenDichVu() + "' hiện đang tạm ngưng hoặc thuộc loại dịch vụ không còn được hỗ trợ");
                }

                DatLichDichVu datLichDichVu = new DatLichDichVu(saved, dichVu);
                datLichDichVuRepository.save(datLichDichVu);
                selectedServices.add(dichVu);
            }
        }
        if (maintenanceReminderService != null && !selectedServices.isEmpty()) {
            maintenanceReminderService.onAppointmentCreated(saved, selectedServices);
        }

        AppointmentResponse response = mapToAppointmentResponse(saved);
        publishAppointmentEvent("APPOINTMENT_CREATED", response, "Có lịch hẹn mới #" + response.getMaDatLich());
        return response;
    }

    /**
     * Hủy lịch hẹn:
     * - CUSTOMER: Chỉ hủy được lịch hẹn của mình
     * - BRANCH_MANAGER / RECEPTIONIST: Chỉ hủy được lịch hẹn chi nhánh mình
     * - SYSTEM_ADMIN: Toàn quyền
     * - Trạng thái hợp lệ để hủy: CHO_XAC_NHAN, DA_XAC_NHAN
     */
    @Transactional
    public AppointmentResponse cancelAppointment(Integer id) {
        DatLich datLich = datLichRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lịch hẹn với ID: " + id));

        validateCancelPermission(datLich);

        String currentStatus = datLich.getTrangThai();
        if ("HUY".equalsIgnoreCase(currentStatus)) {
            throw new BadRequestException("Lịch hẹn này đã được hủy trước đó");
        }
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        boolean isStaff = auth != null && auth.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .anyMatch(r -> r.equals("ROLE_ADMIN") || r.equals("ROLE_MANAGER") || r.equals("ROLE_FRONT_DESK"));

        if ("DA_TIEP_NHAN".equalsIgnoreCase(currentStatus) && isStaff) {
            if (phieuTiepNhanRepository != null) {
                phieuTiepNhanRepository.findByDatLichMaDatLich(id).ifPresent(slip -> {
                    String slipStatus = slip.getTrangThai();
                    if ("DA_BAN_GIAO".equalsIgnoreCase(slipStatus) || "HOAN_TAT".equalsIgnoreCase(slipStatus)) {
                        throw new BadRequestException("Không thể hủy lịch hẹn đã hoàn tất hoặc đã bàn giao xe");
                    }
                    if (phieuSuaChuaRepository != null) {
                        List<PhieuSuaChua> orders = phieuSuaChuaRepository.findAllByPhieuTiepNhanMaTiepNhan(slip.getMaTiepNhan());
                        if (orders != null) {
                            boolean hasActiveOrder = orders.stream()
                                    .anyMatch(o -> !"HUY".equalsIgnoreCase(o.getTrangThai()));
                            if (hasActiveOrder) {
                                throw new BadRequestException("Không thể hủy lịch hẹn đang có lệnh sửa chữa hoạt động. Vui lòng hủy lệnh sửa chữa trước");
                            }
                            if (hoaDonRepository != null) {
                                boolean hasInvoice = orders.stream()
                                        .anyMatch(o -> hoaDonRepository.existsByPhieuSuaChuaMaPhieuSuaChua(o.getMaPhieuSuaChua()));
                                if (hasInvoice) {
                                    throw new BadRequestException("Không thể hủy lịch hẹn đã xuất hóa đơn");
                                }
                            }
                        }
                    }
                    if (!"HUY".equalsIgnoreCase(slipStatus)) {
                        slip.setTrangThai("HUY");
                        phieuTiepNhanRepository.save(slip);
                    }
                });
            }
        } else if (!"CHO_XAC_NHAN".equalsIgnoreCase(currentStatus) && !"DA_XAC_NHAN".equalsIgnoreCase(currentStatus)) {
            throw new BadRequestException("Không thể hủy lịch hẹn đang ở trạng thái: " + currentStatus);
        }

        datLich.setTrangThai("HUY");
        DatLich updated = datLichRepository.save(datLich);
        if (maintenanceReminderService != null) {
            maintenanceReminderService.onAppointmentCancelled(updated);
        }
        customerProgressNotifier.appointmentChanged(updated, currentStatus);
        AppointmentResponse response = mapToAppointmentResponse(updated);
        publishAppointmentEvent("APPOINTMENT_CANCELLED", response, "Lịch hẹn #" + response.getMaDatLich() + " đã được hủy");
        return response;
    }

    /**
     * Xác nhận lịch hẹn:
     * - SYSTEM_ADMIN / BRANCH_MANAGER / RECEPTIONIST
     * - Chuyển trạng thái từ CHO_XAC_NHAN -> DA_XAC_NHAN
     */
    @Transactional
    public AppointmentResponse confirmAppointment(Integer id) {
        DatLich datLich = datLichRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lịch hẹn với ID: " + id));

        validateStaffActionPermission(datLich);

        String currentStatus = datLich.getTrangThai();
        if ("HUY".equalsIgnoreCase(currentStatus)) {
            throw new BadRequestException("Không thể xác nhận lịch hẹn đã bị hủy");
        }
        if ("DA_TIEP_NHAN".equalsIgnoreCase(currentStatus) || "HOAN_TAT".equalsIgnoreCase(currentStatus)) {
            throw new BadRequestException("Lịch hẹn này đã được tiếp nhận / hoàn tất trước đó");
        }

        datLich.setTrangThai("DA_XAC_NHAN");

        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth != null && auth.isAuthenticated()) {
            try {
                NguoiDung user = getAuthenticatedUser(auth);
                NhanVien staff = nhanVienRepository.findByNguoiDungMaNguoiDung(user.getMaNguoiDung()).orElse(null);
                if (staff != null) {
                    datLich.setNhanVienXacNhan(staff);
                }
            } catch (Exception ignored) {
                // Fallback nếu tài khoản không liên kết với bản ghi NhanVien
            }
        }

        DatLich updated = datLichRepository.save(datLich);
        AppointmentResponse response = mapToAppointmentResponse(updated);
        publishAppointmentEvent("APPOINTMENT_CONFIRMED", response, "Lịch hẹn #" + response.getMaDatLich() + " đã được xác nhận");
        customerProgressNotifier.appointmentChanged(updated, currentStatus);
        return response;
    }

    /**
     * Tiếp nhận xe từ lịch hẹn:
     * - SYSTEM_ADMIN / BRANCH_MANAGER / RECEPTIONIST
     * - Chuyển trạng thái sang DA_TIEP_NHAN
     */
    @Transactional
    public AppointmentResponse receiveAppointment(Integer id) {
        DatLich datLich = datLichRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lịch hẹn với ID: " + id));

        validateStaffActionPermission(datLich);

        String currentStatus = datLich.getTrangThai();
        if ("HUY".equalsIgnoreCase(currentStatus)) {
            throw new BadRequestException("Không thể tiếp nhận lịch hẹn đã bị hủy");
        }
        if ("HOAN_TAT".equalsIgnoreCase(currentStatus)) {
            throw new BadRequestException("Lịch hẹn này đã hoàn tất");
        }

        datLich.setTrangThai("DA_TIEP_NHAN");
        DatLich updated = datLichRepository.save(datLich);
        AppointmentResponse response = mapToAppointmentResponse(updated);
        publishAppointmentEvent("APPOINTMENT_RECEIVED", response, "Lịch hẹn #" + response.getMaDatLich() + " đã được tiếp nhận");
        customerProgressNotifier.appointmentChanged(updated, currentStatus);
        return response;
    }

    /**
     * Cập nhật trạng thái lịch hẹn:
     * - SYSTEM_ADMIN / BRANCH_MANAGER / RECEPTIONIST
     */
    @Transactional
    public AppointmentResponse updateStatus(Integer id, com.garage.dto.UpdateAppointmentStatusRequest request) {
        DatLich datLich = datLichRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lịch hẹn với ID: " + id));

        validateStaffActionPermission(datLich);

        String newStatus = request.getTrangThai();
        if (newStatus == null || newStatus.trim().isEmpty()) {
            throw new BadRequestException("Trạng thái mới không được để trống");
        }

        String previousStatus = datLich.getTrangThai();
        datLich.setTrangThai(newStatus.trim().toUpperCase());
        DatLich updated = datLichRepository.save(datLich);
        customerProgressNotifier.appointmentChanged(updated, previousStatus);
        AppointmentResponse response = mapToAppointmentResponse(updated);
        publishAppointmentEvent("APPOINTMENT_UPDATED", response, "Lịch hẹn #" + response.getMaDatLich() + " đã cập nhật trạng thái");
        return response;
    }

    private void publishAppointmentEvent(String eventType, AppointmentResponse response, String message) {
        if (response == null) {
            return;
        }
        RealtimeEvent event = RealtimeEvent.of(
                eventType,
                "DAT_LICH",
                response.getMaDatLich(),
                message,
                response
        );
        webSocketEventPublisher.sendToBranch(response.getMaChiNhanh(), event);

        if (response.getMaKhachHang() != null) {
            khachHangRepository.findById(response.getMaKhachHang())
                    .map(KhachHang::getNguoiDung)
                    .map(NguoiDung::getTenDangNhap)
                    .ifPresent(username -> webSocketEventPublisher.sendToUser(username, event));
        }
    }

    private void validateStaffActionPermission(DatLich datLich) {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (isSystemAdmin(auth)) {
            return;
        }

        if (isBranchStaff(auth)) {
            if (!branchAuthorizationService.isAllowedBranch(datLich.getChiNhanh().getMaChiNhanh())) {
                throw new AccessDeniedException("Forbidden: Bạn không có quyền thao tác trên lịch hẹn của chi nhánh khác");
            }
            return;
        }

        throw new AccessDeniedException("Forbidden: Chỉ nhân viên hoặc quản trị viên mới có quyền cập nhật trạng thái lịch hẹn");
    }

    // --- Private Helpers ---

    private void validateViewPermission(DatLich datLich) {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (isSystemAdmin(auth)) {
            return;
        }

        if (isBranchStaff(auth)) {
            if (!branchAuthorizationService.isAllowedBranch(datLich.getChiNhanh().getMaChiNhanh())) {
                throw new AccessDeniedException("Forbidden: Bạn không có quyền truy cập lịch hẹn của chi nhánh khác");
            }
            return;
        }

        if (isCustomer(auth)) {
            KhachHang customer = getAuthenticatedCustomer(auth);
            if (!datLich.getKhachHang().getMaKhachHang().equals(customer.getMaKhachHang())) {
                throw new AccessDeniedException("Forbidden: Bạn không có quyền xem lịch hẹn của khách hàng khác");
            }
            return;
        }

        throw new AccessDeniedException("Forbidden: Bạn không có quyền truy cập lịch hẹn này");
    }

    private void validateCancelPermission(DatLich datLich) {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (isSystemAdmin(auth)) {
            return;
        }

        if (isBranchStaff(auth)) {
            if (!branchAuthorizationService.isAllowedBranch(datLich.getChiNhanh().getMaChiNhanh())) {
                throw new AccessDeniedException("Forbidden: Bạn không có quyền hủy lịch hẹn của chi nhánh khác");
            }
            return;
        }

        if (isCustomer(auth)) {
            KhachHang customer = getAuthenticatedCustomer(auth);
            if (!datLich.getKhachHang().getMaKhachHang().equals(customer.getMaKhachHang())) {
                throw new AccessDeniedException("Forbidden: Bạn không thể hủy lịch hẹn của người khác");
            }
            return;
        }

        throw new AccessDeniedException("Forbidden: Bạn không có quyền hủy lịch hẹn");
    }

    private KhachHang getAuthenticatedCustomer(Authentication auth) {
        NguoiDung user = getAuthenticatedUser(auth);
        return khachHangRepository.findByNguoiDungMaNguoiDung(user.getMaNguoiDung())
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Không tìm thấy hồ sơ khách hàng cho tài khoản hiện tại."));
    }

    private NguoiDung getAuthenticatedUser(Authentication auth) {
        if (auth == null || !auth.isAuthenticated()) {
            throw new AccessDeniedException("Yêu cầu xác thực tài khoản");
        }
        Object principal = auth.getPrincipal();
        if (principal instanceof CustomUserDetails) {
            return ((CustomUserDetails) principal).getNguoiDung();
        }
        String username = auth.getName();
        return nguoiDungRepository.findByTenDangNhapOrEmail(username, username)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy thông tin tài khoản: " + username));
    }

    private boolean isSystemAdmin(Authentication auth) {
        if (auth == null) return false;
        return auth.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .anyMatch("ROLE_ADMIN"::equals);
    }

    private boolean isBranchStaff(Authentication auth) {
        if (auth == null) return false;
        return auth.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .anyMatch(role -> "ROLE_MANAGER".equals(role) || "ROLE_FRONT_DESK".equals(role));
    }

    private boolean isCustomer(Authentication auth) {
        if (auth == null) return false;
        return auth.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .anyMatch("ROLE_CUSTOMER"::equals);
    }

    private AppointmentResponse mapToAppointmentResponse(DatLich dl) {
        KhachHang kh = dl.getKhachHang();
        Xe xe = dl.getXe();
        ChiNhanh cn = dl.getChiNhanh();

        String tenKhachHang = null;
        String soDienThoaiKhachHang = null;
        if (kh != null && kh.getNguoiDung() != null) {
            tenKhachHang = kh.getNguoiDung().getHoTen();
            soDienThoaiKhachHang = kh.getNguoiDung().getSoDienThoai();
        }

        Integer maNhanVienXacNhan = dl.getNhanVienXacNhan() != null ? dl.getNhanVienXacNhan().getMaNhanVien() : null;

        List<AppointmentServiceItemResponse> dichVuList = new java.util.ArrayList<>();
        if (dl.getMaDatLich() != null) {
            List<DatLichDichVu> dldvList = datLichDichVuRepository.findByDatLichMaDatLich(dl.getMaDatLich());
            for (DatLichDichVu item : dldvList) {
                DichVu dv = item.getDichVu();
                if (dv != null) {
                    List<DichVuPhuTung> dvpts = dichVuPhuTungRepository.findByDichVuMaDichVu(dv.getMaDichVu());
                    List<ServicePartResponse> parts = new java.util.ArrayList<>();
                    java.math.BigDecimal totalPartPrice = java.math.BigDecimal.ZERO;
                    if (dvpts != null) {
                        for (DichVuPhuTung dp : dvpts) {
                            PhuTung pt = dp.getPhuTung();
                            if (pt != null) {
                                int qty = dp.getSoLuong() != null ? dp.getSoLuong() : 1;
                                java.math.BigDecimal partPrice = pt.getGiaBan() != null ? pt.getGiaBan() : java.math.BigDecimal.ZERO;
                                java.math.BigDecimal lineTotal = partPrice.multiply(java.math.BigDecimal.valueOf(qty));
                                totalPartPrice = totalPartPrice.add(lineTotal);

                                parts.add(new ServicePartResponse(
                                        pt.getMaPhuTung(),
                                        pt.getTenPhuTung(),
                                        qty,
                                        partPrice,
                                        lineTotal,
                                        pt.getDonViTinh()
                                ));
                            }
                        }
                    }

                    java.math.BigDecimal servicePrice = dv.getDonGia() != null ? dv.getDonGia() : java.math.BigDecimal.ZERO;
                    java.math.BigDecimal estimatedTotal = servicePrice.add(totalPartPrice);

                    dichVuList.add(new AppointmentServiceItemResponse(
                            dv.getMaDichVu(),
                            dv.getTenDichVu(),
                            dv.getMoTa(),
                            dv.getDonGia(),
                            dv.getThoiGianDuKien(),
                            1,
                            item.getGhiChu(),
                            parts,
                            totalPartPrice,
                            estimatedTotal
                    ));
                }
            }
        }

        return new AppointmentResponse(
                dl.getMaDatLich(),
                kh != null ? kh.getMaKhachHang() : null,
                tenKhachHang,
                soDienThoaiKhachHang,
                maNhanVienXacNhan,
                xe != null ? xe.getMaXe() : null,
                xe != null ? xe.getBienSo() : null,
                xe != null ? xe.getTenHangXe() : null,
                xe != null ? xe.getTenModel() : null,
                cn != null ? cn.getMaChiNhanh() : null,
                cn != null ? cn.getTenChiNhanh() : null,
                dl.getThoiGianHen(),
                dl.getTrangThai(),
                dl.getGhiChu(),
                dl.getNgayDat(),
                dichVuList
        );
    }
}
