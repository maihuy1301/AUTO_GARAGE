package com.garage.controller;

import com.garage.dto.MaintenanceReminderResponse;
import com.garage.dto.MaintenanceReminderScanResponse;
import com.garage.dto.MaintenanceReminderSummaryResponse;
import com.garage.entity.NguoiDung;
import com.garage.security.*;
import com.garage.service.MaintenanceReminderService;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.context.annotation.Import;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.web.servlet.MockMvc;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@WebMvcTest(MaintenanceReminderController.class)
@Import({
        SecurityConfig.class,
        JwtService.class,
        JwtAuthenticationFilter.class,
        JwtAuthenticationEntryPoint.class,
        JwtAccessDeniedHandler.class
})
class MaintenanceReminderControllerTest {

    @Autowired private MockMvc mockMvc;
    @Autowired private JwtService jwtService;
    @MockBean private MaintenanceReminderService reminderService;
    @MockBean private CustomUserDetailsService customUserDetailsService;

    private String tokenFor(int id, String username, String roleName) {
        NguoiDung u = new NguoiDung();
        u.setMaNguoiDung(id);
        u.setTenDangNhap(username);
        u.setHoTen(username);
        u.setEmail(username + "@garage.com");
        u.setMatKhauHash("encoded");
        u.setTrangThai(true);
        CustomUserDetails details = new CustomUserDetails(u, List.of(new SimpleGrantedAuthority(roleName)));
        when(customUserDetailsService.loadUserByUsername(username)).thenReturn(details);
        return jwtService.generateToken(username, List.of(roleName));
    }

    private MaintenanceReminderResponse sampleReminder() {
        return new MaintenanceReminderResponse(
                1, 10, "51A-11111", "Toyota Camry", 24600,
                1, "Nguyen Van A", "0901234567",
                1, "Garage Quan 1", 5, "Thay nhớt động cơ",
                50, "Nhớt 5W-30", 200, null,
                "Nhớt 5W-30", "PHU_TUNG", LocalDate.now().plusDays(3), 25000,
                "CHO_NHAC", false, true, false, 3L, 400,
                LocalDateTime.now(), null
        );
    }

    @Test
    void unauthenticated_returns401() throws Exception {
        mockMvc.perform(get("/api/maintenance-reminders"))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void customer_canListAndDismiss_butCannotTriggerScanOrSummary() throws Exception {
        String token = tokenFor(5, "cust1", "ROLE_CUSTOMER");
        when(reminderService.getReminders(null, null, null, null)).thenReturn(List.of(sampleReminder()));
        when(reminderService.dismissReminder(1)).thenReturn(new MaintenanceReminderResponse(
                1, 10, "51A-11111", "Toyota Camry", 24600,
                1, "Nguyen Van A", "0901234567",
                1, "Garage Quan 1", 5, "Thay nhớt động cơ",
                50, "Nhớt 5W-30", 200, null,
                "Nhớt 5W-30", "PHU_TUNG", LocalDate.now().plusDays(3), 25000,
                "DA_BO_QUA", false, false, false, 3L, 400,
                LocalDateTime.now(), null
        ));

        mockMvc.perform(get("/api/maintenance-reminders").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.data[0].tenHangMuc").value("Nhớt 5W-30"));

        mockMvc.perform(patch("/api/maintenance-reminders/1/dismiss").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.trangThai").value("DA_BO_QUA"));

        mockMvc.perform(post("/api/maintenance-reminders/scan-and-notify").header("Authorization", "Bearer " + token))
                .andExpect(status().isForbidden());

        mockMvc.perform(get("/api/maintenance-reminders/summary").header("Authorization", "Bearer " + token))
                .andExpect(status().isForbidden());
    }

    @Test
    void manager_canGetSummary_andRunScanAndNotify() throws Exception {
        String token = tokenFor(2, "mgr1", "ROLE_MANAGER");
        when(reminderService.getSummary(null))
                .thenReturn(new MaintenanceReminderSummaryResponse(5, 2, 1, 1, 1, 1, 0));
        when(reminderService.scanAndNotifyAuthorized(null))
                .thenReturn(new MaintenanceReminderScanResponse(1, 2, 0));

        mockMvc.perform(get("/api/maintenance-reminders/summary").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.sapDenHan").value(1));

        mockMvc.perform(post("/api/maintenance-reminders/scan-and-notify").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.soThongBaoDaGui").value(1));
    }
}
