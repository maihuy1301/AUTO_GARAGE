package com.garage.service;

import com.garage.entity.*;
import com.garage.exception.BadRequestException;
import com.garage.exception.ResourceNotFoundException;
import com.garage.repository.*;
import com.garage.security.BranchAuthorizationService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import javax.imageio.ImageIO;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class RepairProgressPhotoServiceTest {

    @TempDir Path storage;
    private final HinhAnhSuaChuaRepository photos = mock(HinhAnhSuaChuaRepository.class);
    private final PhieuSuaChuaRepository orders = mock(PhieuSuaChuaRepository.class);
    private final DatLichRepository appointments = mock(DatLichRepository.class);
    private final TechnicianExecutionService technicians = mock(TechnicianExecutionService.class);
    private final BranchAuthorizationService branches = mock(BranchAuthorizationService.class);
    private final VehicleService vehicles = mock(VehicleService.class);

    private RepairProgressPhotoService service;
    private final KhachHang owner = new KhachHang();
    private final Xe vehicle = new Xe();
    private final PhieuTiepNhan reception = new PhieuTiepNhan();
    private final PhieuSuaChua order = new PhieuSuaChua();
    private final NhanVien technician = new NhanVien();

    @BeforeEach
    void setUp() {
        service = new RepairProgressPhotoService(photos, orders, mock(PhieuTiepNhanRepository.class),
                appointments, technicians, branches, vehicles, storage.toString());
        owner.setMaKhachHang(12);
        vehicle.setKhachHang(owner);
        reception.setXe(vehicle);
        order.setMaPhieuSuaChua(20);
        order.setPhieuTiepNhan(reception);
        order.setTrangThai("DANG_SUA");
        var branch = new ChiNhanh();
        branch.setMaChiNhanh(4);
        order.setChiNhanh(branch);
        technician.setMaNhanVien(6);
        when(orders.findById(20)).thenReturn(Optional.of(order));
        when(orders.findForPhotoMutation(20)).thenReturn(Optional.of(order));
        when(technicians.getCurrentTechnician()).thenReturn(technician);
    }

    @AfterEach
    void clearContext() {
        SecurityContextHolder.clearContext();
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.clearSynchronization();
        }
    }

    @Test
    void uploadNormalizesImageAndRetriesWithoutCreatingAnotherRow() throws Exception {
        TransactionSynchronizationManager.initSynchronization();
        var uploadId = UUID.randomUUID();
        when(photos.saveAndFlush(any(HinhAnhSuaChua.class))).thenAnswer(invocation -> {
            HinhAnhSuaChua photo = invocation.getArgument(0);
            photo.setMaHinhAnh(7);
            when(photos.findByPhieuSuaChuaMaPhieuSuaChuaAndDuongDanAnhStartingWith(eq(20), anyString()))
                    .thenReturn(Optional.of(photo));
            when(photos.findByMaHinhAnhAndPhieuSuaChuaMaPhieuSuaChua(7, 20)).thenReturn(Optional.of(photo));
            return photo;
        });

        var saved = service.upload(20, uploadId, image(), " Đã thay má phanh ", true);
        order.setTrangThai("HOAN_TAT");
        var retried = service.upload(20, uploadId, image(), "Đã thay má phanh", true);
        assertThat(retried).isEqualTo(saved);
        assertThat(saved.description()).isEqualTo("Đã thay má phanh");
        assertThat(saved.sharedWithCustomer()).isTrue();
        verify(photos, times(1)).saveAndFlush(any(HinhAnhSuaChua.class));

        authenticate("ROLE_CUSTOMER");
        when(vehicles.getAuthenticatedCustomer(any())).thenReturn(owner);
        byte[] content = service.downloadForCustomer(20, 7);
        assertThat(content).startsWith((byte) 0xff, (byte) 0xd8);
        try (var files = Files.list(storage)) {
            assertThat(files.toList()).hasSize(1);
        }
    }

    @Test
    void rollbackClearsTheUncommittedFile() throws Exception {
        TransactionSynchronizationManager.initSynchronization();
        when(photos.saveAndFlush(any(HinhAnhSuaChua.class))).thenThrow(new IllegalStateException("database failure"));

        var image = image();
        assertThatThrownBy(() -> service.upload(20, UUID.randomUUID(), image, null, false))
                .isInstanceOf(IllegalStateException.class);
        TransactionSynchronizationManager.getSynchronizations()
                .forEach(callback -> callback.afterCompletion(TransactionSynchronization.STATUS_ROLLED_BACK));
        try (var files = Files.list(storage)) {
            assertThat(files.toList()).isEmpty();
        }
    }

    @Test
    void rejectsUploadsWhenOrderIsClosedOrImageIsInvalid() throws Exception {
        var validImage = image();
        order.setTrangThai("HOAN_TAT");
        assertThatThrownBy(() -> service.upload(20, UUID.randomUUID(), validImage, null, false))
                .isInstanceOf(BadRequestException.class);
        order.setTrangThai("DANG_SUA");
        var fake = new MockMultipartFile("file", "photo.jpg", "image/jpeg", new byte[]{1, 2, 3});
        assertThatThrownBy(() -> service.upload(20, UUID.randomUUID(), fake, null, false))
                .isInstanceOf(BadRequestException.class);
        verify(photos, never()).saveAndFlush(any());
    }

    @Test
    void customerCannotDownloadAnInternalPhotoOrUseAnotherOrderId() {
        authenticate("ROLE_CUSTOMER");
        when(vehicles.getAuthenticatedCustomer(any())).thenReturn(owner);
        var internal = new HinhAnhSuaChua();
        internal.setLoaiAnh("NOI_BO");
        when(photos.findByMaHinhAnhAndPhieuSuaChuaMaPhieuSuaChua(7, 20)).thenReturn(Optional.of(internal));

        assertThatThrownBy(() -> service.downloadForCustomer(20, 7)).isInstanceOf(ResourceNotFoundException.class);
        assertThatThrownBy(() -> service.downloadForCustomer(20, 8)).isInstanceOf(ResourceNotFoundException.class);
    }

    @Test
    void customerCannotReadAnotherCustomersSharedPhotoOrAppointment() {
        authenticate("ROLE_CUSTOMER");
        var other = new KhachHang();
        other.setMaKhachHang(99);
        when(vehicles.getAuthenticatedCustomer(any())).thenReturn(other);
        var appointment = new DatLich();
        appointment.setKhachHang(owner);
        appointment.setXe(vehicle);
        when(appointments.findById(2)).thenReturn(Optional.of(appointment));

        assertThatThrownBy(() -> service.downloadForCustomer(20, 7)).isInstanceOf(AccessDeniedException.class);
        assertThatThrownBy(() -> service.listForAppointment(2)).isInstanceOf(AccessDeniedException.class);
        verifyNoInteractions(photos);
    }

    @Test
    void staffOutsideBranchAndTechnicianWithoutAssignmentCannotReadOrUpload() throws Exception {
        authenticate("ROLE_FRONT_DESK");
        assertThatThrownBy(() -> service.listForStaff(20)).isInstanceOf(AccessDeniedException.class);
        assertThatThrownBy(() -> service.downloadForStaff(20, 7)).isInstanceOf(AccessDeniedException.class);

        authenticate("ROLE_TECHNICIAN");
        doThrow(new AccessDeniedException("assignment")).when(technicians).requireAssignment(technician, order);
        assertThatThrownBy(() -> service.listForStaff(20)).isInstanceOf(AccessDeniedException.class);
        var image = image();
        assertThatThrownBy(() -> service.upload(20, UUID.randomUUID(), image, null, true))
                .isInstanceOf(AccessDeniedException.class);
        verifyNoInteractions(photos);
    }

    @Test
    void assignedUploaderCanShareAndRevokeTheirPhoto() throws Exception {
        var photo = storedPhoto(technician, "NOI_BO");
        when(photos.findByPhieuSuaChuaMaPhieuSuaChuaOrderByThoiGianChupDesc(20)).thenReturn(List.of(photo));
        authenticate("ROLE_TECHNICIAN");
        assertThat(service.listForStaff(20).get(0).canManage()).isTrue();
        assertThat(service.updateVisibility(20, 7, true).sharedWithCustomer()).isTrue();

        authenticate("ROLE_CUSTOMER");
        when(vehicles.getAuthenticatedCustomer(any())).thenReturn(owner);
        assertThat(service.downloadForCustomer(20, 7)).containsExactly(new byte[]{1, 2, 3});

        authenticate("ROLE_TECHNICIAN");
        assertThat(service.updateVisibility(20, 7, false).sharedWithCustomer()).isFalse();
        assertThat(Files.exists(storage.resolve(photo.getDuongDanAnh()))).isTrue();

        authenticate("ROLE_CUSTOMER");
        assertThatThrownBy(() -> service.downloadForCustomer(20, 7)).isInstanceOf(ResourceNotFoundException.class);
    }

    @Test
    void differentTechnicianAndFrontDeskCannotChangeOrDeletePhoto() throws Exception {
        var colleague = new NhanVien();
        colleague.setMaNhanVien(9);
        var photo = storedPhoto(colleague, "CHIA_SE_KHACH");
        when(photos.findByPhieuSuaChuaMaPhieuSuaChuaOrderByThoiGianChupDesc(20)).thenReturn(List.of(photo));

        authenticate("ROLE_TECHNICIAN");
        assertThat(service.listForStaff(20).get(0).canManage()).isFalse();
        assertThatThrownBy(() -> service.updateVisibility(20, 7, false)).isInstanceOf(AccessDeniedException.class);
        authenticate("ROLE_FRONT_DESK");
        when(branches.isAllowedBranch(4)).thenReturn(true);
        assertThat(service.listForStaff(20).get(0).canManage()).isFalse();
        assertThatThrownBy(() -> service.delete(20, 7)).isInstanceOf(AccessDeniedException.class);
        assertThat(photo.getLoaiAnh()).isEqualTo("CHIA_SE_KHACH");
        verify(photos, never()).delete(any());
    }

    @Test
    void branchManagerDeletesFileOnlyAfterSuccessfulCommit() throws Exception {
        var photo = storedPhoto(technician, "CHIA_SE_KHACH");
        var path = storage.resolve(photo.getDuongDanAnh());
        authenticate("ROLE_MANAGER");
        assertThatThrownBy(() -> service.delete(20, 7)).isInstanceOf(AccessDeniedException.class);
        when(branches.isAllowedBranch(4)).thenReturn(true);
        TransactionSynchronizationManager.initSynchronization();

        service.delete(20, 7);
        var callbacks = TransactionSynchronizationManager.getSynchronizations();
        callbacks.forEach(callback -> callback.afterCompletion(TransactionSynchronization.STATUS_ROLLED_BACK));
        assertThat(path).exists();
        TransactionSynchronizationManager.clearSynchronization();
        TransactionSynchronizationManager.initSynchronization();

        service.delete(20, 7);
        verify(photos, times(2)).delete(photo);
        assertThat(path).exists();
        TransactionSynchronizationManager.getSynchronizations()
                .forEach(callback -> callback.afterCompletion(TransactionSynchronization.STATUS_COMMITTED));
        assertThat(path).doesNotExist();
    }

    private HinhAnhSuaChua storedPhoto(NhanVien uploader, String visibility) throws Exception {
        var photo = new HinhAnhSuaChua();
        photo.setMaHinhAnh(7);
        photo.setPhieuSuaChua(order);
        photo.setNhanVien(uploader);
        photo.setLoaiAnh(visibility);
        photo.setDuongDanAnh("20-" + uploader.getMaNhanVien() + "-" + UUID.randomUUID() + "-" + UUID.randomUUID() + ".jpg");
        Files.write(storage.resolve(photo.getDuongDanAnh()), new byte[]{1, 2, 3});
        when(photos.findByMaHinhAnhAndPhieuSuaChuaMaPhieuSuaChua(7, 20)).thenReturn(Optional.of(photo));
        return photo;
    }

    private void authenticate(String role) {
        SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(
                "employee-or-customer", null, List.of(new SimpleGrantedAuthority(role))));
    }

    private MockMultipartFile image() throws Exception {
        var bytes = new ByteArrayOutputStream();
        ImageIO.write(new BufferedImage(20, 12, BufferedImage.TYPE_INT_RGB), "PNG", bytes);
        return new MockMultipartFile("file", "camera.png", "image/png", bytes.toByteArray());
    }
}
