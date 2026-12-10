import React, { useState, useEffect, useCallback, useMemo } from 'react';
import { useAuth } from '@/hooks/useAuth';
import { BranchResponse } from '@/types/branch.types';
import {
  MaintenanceReminderResponse,
  MaintenanceReminderSummaryResponse,
} from '@/types/maintenance-reminder.types';
import { branchService } from '@/features/branches/services/branch.service';
import { maintenanceReminderService } from '../services/maintenanceReminder.service';
import { Button } from '@/components/common/Button';
import { KpiCard } from '@/features/dashboard/components/KpiCard';
import { EmptyState } from '@/components/common/EmptyState';

const STATUS_BADGE: Record<string, { label: string; bg: string; color: string }> = {
  CHO_NHAC: { label: 'Chờ nhắc', bg: '#eff6ff', color: '#1d4ed8' },
  DA_NHAC: { label: 'Đã nhắc', bg: '#fef3c7', color: '#b45309' },
  DA_DAT_LICH: { label: 'Đã đặt lịch', bg: '#ecfdf5', color: '#047857' },
  QUA_HAN: { label: 'Quá hạn', bg: '#fef2f2', color: '#b91c1c' },
  HOAN_TAT: { label: 'Hoàn tất', bg: '#f0fdf4', color: '#15803d' },
  HUY: { label: 'Đã bỏ qua', bg: '#f1f5f9', color: '#64748b' },
};

