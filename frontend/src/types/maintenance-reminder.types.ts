export type MaintenanceReminderStatus =
  | 'CHO_NHAC'
  | 'DA_NHAC'
  | 'DA_DAT_LICH'
  | 'QUA_HAN'
  | 'HOAN_TAT'
  | 'HUY';

export interface MaintenanceReminderResponse {
  maNhac: number;
  maXe: number;
  bienSo: string;
  tenXe: string;
  soKmHienTai?: number;
  maKhachHang?: number;
  tenKhachHang?: string;
  soDienThoaiKhachHang?: string;
  maChiNhanh?: number;
  tenChiNhanh?: string;
  maDichVu?: number;
  tenDichVu?: string;
  maPhuTung?: number;
  tenPhuTung?: string;
  maPhieuSuaChua?: number;
  maDatLich?: number;
  tenHangMuc: string;
  nguonChuKy: 'PHU_TUNG' | 'DICH_VU';
  ngayDuKien?: string;
  kmDuKien?: number;
  trangThai: MaintenanceReminderStatus;
  daGuiThongBao: boolean;
  sapDenHan: boolean;
  quaHan: boolean;
  soNgayConLai?: number;
  soKmConLai?: number;
  ngayTao?: string;
  ngayGuiThongBao?: string;
}

export interface MaintenanceReminderSummaryResponse {
  tongSo: number;
  choNhac: number;
  sapDenHan: number;
  daNhac: number;
  quaHan: number;
  daDatLich: number;
  hoanTat: number;
}

export interface MaintenanceReminderScanResponse {
  soThongBaoDaGui: number;
  soHangMucDaNhac: number;
  soHangMucChuyenQuaHan: number;
}
