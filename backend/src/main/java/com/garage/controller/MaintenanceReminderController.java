package com.garage.controller;

import com.garage.dto.ApiResponse;
import com.garage.dto.MaintenanceReminderResponse;
import com.garage.dto.MaintenanceReminderScanResponse;
import com.garage.dto.MaintenanceReminderSummaryResponse;
import com.garage.service.MaintenanceReminderService;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/maintenance-reminders")
public class MaintenanceReminderController {

    private final MaintenanceReminderService reminderService;

    public MaintenanceReminderController(MaintenanceReminderService reminderService) {
        this.reminderService = reminderService;
    }

    /** GET /api/maintenance-reminders — Danh sách lịch nhắc bảo dưỡng */
    @GetMapping
    @PreAuthorize("hasAnyRole('ADMIN', 'MANAGER', 'FRONT_DESK', 'CUSTOMER')")
    public ResponseEntity<ApiResponse<List<MaintenanceReminderResponse>>> getReminders(
            @RequestParam(required = false) Integer vehicleId,
            @RequestParam(required = false) String status,
            @RequestParam(required = false) Integer branchId,
            @RequestParam(required = false) Integer dueWithinDays) {
        List<MaintenanceReminderResponse> list = reminderService.getReminders(vehicleId, status, branchId, dueWithinDays);
        return ResponseEntity.ok(ApiResponse.success("Lấy danh sách nhắc bảo dưỡng thành công", list));
    }

    /** GET /api/maintenance-reminders/summary — Thống kê KPI nhắc bảo dưỡng cho Web */
    @GetMapping("/summary")
    @PreAuthorize("hasAnyRole('ADMIN', 'MANAGER', 'FRONT_DESK')")
    public ResponseEntity<ApiResponse<MaintenanceReminderSummaryResponse>> getSummary(
            @RequestParam(required = false) Integer branchId) {
        MaintenanceReminderSummaryResponse summary = reminderService.getSummary(branchId);
        return ResponseEntity.ok(ApiResponse.success("Lấy thống kê nhắc bảo dưỡng thành công", summary));
    }

    /** POST /api/maintenance-reminders/scan-and-notify — Quét & gửi nhắc ngay (dùng cho quản trị & demo) */
    @PostMapping("/scan-and-notify")
    @PreAuthorize("hasAnyRole('ADMIN', 'MANAGER', 'FRONT_DESK')")
    public ResponseEntity<ApiResponse<MaintenanceReminderScanResponse>> scanAndNotify(
            @RequestParam(required = false) Integer branchId) {
        MaintenanceReminderScanResponse result = reminderService.scanAndNotifyAuthorized(branchId);
        return ResponseEntity.ok(ApiResponse.success("Đã quét và gửi thông báo nhắc bảo dưỡng", result));
    }

    /** POST /api/maintenance-reminders/{id}/notify — Gửi nhắc thủ công 1 mục */
    @PostMapping("/{id}/notify")
    @PreAuthorize("hasAnyRole('ADMIN', 'MANAGER', 'FRONT_DESK')")
    public ResponseEntity<ApiResponse<MaintenanceReminderResponse>> notifySingle(@PathVariable Integer id) {
        MaintenanceReminderResponse res = reminderService.notifySingleReminder(id);
        return ResponseEntity.ok(ApiResponse.success("Đã gửi thông báo nhắc bảo dưỡng tới khách hàng", res));
    }

    /** PATCH /api/maintenance-reminders/{id}/dismiss — Bỏ qua / hủy lịch nhắc */
    @PatchMapping("/{id}/dismiss")
    @PreAuthorize("hasAnyRole('ADMIN', 'MANAGER', 'FRONT_DESK', 'CUSTOMER')")
    public ResponseEntity<ApiResponse<MaintenanceReminderResponse>> dismiss(@PathVariable Integer id) {
        MaintenanceReminderResponse res = reminderService.dismissReminder(id);
        return ResponseEntity.ok(ApiResponse.success("Đã bỏ qua lịch nhắc bảo dưỡng", res));
    }
}
