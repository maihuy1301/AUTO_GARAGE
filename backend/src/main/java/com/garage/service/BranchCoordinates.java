package com.garage.service;

final class BranchCoordinates {
    private BranchCoordinates() {}

    static boolean valid(double latitude, double longitude) {
        return Double.isFinite(latitude) && Double.isFinite(longitude)
                && Math.abs(latitude) <= 90 && Math.abs(longitude) <= 180;
    }
}
