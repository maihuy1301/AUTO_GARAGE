package com.garage.entity;

import jakarta.persistence.*;
import java.time.LocalDate;
import java.time.LocalDateTime;

@Entity
@Table(name = "NhacBaoDuong")
public class NhacBaoDuong {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "MaNhac")
    private Integer maNhac;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "MaXe", nullable = false)
    private Xe xe;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "MaDichVu")
    private DichVu dichVu;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "MaPhuTung")
    private PhuTung phuTung;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "MaPhieuSuaChua")
    private PhieuSuaChua phieuSuaChua;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "MaChiNhanh")
    private ChiNhanh chiNhanh;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "MaDatLich")
    private DatLich datLich;

    @Column(name = "TenHangMuc", length = 200)
    private String tenHangMuc;

    @Column(name = "NgayDuKien")
    private LocalDate ngayDuKien;

    @Column(name = "KmDuKien")
    private Integer kmDuKien;

    @Column(name = "TrangThai", length = 30)
    private String trangThai = "CHO_NHAC";

    @Column(name = "DaGuiThongBao")
    private Boolean daGuiThongBao = false;

    @Column(name = "NgayTao", nullable = false)
    private LocalDateTime ngayTao = LocalDateTime.now();

    @Column(name = "NgayGuiThongBao")
    private LocalDateTime ngayGuiThongBao;

    public NhacBaoDuong() {}

    public Integer getMaNhac() { return maNhac; }
    public void setMaNhac(Integer maNhac) { this.maNhac = maNhac; }

    public Xe getXe() { return xe; }
    public void setXe(Xe xe) { this.xe = xe; }

    public DichVu getDichVu() { return dichVu; }
    public void setDichVu(DichVu dichVu) { this.dichVu = dichVu; }

    public PhuTung getPhuTung() { return phuTung; }
    public void setPhuTung(PhuTung phuTung) { this.phuTung = phuTung; }

    public PhieuSuaChua getPhieuSuaChua() { return phieuSuaChua; }
    public void setPhieuSuaChua(PhieuSuaChua phieuSuaChua) { this.phieuSuaChua = phieuSuaChua; }

    public ChiNhanh getChiNhanh() { return chiNhanh; }
    public void setChiNhanh(ChiNhanh chiNhanh) { this.chiNhanh = chiNhanh; }

    public DatLich getDatLich() { return datLich; }
    public void setDatLich(DatLich datLich) { this.datLich = datLich; }

    public String getTenHangMuc() { return tenHangMuc; }
    public void setTenHangMuc(String tenHangMuc) { this.tenHangMuc = tenHangMuc; }

    public LocalDate getNgayDuKien() { return ngayDuKien; }
    public void setNgayDuKien(LocalDate ngayDuKien) { this.ngayDuKien = ngayDuKien; }

    public Integer getKmDuKien() { return kmDuKien; }
    public void setKmDuKien(Integer kmDuKien) { this.kmDuKien = kmDuKien; }

    public String getTrangThai() { return trangThai; }
    public void setTrangThai(String trangThai) { this.trangThai = trangThai; }

    public Boolean getDaGuiThongBao() { return daGuiThongBao; }
    public void setDaGuiThongBao(Boolean daGuiThongBao) { this.daGuiThongBao = daGuiThongBao; }

    public LocalDateTime getNgayTao() { return ngayTao; }
    public void setNgayTao(LocalDateTime ngayTao) { this.ngayTao = ngayTao; }

    public LocalDateTime getNgayGuiThongBao() { return ngayGuiThongBao; }
    public void setNgayGuiThongBao(LocalDateTime ngayGuiThongBao) { this.ngayGuiThongBao = ngayGuiThongBao; }
}
