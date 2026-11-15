export interface VehicleItem {
  maXe: number;
  maKhachHang?: number;
  tenChuXe?: string;
  bienSo: string;
  maHangXe?: number | null;
  tenHangXe?: string;
  maModel?: number | null;
  tenModel?: string;
  hangXe?: string; // Tương thích ngược nếu có
  model?: string;  // Tương thích ngược nếu có
  namSanXuat?: number;
  mauXe?: string;
  soVIN?: string;
  soKmHienTai?: number;
  trangThai?: boolean;
  ngayTao?: string;
}

export type VehicleResponse = VehicleItem;

export interface CreateVehicleRequest {
  hangXeNhapTay?: string;
  dongXeNhapTay?: string;
  maKhachHang?: number;
  bienSo: string;
  maHangXe?: number;
  maModel?: number;
  namSanXuat?: number;
  mauXe?: string;
  soVIN?: string;
  soKmHienTai?: number;
}

export interface UpdateVehicleRequest {
  hangXeNhapTay?: string;
  dongXeNhapTay?: string;
  maHangXe?: number | null;
  maModel?: number | null;
  namSanXuat?: number;
  mauXe?: string;
  soVIN?: string;
  soKmHienTai?: number;
}
