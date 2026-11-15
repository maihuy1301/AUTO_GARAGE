package com.garage.dto;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.validation.Validation;
import org.junit.jupiter.api.Test;
import static org.assertj.core.api.Assertions.*;

class VehicleIdentityValidationTest {
    @Test
    void validatesManualRequestsAndKeepsValidatorOutOfJson() throws Exception {
        ObjectMapper mapper = new ObjectMapper();
        try (var factory = Validation.buildDefaultValidatorFactory()) {
            var validator = factory.getValidator();
            CreateVehicleRequest request = mapper.readValue("{\"bienSo\":\"51A-98765\",\"hangXeNhapTay\":\"VinFast\",\"dongXeNhapTay\":\"VF 6\"}", CreateVehicleRequest.class);
            assertThat(validator.validate(request)).isEmpty();
            assertThat(mapper.writeValueAsString(request)).doesNotContain("vehicleIdentityValid");
            request.setDongXeNhapTay("  ");
            assertThat(validator.validate(request)).isNotEmpty();
            request.setDongXeNhapTay("VF 6"); request.setMaHangXe(1);
            assertThat(validator.validate(request)).isNotEmpty();
            request.setMaHangXe(null); request.setHangXeNhapTay("Bad\nname");
            assertThat(validator.validate(request)).isNotEmpty();
            request.setHangXeNhapTay("A".repeat(256));
            assertThat(validator.validate(request)).isNotEmpty();
            assertThat(validator.validate(new UpdateVehicleRequest())).isEmpty();
        }
    }
}
