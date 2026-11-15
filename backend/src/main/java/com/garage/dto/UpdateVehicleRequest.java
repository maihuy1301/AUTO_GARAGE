package com.garage.dto;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.Size;

/**
 * DTO cập nhật thông tin xe.
 * Cập nhật hãng/dòng bằng mã danh mục hoặc tên nhập tay; bỏ qua cả hai để giữ nguyên.
 */
public class UpdateVehicleRequest {

    private Integer maHangXe;
    private Integer maModel;

    @Size(max = 255, message = "Tên hãng xe không được vượt quá 255 ký tự")
    private String hangXeNhapTay;
    @Size(max = 100, message = "Tên dòng xe không được vượt quá 100 ký tự")
    private String dongXeNhapTay;

    public String getHangXeNhapTay() { return hangXeNhapTay; }
    public void setHangXeNhapTay(String value) { hangXeNhapTay = value; }
    public String getDongXeNhapTay() { return dongXeNhapTay; }
    public void setDongXeNhapTay(String value) { dongXeNhapTay = value; }

    @com.fasterxml.jackson.annotation.JsonIgnore
    @AssertTrue(message = "Vui lòng chọn hãng và dòng xe trong danh sách, hoặc nhập đầy đủ tên hãng và dòng xe")
    public boolean isVehicleIdentityValid() {
        return VehicleIdentityValidation.isValid(maHangXe, maModel, hangXeNhapTay, dongXeNhapTay, true);
    }

    private Integer namSanXuat;

    @Size(max = 50, message = "Màu xe không được vượt quá 50 ký tự")
    private String mauXe;

    @Size(max = 50, message = "Số VIN không được vượt quá 50 ký tự")
    private String soVIN;

    @Min(value = 0, message = "Số KM hiện tại không thể là số âm")
    private Integer soKmHienTai;

    public UpdateVehicleRequest() {}

    public Integer getMaHangXe() { return maHangXe; }
    public void setMaHangXe(Integer maHangXe) { this.maHangXe = maHangXe; }

    public void setHangXe(String hangXe) { /* fallback */ }

    public Integer getMaModel() { return maModel; }
    public void setMaModel(Integer maModel) { this.maModel = maModel; }

    public Integer getNamSanXuat() { return namSanXuat; }
    public void setNamSanXuat(Integer namSanXuat) { this.namSanXuat = namSanXuat; }

    public String getMauXe() { return mauXe; }
    public void setMauXe(String mauXe) { this.mauXe = mauXe; }

    public String getSoVIN() { return soVIN; }
    public void setSoVIN(String soVIN) { this.soVIN = soVIN; }

    public Integer getSoKmHienTai() { return soKmHienTai; }
    public void setSoKmHienTai(Integer soKmHienTai) { this.soKmHienTai = soKmHienTai; }
}
