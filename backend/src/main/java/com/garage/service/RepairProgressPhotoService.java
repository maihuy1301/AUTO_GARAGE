package com.garage.service;

import com.garage.dto.RepairProgressPhotoResponse;
import com.garage.entity.*;
import com.garage.exception.BadRequestException;
import com.garage.exception.ResourceNotFoundException;
import com.garage.repository.*;
import com.garage.security.BranchAuthorizationService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.web.multipart.MultipartFile;

import javax.imageio.ImageIO;
import javax.imageio.stream.ImageInputStream;
import java.awt.Color;
import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDateTime;
import java.util.List;
import java.util.UUID;

@Service
@Transactional(readOnly = true)
public class RepairProgressPhotoService {

    private static final Logger log = LoggerFactory.getLogger(RepairProgressPhotoService.class);
    private static final String INTERNAL = "NOI_BO";
    private static final String SHARED = "CHIA_SE_KHACH";
    private static final long MAX_BYTES = 8L * 1024 * 1024;
    private static final long MAX_PIXELS = 24_000_000L;
    private static final int MAX_EDGE = 1600;

    private final HinhAnhSuaChuaRepository photos;
    private final PhieuSuaChuaRepository orders;
    private final PhieuTiepNhanRepository receptions;
    private final DatLichRepository appointments;
    private final TechnicianExecutionService technicians;
    private final BranchAuthorizationService branches;
    private final VehicleService vehicles;
    private final Path storageRoot;

    public RepairProgressPhotoService(HinhAnhSuaChuaRepository photos, PhieuSuaChuaRepository orders,
            PhieuTiepNhanRepository receptions, DatLichRepository appointments, TechnicianExecutionService technicians,
            BranchAuthorizationService branches, VehicleService vehicles,
            @Value("${storage.repair-photos-dir:uploads/repair-progress}") String storageDir) {
        this.photos = photos;
        this.orders = orders;
        this.receptions = receptions;
        this.appointments = appointments;
        this.technicians = technicians;
        this.branches = branches;
        this.vehicles = vehicles;
        this.storageRoot = Path.of(storageDir).toAbsolutePath().normalize();
    }

    @Transactional
    public RepairProgressPhotoResponse upload(Integer orderId, UUID uploadId, MultipartFile file,
            String description, boolean sharedWithCustomer) {
        NhanVien technician = technicians.getCurrentTechnician();
        PhieuSuaChua order = lockOrder(orderId);
        technicians.requireAssignment(technician, order);
        String prefix = orderId + "-" + technician.getMaNhanVien() + "-" + uploadId + "-";
        var previous = photos.findByPhieuSuaChuaMaPhieuSuaChuaAndDuongDanAnhStartingWith(orderId, prefix);
        if (previous.isPresent()) {
            return toResponse(previous.get(), false, true);
        }
        if (!"DANG_SUA".equals(order.getTrangThai()) || "HUY".equals(order.getPhieuTiepNhan().getTrangThai())) {
            throw new BadRequestException("Chỉ có thể thêm ảnh khi lệnh đang sửa");
        }
        String note = description == null ? "" : description.strip();
        if (note.length() > 500) {
            throw new BadRequestException("Ghi chú ảnh tối đa 500 ký tự");
        }
        BufferedImage image = readImage(file);
        String storageKey = prefix + UUID.randomUUID() + ".jpg";
        Path target = resolveStoragePath(storageKey);
        storeImage(image, target);

        HinhAnhSuaChua photo = new HinhAnhSuaChua();
        photo.setPhieuSuaChua(order);
        photo.setNhanVien(technician);
        photo.setDuongDanAnh(storageKey);
        photo.setLoaiAnh(sharedWithCustomer ? SHARED : INTERNAL);
        photo.setMoTa(note.isEmpty() ? null : note);
        photo.setThoiGianChup(LocalDateTime.now());
        return toResponse(photos.saveAndFlush(photo), false, true);
    }

    public List<RepairProgressPhotoResponse> listForStaff(Integer orderId) {
        StaffPhotoAccess access = requireStaffAccess(findOrder(orderId));
        return photos.findByPhieuSuaChuaMaPhieuSuaChuaOrderByThoiGianChupDesc(orderId).stream()
                .map(photo -> toResponse(photo, false, access.canManage(photo))).toList();
    }

    @Transactional
    public RepairProgressPhotoResponse updateVisibility(Integer orderId, Integer photoId, boolean shared) {
        PhieuSuaChua order = lockOrder(orderId);
        HinhAnhSuaChua photo = requireManageablePhoto(order, photoId);
        if (shared && ("HUY".equals(order.getTrangThai()) || "HUY".equals(order.getPhieuTiepNhan().getTrangThai()))) {
            throw new BadRequestException("Không thể chia sẻ ảnh của lệnh đã hủy");
        }
        photo.setLoaiAnh(shared ? SHARED : INTERNAL);
        return toResponse(photo, false, true);
    }

