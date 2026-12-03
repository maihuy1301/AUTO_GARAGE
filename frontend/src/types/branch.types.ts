export interface BranchResponse {
  maChiNhanh: number;
  tenChiNhanh: string;
  diaChi?: string;
  soDienThoai?: string;
  email?: string;
  trangThai?: boolean;
  ngayTao?: string;
  latitude?: number | null;
  longitude?: number | null;
}

export interface CreateBranchRequest {
  latitude?: number | null;
  longitude?: number | null;
  tenChiNhanh: string;
  diaChi: string;
  soDienThoai?: string;
  email?: string;
  trangThai?: boolean;
}

export interface UpdateBranchRequest {
  latitude?: number | null;
  longitude?: number | null;
  confirmExistingCoordinates?: boolean;
  tenChiNhanh: string;
  diaChi: string;
  soDienThoai?: string;
  email?: string;
  trangThai?: boolean;
}

export interface UpdateBranchStatusRequest {
  trangThai: boolean;
}

export type BranchItem = BranchResponse;
