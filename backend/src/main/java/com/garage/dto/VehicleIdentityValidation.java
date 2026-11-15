package com.garage.dto;

/** A vehicle uses either catalogue IDs or its owner's own description. */
public final class VehicleIdentityValidation {
    private VehicleIdentityValidation() {}

    public static boolean isValid(Integer brandId, Integer modelId,
                                  String brandName, String modelName, boolean optional) {
        boolean hasIds = brandId != null || modelId != null;
        boolean hasNames = brandName != null || modelName != null;
        if (!hasIds && !hasNames) return optional;
        if (hasIds) return brandId != null && modelId != null && !hasNames;
        return validText(brandName, 255) && validText(modelName, 100);
    }

    private static boolean validText(String text, int max) {
        return text != null && !text.strip().isEmpty() && text.length() <= max
                && text.chars().noneMatch(Character::isISOControl);
    }
}