export const MaintenanceRemindersPage: React.FC = () => {
  const { user } = useAuth();
  const isAdmin = Boolean(user?.roles?.includes('ROLE_ADMIN'));

  const [reminders, setReminders] = useState<MaintenanceReminderResponse[]>([]);
  const [summary, setSummary] = useState<MaintenanceReminderSummaryResponse | null>(null);
  const [branches, setBranches] = useState<BranchResponse[]>([]);

  const [loading, setLoading] = useState(true);
  const [scanning, setScanning] = useState(false);
  const [busyId, setBusyId] = useState<number | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<string | null>(null);

  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState<string>('ALL');
  const [branchFilter, setBranchFilter] = useState<string>('ALL');

  const fetchData = useCallback(async () => {
    try {
      setLoading(true);
      setError(null);
      const selectedBranchId =
        isAdmin && branchFilter !== 'ALL' ? Number(branchFilter) : undefined;
      const [list, sum] = await Promise.all([
        maintenanceReminderService.getAll({ branchId: selectedBranchId }),
        maintenanceReminderService.getSummary(selectedBranchId),
      ]);
      setReminders(list);
      setSummary(sum);
      if (isAdmin) {
        branchService.getAll().then(setBranches).catch(console.error);
      }
    } catch (err: any) {
      setError(err?.response?.data?.message || 'Không thể tải danh sách nhắc bảo dưỡng');
    } finally {
      setLoading(false);
    }
  }, [isAdmin, branchFilter]);

  useEffect(() => {
    fetchData();
  }, [fetchData]);

  useEffect(() => {
    if (!toast) return;
    const t = setTimeout(() => setToast(null), 4500);
    return () => clearTimeout(t);
  }, [toast]);

  const handleScanAndNotify = async () => {
    try {
      setScanning(true);
      setError(null);
      const selectedBranchId =
        isAdmin && branchFilter !== 'ALL' ? Number(branchFilter) : undefined;
      const res = await maintenanceReminderService.scanAndNotify(selectedBranchId);
      setToast(
        `Đã quét xong: gửi ${res.soThongBaoDaGui} thông báo (${res.soHangMucDaNhac} hạng mục), chuyển quá hạn ${res.soHangMucChuyenQuaHan} mục.`
      );
      await fetchData();
    } catch (err: any) {
      setError(err?.response?.data?.message || 'Quét và gửi nhắc thất bại');
    } finally {
      setScanning(false);
    }
  };

  const handleNotifySingle = async (item: MaintenanceReminderResponse) => {
    try {
      setBusyId(item.maNhac);
      setError(null);
      await maintenanceReminderService.notifySingle(item.maNhac);
      setToast(`Đã gửi thông báo nhắc bảo dưỡng tới xe ${item.bienSo}`);
      await fetchData();
    } catch (err: any) {
      setError(err?.response?.data?.message || 'Gửi thông báo nhắc thất bại');
    } finally {
      setBusyId(null);
    }
  };

  const handleDismiss = async (item: MaintenanceReminderResponse) => {
    if (!window.confirm(`Bỏ qua lịch nhắc "${item.tenHangMuc}" của xe ${item.bienSo}?`)) return;
    try {
      setBusyId(item.maNhac);
      setError(null);
      await maintenanceReminderService.dismiss(item.maNhac);
      setToast(`Đã bỏ qua lịch nhắc #${item.maNhac}`);
      await fetchData();
    } catch (err: any) {
      setError(err?.response?.data?.message || 'Không thể bỏ qua lịch nhắc');
    } finally {
      setBusyId(null);
    }
  };

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    return reminders.filter((item) => {
      if (statusFilter === 'DUE_SOON') {
        if (!item.sapDenHan || item.quaHan) return false;
      } else if (statusFilter !== 'ALL' && item.trangThai !== statusFilter) {
        return false;
      }
      if (!q) return true;
      return (
        (item.bienSo || '').toLowerCase().includes(q) ||
        (item.tenKhachHang || '').toLowerCase().includes(q) ||
        (item.soDienThoaiKhachHang || '').toLowerCase().includes(q) ||
        (item.tenHangMuc || '').toLowerCase().includes(q)
      );
    });
  }, [reminders, search, statusFilter]);

  const formatDate = (iso?: string) => {
    if (!iso) return '—';
    const [y, m, d] = iso.split('-');
    return d && m && y ? `${d}/${m}/${y}` : iso;
  };

  const formatKm = (km?: number) =>
    km != null ? `${km.toLocaleString('vi-VN')} km` : '—';

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      {/* Header */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '12px' }}>
        <div>
          <h2 style={{ margin: 0, fontSize: '1.5rem', fontWeight: 800, color: 'var(--color-primary)' }}>
            Nhắc Bảo Dưỡng Định Kỳ
          </h2>
          <p style={{ margin: '4px 0 0', fontSize: '0.875rem', color: 'var(--color-outline)' }}>
            Theo dõi chu kỳ bảo dưỡng theo phụ tùng/dịch vụ, quét tự động và gửi thông báo nhắc khách hàng
          </p>
        </div>
        <div style={{ display: 'flex', gap: '10px' }}>
          <Button variant="secondary" onClick={fetchData} disabled={loading}>
            <span className="material-symbols-outlined" style={{ fontSize: '18px', marginRight: '6px' }}>refresh</span>
            Làm mới
          </Button>
          <Button variant="primary" onClick={handleScanAndNotify} disabled={scanning}>
            <span className="material-symbols-outlined" style={{ fontSize: '18px', marginRight: '6px' }}>
              notifications_active
            </span>
            {scanning ? 'Đang quét...' : 'Quét & Gửi nhắc ngay'}
          </Button>
        </div>
      </div>

      {toast && (
        <div className="alert alert-success" style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
          <span className="material-symbols-outlined">check_circle</span>
          <span>{toast}</span>
        </div>
      )}
      {error && (
        <div className="alert alert-danger" style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
          <span className="material-symbols-outlined">error</span>
          <span>{error}</span>
        </div>
      )}

      {/* KPI Cards */}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(200px, 1fr))', gap: '16px' }}>
        <KpiCard
          label="Sắp đến hạn (≤ 7 ngày / 500km)"
          value={summary?.sapDenHan ?? 0}
          icon="schedule"
          trend="Cần nhắc sớm"
          colorTheme="orange"
        />
        <KpiCard
          label="Quá hạn cần CSKH"
          value={summary?.quaHan ?? 0}
          icon="warning"
          trend="Liên hệ khách"
          trendUp={false}
          colorTheme="orange"
        />
        <KpiCard
          label="Đã gửi nhắc"
          value={summary?.daNhac ?? 0}
          icon="notifications_active"
          trend="Đã đẩy FCM"
          colorTheme="default"
        />
        <KpiCard
          label="Đã đặt lịch"
          value={summary?.daDatLich ?? 0}
          icon="event_available"
          trend="Đang chờ tiếp nhận"
          colorTheme="green"
        />
      </div>

      {/* Filters */}
      <div
        style={{
          backgroundColor: '#ffffff',
          borderRadius: 'var(--radius-lg)',
          border: '1px solid var(--color-border)',
          padding: '16px',
          display: 'flex',
          gap: '12px',
          flexWrap: 'wrap',
          alignItems: 'center',
        }}
      >
        <input
          type="text"
          className="form-control"
          placeholder="Tìm theo biển số, khách hàng, SĐT, phụ tùng/dịch vụ..."
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          style={{ flex: '1 1 280px', margin: 0 }}
        />
        <select
          className="form-control"
          value={statusFilter}
          onChange={(e) => setStatusFilter(e.target.value)}
          style={{ width: '210px', margin: 0 }}
        >
          <option value="ALL">Tất cả trạng thái</option>
          <option value="DUE_SOON">Sắp đến hạn</option>
          <option value="CHO_NHAC">Chờ nhắc</option>
          <option value="DA_NHAC">Đã nhắc</option>
          <option value="QUA_HAN">Quá hạn</option>
          <option value="DA_DAT_LICH">Đã đặt lịch</option>
          <option value="HOAN_TAT">Hoàn tất</option>
          <option value="HUY">Đã bỏ qua</option>
        </select>
        {isAdmin && (
          <select
            className="form-control"
            value={branchFilter}
            onChange={(e) => setBranchFilter(e.target.value)}
            style={{ width: '220px', margin: 0 }}
          >
            <option value="ALL">Tất cả chi nhánh</option>
            {branches.map((b) => (
              <option key={b.maChiNhanh} value={b.maChiNhanh}>
                {b.tenChiNhanh}
              </option>
            ))}
          </select>
        )}
      </div>

      {/* Table */}
      <div
        style={{
          backgroundColor: '#ffffff',
          borderRadius: 'var(--radius-lg)',
          border: '1px solid var(--color-border)',
          overflow: 'hidden',
          boxShadow: 'var(--shadow-sm)',
        }}
      >
        {loading ? (
          <div style={{ padding: '40px', textAlign: 'center', color: 'var(--color-outline)' }}>
            Đang tải dữ liệu nhắc bảo dưỡng...
          </div>
        ) : filtered.length === 0 ? (
          <EmptyState
            title="Chưa có lịch nhắc bảo dưỡng phù hợp"
            description="Lịch nhắc sẽ tự động tạo sau khi bàn giao xe cho các phụ tùng hoặc dịch vụ có thiết lập chu kỳ bảo dưỡng."
          />
        ) : (
          <div style={{ overflowX: 'auto' }}>
            <table className="data-table" style={{ width: '100%' }}>
              <thead>
                <tr>
                  <th>Xe & Khách hàng</th>
                  <th>Hạng mục nhắc</th>
                  <th>Chi nhánh</th>
                  <th>Ngày dự kiến</th>
                  <th>Mốc Km / Hiện tại</th>
                  <th>Trạng thái</th>
                  <th style={{ textAlign: 'right' }}>Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {filtered.map((item) => {
                  const badge = STATUS_BADGE[item.trangThai] || {
                    label: item.trangThai,
                    bg: '#f1f5f9',
                    color: '#334155',
                  };
                  const canAct = item.trangThai !== 'HOAN_TAT' && item.trangThai !== 'HUY';
                  return (
                    <tr key={item.maNhac}>
                      <td>
                        <div style={{ fontWeight: 700, color: 'var(--color-primary)' }}>
                          {item.bienSo} {item.tenXe ? `· ${item.tenXe}` : ''}
                        </div>
                        <div style={{ fontSize: '0.8rem', color: 'var(--color-outline)' }}>
                          {item.tenKhachHang || '—'} {item.soDienThoaiKhachHang ? `· ${item.soDienThoaiKhachHang}` : ''}
                        </div>
                      </td>
                      <td>
                        <div style={{ fontWeight: 600 }}>{item.tenHangMuc}</div>
                        <span
                          style={{
                            fontSize: '0.7rem',
                            padding: '2px 7px',
                            borderRadius: '999px',
                            backgroundColor: item.nguonChuKy === 'PHU_TUNG' ? '#ecfeff' : '#f5f3ff',
                            color: item.nguonChuKy === 'PHU_TUNG' ? '#0e7490' : '#6d28d9',
                            fontWeight: 600,
                          }}
                        >
                          {item.nguonChuKy === 'PHU_TUNG' ? 'Theo phụ tùng' : 'Theo dịch vụ'}
                        </span>
                      </td>
                      <td>{item.tenChiNhanh || '—'}</td>
                      <td>
                        <div
                          style={{
                            fontWeight: 600,
                            color: item.quaHan ? '#b91c1c' : item.sapDenHan ? '#b45309' : 'inherit',
                          }}
                        >
                          {formatDate(item.ngayDuKien)}
                        </div>
                        {item.soNgayConLai != null && canAct && (
                          <div style={{ fontSize: '0.75rem', color: 'var(--color-outline)' }}>
                            {item.soNgayConLai < 0
                              ? `Quá ${Math.abs(item.soNgayConLai)} ngày`
                              : `Còn ${item.soNgayConLai} ngày`}
                          </div>
                        )}
                      </td>
                      <td>
                        <div>{formatKm(item.kmDuKien)}</div>
                        <div style={{ fontSize: '0.75rem', color: 'var(--color-outline)' }}>
                          Hiện tại: {formatKm(item.soKmHienTai)}
                        </div>
                      </td>
                      <td>
                        <span
                          style={{
                            display: 'inline-block',
                            padding: '4px 10px',
                            borderRadius: '999px',
                            fontSize: '0.75rem',
                            fontWeight: 700,
                            backgroundColor: badge.bg,
                            color: badge.color,
                          }}
                        >
                          {badge.label}
                        </span>
                        {item.maDatLich && (
                          <div style={{ fontSize: '0.72rem', color: '#047857', marginTop: '2px' }}>
                            Lịch #{item.maDatLich}
                          </div>
                        )}
                      </td>
                      <td style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                        {canAct ? (
                          <div style={{ display: 'inline-flex', gap: '6px' }}>
                            <Button
                              variant="secondary"
                              disabled={busyId === item.maNhac}
                              onClick={() => handleNotifySingle(item)}
                              style={{ padding: '4px 10px', fontSize: '0.78rem' }}
                            >
                              Gửi nhắc
                            </Button>
                            <Button
                              variant="secondary"
                              disabled={busyId === item.maNhac}
                              onClick={() => handleDismiss(item)}
                              style={{ padding: '4px 10px', fontSize: '0.78rem', color: '#dc2626' }}
                            >
                              Bỏ qua
                            </Button>
                          </div>
                        ) : (
                          <span style={{ fontSize: '0.8rem', color: 'var(--color-outline)' }}>—</span>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};
