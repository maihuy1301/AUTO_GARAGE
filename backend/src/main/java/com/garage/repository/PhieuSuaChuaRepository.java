package com.garage.repository;

import com.garage.entity.PhieuSuaChua;
import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface PhieuSuaChuaRepository extends JpaRepository<PhieuSuaChua, Integer> {
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select p from PhieuSuaChua p where p.maPhieuSuaChua = :id")
    Optional<PhieuSuaChua> findForPhotoMutation(@Param("id") Integer id);

    List<PhieuSuaChua> findAllByPhieuTiepNhanMaTiepNhan(Integer maTiepNhan);

    /** Lấy danh sách phiếu sửa chữa theo chi nhánh */
    List<PhieuSuaChua> findByChiNhanhMaChiNhanh(Integer maChiNhanh);

    boolean existsByChiNhanhMaChiNhanh(Integer maChiNhanh);

    /** Lấy phiếu sửa chữa theo phiếu tiếp nhận */
    Optional<PhieuSuaChua> findByPhieuTiepNhanMaTiepNhan(Integer maTiepNhan);

    /** Kiểm tra xem phiếu tiếp nhận đã có phiếu sửa chữa hay chưa (idempotency check) */
    boolean existsByPhieuTiepNhanMaTiepNhan(Integer maTiepNhan);

    /** Lấy danh sách phiếu sửa chữa con trực thuộc phiếu cha */
    List<PhieuSuaChua> findByPhieuChaMaPhieuSuaChua(Integer maPhieuCha);
}