    @Transactional
    public void delete(Integer orderId, Integer photoId) {
        HinhAnhSuaChua photo = requireManageablePhoto(lockOrder(orderId), photoId);
        Path target = resolveStoragePath(photo.getDuongDanAnh());
        photos.delete(photo);
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCompletion(int status) {
                if (status == STATUS_COMMITTED) {
                    deleteStoredFile(target);
                }
            }
        });
    }

    public List<RepairProgressPhotoResponse> listForAppointment(Integer appointmentId) {
        int customerId = customerId();
        DatLich appointment = appointments.findById(appointmentId)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lịch hẹn"));
        if (!Integer.valueOf(customerId).equals(appointment.getKhachHang().getMaKhachHang())
                || !ownsVehicle(appointment.getXe(), customerId)) {
            throw new AccessDeniedException("Bạn không có quyền xem ảnh của lịch hẹn này");
        }
        return photos.findAppointmentPhotos(appointmentId, customerId, SHARED).stream()
                .map(photo -> toResponse(photo, true, false)).toList();
    }

    public List<RepairProgressPhotoResponse.DirectVisit> listDirectVisits() {
        return photos.findDirectVisitsWithPhotos(customerId(), SHARED).stream()
                .map(visit -> new RepairProgressPhotoResponse.DirectVisit(visit.getReceptionId(),
                        visit.getPlate(), visit.getBranchName(), visit.getReceivedAt()))
                .toList();
    }

    public List<RepairProgressPhotoResponse> listForDirectVisit(Integer receptionId) {
        PhieuTiepNhan reception = receptions.findById(receptionId)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lượt sửa xe"));
        requireCustomerAccess(reception, customerId());
        if (reception.getDatLich() != null) {
            throw new ResourceNotFoundException("Không tìm thấy lượt sửa trực tiếp");
        }
        return photos.findReceptionPhotos(receptionId, SHARED).stream()
                .map(photo -> toResponse(photo, true, false)).toList();
    }

    public byte[] downloadForStaff(Integer orderId, Integer photoId) {
        requireStaffAccess(findOrder(orderId));
        return readPhotoBytes(orderId, photoId, false);
    }

    public byte[] downloadForCustomer(Integer orderId, Integer photoId) {
        PhieuSuaChua order = findOrder(orderId);
        requireCustomerAccess(order.getPhieuTiepNhan(), customerId());
        if ("HUY".equals(order.getTrangThai())) {
            throw new ResourceNotFoundException("Không tìm thấy ảnh tiến độ");
        }
        return readPhotoBytes(orderId, photoId, true);
    }

    private byte[] readPhotoBytes(Integer orderId, Integer photoId, boolean sharedOnly) {
        HinhAnhSuaChua photo = photos.findByMaHinhAnhAndPhieuSuaChuaMaPhieuSuaChua(photoId, orderId)
                .filter(found -> !sharedOnly || SHARED.equals(found.getLoaiAnh()))
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy ảnh tiến độ"));
        try {
            return Files.readAllBytes(resolveStoragePath(photo.getDuongDanAnh()));
        } catch (IOException ex) {
            throw new ResourceNotFoundException("Không tìm thấy tệp ảnh tiến độ");
        }
    }

    private PhieuSuaChua findOrder(Integer orderId) {
        return orders.findById(orderId).orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lệnh sửa chữa"));
    }

    private PhieuSuaChua lockOrder(Integer orderId) {
        return orders.findForPhotoMutation(orderId)
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy lệnh sửa chữa"));
    }

    private HinhAnhSuaChua requireManageablePhoto(PhieuSuaChua order, Integer photoId) {
        StaffPhotoAccess access = requireStaffAccess(order);
        HinhAnhSuaChua photo = photos.findByMaHinhAnhAndPhieuSuaChuaMaPhieuSuaChua(photoId, order.getMaPhieuSuaChua())
                .orElseThrow(() -> new ResourceNotFoundException("Không tìm thấy ảnh tiến độ"));
        if (!access.canManage(photo)) {
            throw new AccessDeniedException("Bạn không có quyền thay đổi ảnh này");
        }
        return photo;
    }

    private StaffPhotoAccess requireStaffAccess(PhieuSuaChua order) {
        Authentication auth = authentication();
        if (hasBranchStaffRole(auth) && branches.isAllowedBranch(order.getChiNhanh().getMaChiNhanh())) {
            return new StaffPhotoAccess(hasRole(auth, "ROLE_ADMIN") || hasRole(auth, "ROLE_MANAGER"), null);
        }
        if (hasRole(auth, "ROLE_TECHNICIAN")) {
            NhanVien technician = technicians.getCurrentTechnician();
            technicians.requireAssignment(technician, order);
            return new StaffPhotoAccess(false, technician.getMaNhanVien());
        }
        throw new AccessDeniedException("Bạn không có quyền xem ảnh của lệnh sửa chữa này");
    }

    private void requireCustomerAccess(PhieuTiepNhan reception, int customerId) {
        DatLich appointment = reception.getDatLich();
        if (!ownsVehicle(reception.getXe(), customerId)
                || (appointment != null && !Integer.valueOf(customerId).equals(appointment.getKhachHang().getMaKhachHang()))) {
            throw new AccessDeniedException("Bạn không có quyền xem ảnh của lượt sửa xe này");
        }
        if ("HUY".equals(reception.getTrangThai())) {
            throw new ResourceNotFoundException("Không tìm thấy lượt sửa xe");
        }
    }

    private boolean ownsVehicle(Xe vehicle, int customerId) {
        return vehicle != null && vehicle.getKhachHang() != null
                && Integer.valueOf(customerId).equals(vehicle.getKhachHang().getMaKhachHang());
    }

    private int customerId() {
        Authentication auth = authentication();
        if (!hasRole(auth, "ROLE_CUSTOMER")) {
            throw new AccessDeniedException("Chỉ khách hàng được xem ảnh đã chia sẻ");
        }
        return vehicles.getAuthenticatedCustomer(auth).getMaKhachHang();
    }

    private Authentication authentication() {
        return SecurityContextHolder.getContext().getAuthentication();
    }

    private boolean hasRole(Authentication auth, String role) {
        return auth != null && auth.isAuthenticated()
                && auth.getAuthorities().stream().anyMatch(authority -> role.equals(authority.getAuthority()));
    }

    private boolean hasBranchStaffRole(Authentication auth) {
        return hasRole(auth, "ROLE_ADMIN") || hasRole(auth, "ROLE_MANAGER") || hasRole(auth, "ROLE_FRONT_DESK");
    }

    private record StaffPhotoAccess(boolean moderatesOrder, Integer technicianId) {
        boolean canManage(HinhAnhSuaChua photo) {
            return moderatesOrder || (technicianId != null && technicianId.equals(photo.getNhanVien().getMaNhanVien()));
        }
    }

    private RepairProgressPhotoResponse toResponse(HinhAnhSuaChua photo, boolean customer, boolean canManage) {
        String technicianName = null;
        if (!customer && photo.getNhanVien().getNguoiDung() != null) {
            technicianName = photo.getNhanVien().getNguoiDung().getHoTen();
        }
        return new RepairProgressPhotoResponse(photo.getMaHinhAnh(), photo.getPhieuSuaChua().getMaPhieuSuaChua(),
                photo.getMoTa(), photo.getThoiGianChup(), SHARED.equals(photo.getLoaiAnh()), technicianName, canManage);
    }

    private Path resolveStoragePath(String key) {
        if (key == null || !key.matches("[0-9]+-[0-9]+-[0-9a-f-]{36}-[0-9a-f-]{36}\\.jpg")) {
            throw new ResourceNotFoundException("Không tìm thấy tệp ảnh tiến độ");
        }
        return storageRoot.resolve(key);
    }

    private BufferedImage readImage(MultipartFile file) {
        if (file.isEmpty() || file.getSize() > MAX_BYTES) {
            throw new BadRequestException("Ảnh phải có dung lượng từ 1 byte đến 8 MB");
        }
        try (var input = file.getInputStream(); ImageInputStream stream = ImageIO.createImageInputStream(input)) {
            var readers = ImageIO.getImageReaders(stream);
            if (!readers.hasNext()) {
                throw new BadRequestException("Chỉ hỗ trợ ảnh JPEG hoặc PNG");
            }
            var reader = readers.next();
            try {
                if (!"JPEG".equalsIgnoreCase(reader.getFormatName()) && !"PNG".equalsIgnoreCase(reader.getFormatName())) {
                    throw new BadRequestException("Chỉ hỗ trợ ảnh JPEG hoặc PNG");
                }
                reader.setInput(stream, true, true);
                int width = reader.getWidth(0);
                int height = reader.getHeight(0);
                if ((long) width * height > MAX_PIXELS) {
                    throw new BadRequestException("Ảnh vượt quá độ phân giải hỗ trợ");
                }
                double scale = Math.min(1.0, (double) MAX_EDGE / Math.max(width, height));
                var image = new BufferedImage(Math.max(1, (int) (width * scale)),
                        Math.max(1, (int) (height * scale)), BufferedImage.TYPE_INT_RGB);
                var graphics = image.createGraphics();
                try {
                    graphics.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BILINEAR);
                    graphics.drawImage(reader.read(0), 0, 0, image.getWidth(), image.getHeight(), Color.WHITE, null);
                } finally {
                    graphics.dispose();
                }
                return image;
            } finally {
                reader.dispose();
            }
        } catch (IOException ex) {
            throw new BadRequestException("Không thể đọc ảnh. Vui lòng chụp lại");
        }
    }

    private void storeImage(BufferedImage image, Path target) {
        try {
            Files.createDirectories(storageRoot);
            if (!ImageIO.write(image, "JPEG", target.toFile())) {
                throw new IOException("JPEG encoder unavailable");
            }
        } catch (IOException ex) {
            deleteStoredFile(target);
            throw new BadRequestException("Không thể lưu tệp ảnh. Vui lòng thử lại");
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCompletion(int status) {
                if (status == STATUS_ROLLED_BACK) {
                    deleteStoredFile(target);
                }
            }
        });
    }

    private void deleteStoredFile(Path target) {
        try {
            Files.deleteIfExists(target);
        } catch (IOException ex) {
            log.warn("Không thể dọn tệp ảnh tiến độ", ex);
        }
    }
}
