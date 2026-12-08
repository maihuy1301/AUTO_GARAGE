package com.garage.controller;

import com.garage.dto.ApiResponse;
import com.garage.dto.RepairProgressPhotoResponse;
import com.garage.service.RepairProgressPhotoService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.util.List;
import java.util.UUID;

@RestController
@RequestMapping("/api/repair-progress-photos")
public class RepairProgressPhotoController {

    private final RepairProgressPhotoService photos;

    public RepairProgressPhotoController(RepairProgressPhotoService photos) {
        this.photos = photos;
    }

    @PostMapping(value = "/orders/{orderId}", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @PreAuthorize("hasRole('TECHNICIAN')")
    public ResponseEntity<ApiResponse<RepairProgressPhotoResponse>> upload(@PathVariable Integer orderId,
            @RequestParam UUID uploadId, @RequestParam MultipartFile file,
            @RequestParam(required = false) String description,
            @RequestParam(defaultValue = "false") boolean sharedWithCustomer) {
        return ResponseEntity.ok(ApiResponse.success("Đã lưu ảnh tiến độ",
                photos.upload(orderId, uploadId, file, description, sharedWithCustomer)));
    }

    @GetMapping("/orders/{orderId}")
    @PreAuthorize("hasAnyRole('ADMIN', 'MANAGER', 'FRONT_DESK', 'TECHNICIAN')")
    public ResponseEntity<ApiResponse<List<RepairProgressPhotoResponse>>> listForStaff(@PathVariable Integer orderId) {
        return ResponseEntity.ok(ApiResponse.success("Ảnh tiến độ", photos.listForStaff(orderId)));
    }

    @PatchMapping("/orders/{orderId}/{photoId}/visibility")
    @PreAuthorize("hasAnyRole('ADMIN', 'MANAGER', 'TECHNICIAN')")
    public ResponseEntity<ApiResponse<RepairProgressPhotoResponse>> updateVisibility(@PathVariable Integer orderId,
            @PathVariable Integer photoId, @Valid @RequestBody VisibilityUpdate request) {
        return ResponseEntity.ok(ApiResponse.success("Đã cập nhật chia sẻ ảnh",
                photos.updateVisibility(orderId, photoId, request.sharedWithCustomer())));
    }

    @DeleteMapping("/orders/{orderId}/{photoId}")
    @PreAuthorize("hasAnyRole('ADMIN', 'MANAGER', 'TECHNICIAN')")
    public ResponseEntity<ApiResponse<Void>> delete(@PathVariable Integer orderId, @PathVariable Integer photoId) {
        photos.delete(orderId, photoId);
        return ResponseEntity.ok(ApiResponse.success("Đã xóa ảnh tiến độ", null));
    }

    public record VisibilityUpdate(@NotNull Boolean sharedWithCustomer) {}

    @GetMapping("/appointments/{appointmentId}")
    @PreAuthorize("hasRole('CUSTOMER')")
    public ResponseEntity<ApiResponse<List<RepairProgressPhotoResponse>>> listForAppointment(
            @PathVariable Integer appointmentId) {
        return ResponseEntity.ok(ApiResponse.success("Ảnh tiến độ", photos.listForAppointment(appointmentId)));
    }

    @GetMapping("/direct-visits")
    @PreAuthorize("hasRole('CUSTOMER')")
    public ResponseEntity<ApiResponse<List<RepairProgressPhotoResponse.DirectVisit>>> listDirectVisits() {
        return ResponseEntity.ok(ApiResponse.success("Xe sửa trực tiếp", photos.listDirectVisits()));
    }

    @GetMapping("/direct-visits/{receptionId}")
    @PreAuthorize("hasRole('CUSTOMER')")
    public ResponseEntity<ApiResponse<List<RepairProgressPhotoResponse>>> listForDirectVisit(
            @PathVariable Integer receptionId) {
        return ResponseEntity.ok(ApiResponse.success("Ảnh tiến độ", photos.listForDirectVisit(receptionId)));
    }

    @GetMapping("/orders/{orderId}/{photoId}/content")
    @PreAuthorize("hasAnyRole('ADMIN', 'MANAGER', 'FRONT_DESK', 'TECHNICIAN')")
    public ResponseEntity<byte[]> downloadForStaff(@PathVariable Integer orderId, @PathVariable Integer photoId) {
        return imageResponse(photos.downloadForStaff(orderId, photoId));
    }

    @GetMapping("/customer/orders/{orderId}/{photoId}/content")
    @PreAuthorize("hasRole('CUSTOMER')")
    public ResponseEntity<byte[]> downloadForCustomer(@PathVariable Integer orderId, @PathVariable Integer photoId) {
        return imageResponse(photos.downloadForCustomer(orderId, photoId));
    }

    private ResponseEntity<byte[]> imageResponse(byte[] content) {
        return ResponseEntity.ok().contentType(MediaType.IMAGE_JPEG).cacheControl(CacheControl.noStore())
                .body(content);
    }
}
