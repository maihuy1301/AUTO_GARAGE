package com.garage.repository;

import com.garage.entity.HinhAnhSuaChua;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface HinhAnhSuaChuaRepository extends JpaRepository<HinhAnhSuaChua, Integer> {
    interface DirectVisit {
        Integer getReceptionId();
        String getPlate();
        String getBranchName();
        java.time.LocalDateTime getReceivedAt();
    }

    Optional<HinhAnhSuaChua> findByMaHinhAnhAndPhieuSuaChuaMaPhieuSuaChua(Integer photoId, Integer orderId);

    Optional<HinhAnhSuaChua> findByPhieuSuaChuaMaPhieuSuaChuaAndDuongDanAnhStartingWith(Integer orderId, String prefix);

    @Query("""
        select a from HinhAnhSuaChua a join a.phieuSuaChua p join p.phieuTiepNhan r
        where r.datLich.maDatLich = :appointmentId and r.xe.khachHang.maKhachHang = :customerId
          and a.loaiAnh = :visibility and p.trangThai <> 'HUY' and r.trangThai <> 'HUY'
        order by a.thoiGianChup desc, a.maHinhAnh desc
        """)
    List<HinhAnhSuaChua> findAppointmentPhotos(@Param("appointmentId") Integer appointmentId,
            @Param("customerId") Integer customerId, @Param("visibility") String visibility);

    @Query("""
        select a from HinhAnhSuaChua a join a.phieuSuaChua p join p.phieuTiepNhan r
        where r.maTiepNhan = :receptionId and a.loaiAnh = :visibility and p.trangThai <> 'HUY'
        order by a.thoiGianChup desc, a.maHinhAnh desc
        """)
    List<HinhAnhSuaChua> findReceptionPhotos(@Param("receptionId") Integer receptionId,
            @Param("visibility") String visibility);

    @Query("""
        select r.maTiepNhan as receptionId, v.bienSo as plate, r.chiNhanh.tenChiNhanh as branchName,
          r.thoiGianTiepNhan as receivedAt
        from PhieuTiepNhan r join r.xe v
        where r.datLich is null and r.trangThai <> 'HUY' and v.khachHang.maKhachHang = :customerId
          and exists (select a.maHinhAnh from HinhAnhSuaChua a join a.phieuSuaChua p
              where p.phieuTiepNhan = r and p.trangThai <> 'HUY' and a.loaiAnh = :visibility)
        order by r.thoiGianTiepNhan desc, r.maTiepNhan desc
        """)
    List<DirectVisit> findDirectVisitsWithPhotos(@Param("customerId") Integer customerId,
            @Param("visibility") String visibility);

    List<HinhAnhSuaChua> findByPhieuSuaChuaMaPhieuSuaChuaOrderByThoiGianChupDesc(Integer maPhieuSuaChua);

    List<HinhAnhSuaChua> findByPhieuSuaChuaMaPhieuSuaChua(Integer maPhieuSuaChua);
}
