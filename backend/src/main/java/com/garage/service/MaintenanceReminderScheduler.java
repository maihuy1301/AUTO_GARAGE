package com.garage.service;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

@Component
public class MaintenanceReminderScheduler {

    private static final Logger log = LoggerFactory.getLogger(MaintenanceReminderScheduler.class);
    private final MaintenanceReminderService reminderService;

    public MaintenanceReminderScheduler(MaintenanceReminderService reminderService) {
        this.reminderService = reminderService;
    }

    /**
     * Chạy định kỳ lúc 08:00 sáng mỗi ngày theo giờ Việt Nam để quét lịch nhắc bảo dưỡng sắp đến hạn.
     */
    @Scheduled(cron = "${garage.maintenance-reminder.cron:0 0 8 * * *}", zone = "Asia/Ho_Chi_Minh")
    public void runDailyScan() {
        try {
            var result = reminderService.scanAndNotifyDueReminders(null);
            if (result.soThongBaoDaGui() > 0 || result.soHangMucChuyenQuaHan() > 0) {
                log.info("Maintenance reminder scan completed: sent={} notifications ({} items), overdue={}",
                        result.soThongBaoDaGui(), result.soHangMucDaNhac(), result.soHangMucChuyenQuaHan());
            }
        } catch (Exception e) {
            log.warn("Maintenance reminder daily scan failed: {}", e.getMessage());
        }
    }
}
