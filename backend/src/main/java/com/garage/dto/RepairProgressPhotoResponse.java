package com.garage.dto;

import java.time.LocalDateTime;

public record RepairProgressPhotoResponse(Integer id, Integer orderId, String description,
        LocalDateTime recordedAt, boolean sharedWithCustomer, String technicianName, boolean canManage) {

    public record DirectVisit(Integer receptionId, String plate, String branchName, LocalDateTime receivedAt) {}
}
