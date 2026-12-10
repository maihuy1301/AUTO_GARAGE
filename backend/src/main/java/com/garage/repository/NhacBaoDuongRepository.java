package com.garage.repository;

import com.garage.entity.NhacBaoDuong;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.Collection;
import java.util.List;

@Repository
public interface NhacBaoDuongRepository extends JpaRepository<NhacBaoDuong, Integer> {

    List<NhacBaoDuong> findByXeMaXeAndTrangThaiIn(Integer maXe, Collection<String> trangThais);

    List<NhacBaoDuong> findByXeKhachHangMaKhachHangOrderByNgayDuKienAscMaNhacDesc(Integer maKhachHang);

    List<NhacBaoDuong> findByChiNhanhMaChiNhanhOrderByNgayDuKienAscMaNhacDesc(Integer maChiNhanh);

    List<NhacBaoDuong> findAllByOrderByNgayDuKienAscMaNhacDesc();

    List<NhacBaoDuong> findByDatLichMaDatLich(Integer maDatLich);

    List<NhacBaoDuong> findByTrangThaiIn(Collection<String> trangThais);

    boolean existsByPhieuSuaChuaMaPhieuSuaChuaAndPhuTungMaPhuTung(Integer maPhieuSuaChua, Integer maPhuTung);

    boolean existsByPhieuSuaChuaMaPhieuSuaChuaAndDichVuMaDichVuAndPhuTungIsNull(Integer maPhieuSuaChua, Integer maDichVu);
}
