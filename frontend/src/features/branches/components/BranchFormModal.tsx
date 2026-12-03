import React, { useState, useEffect, useRef } from 'react';
import {
  BranchResponse,
  CreateBranchRequest,
  UpdateBranchRequest,
} from '@/types/branch.types';
import { Button } from '@/components/common/Button';

interface BranchFormModalProps {
  branch: BranchResponse | null;
  isOpen: boolean;
  onClose: () => void;
  onSubmit: (
    payload: CreateBranchRequest | UpdateBranchRequest,
    isEdit: boolean
  ) => Promise<void>;
}

export const BranchFormModal: React.FC<BranchFormModalProps> = ({
  branch,
  isOpen,
  onClose,
  onSubmit,
}) => {
  const isEdit = !!branch;

  const [tenChiNhanh, setTenChiNhanh] = useState<string>('');
  const [diaChi, setDiaChi] = useState<string>('');
  const [soDienThoai, setSoDienThoai] = useState<string>('');
  const [email, setEmail] = useState<string>('');
  const [trangThai, setTrangThai] = useState<boolean>(true);
  const [latitude, setLatitude] = useState('');
  const [longitude, setLongitude] = useState('');
  const [confirmCoordinates, setConfirmCoordinates] = useState(false);
  const [locating, setLocating] = useState(false);
  const [locationError, setLocationError] = useState<string | null>(null);
  const locationRequest = useRef(0);

  const [formErrors, setFormErrors] = useState<Record<string, string>>({});
  const [isSubmitting, setIsSubmitting] = useState<boolean>(false);
  const [serverError, setServerError] = useState<string | null>(null);

  useEffect(() => {
    setLatitude(branch?.latitude == null ? '' : String(branch.latitude));
    setLongitude(branch?.longitude == null ? '' : String(branch.longitude));
    setConfirmCoordinates(false);
    setLocating(false);
    setLocationError(null);
    if (branch) {
      setTenChiNhanh(branch.tenChiNhanh || '');
      setDiaChi(branch.diaChi || '');
      setSoDienThoai(branch.soDienThoai || '');
      setEmail(branch.email || '');
      setTrangThai(branch.trangThai ?? true);
    } else {
      setTenChiNhanh('');
      setDiaChi('');
      setSoDienThoai('');
      setEmail('');
      setTrangThai(true);
    }
    setFormErrors({});
    setServerError(null);
    return () => { locationRequest.current += 1; };
  }, [branch, isOpen]);

  if (!isOpen) return null;

  const hasPoint = latitude.trim() !== '' && longitude.trim() !== '' &&
    Number.isFinite(Number(latitude)) && Number.isFinite(Number(longitude)) &&
    Math.abs(Number(latitude)) <= 90 && Math.abs(Number(longitude)) <= 180;
  const keepingPointAtNewAddress = branch?.latitude != null && branch.longitude != null &&
    diaChi.trim() !== branch.diaChi?.trim() &&
    Number(latitude) === branch.latitude && Number(longitude) === branch.longitude &&
    latitude.trim() !== '' && longitude.trim() !== '';

  const getCurrentPosition = () => {
    if (!navigator.geolocation || !window.isSecureContext) {
      setLocationError('Hãy mở bằng HTTPS hoặc localhost để lấy vị trí, hoặc nhập tọa độ thủ công.');
      return;
    }
    const request = ++locationRequest.current;
    setLocating(true);
    setLocationError(null);
    navigator.geolocation.getCurrentPosition(
      ({ coords }) => {
        if (request !== locationRequest.current) return;
        setLatitude(String(coords.latitude));
        setLongitude(String(coords.longitude));
        setConfirmCoordinates(false);
        setLocating(false);
      },
      (error) => {
        if (request !== locationRequest.current) return;
        setLocationError(error.code === 1
          ? 'Bạn chưa cho phép lấy vị trí. Hãy cấp quyền hoặc nhập tọa độ thủ công.'
          : 'Chưa lấy được vị trí. Hãy thử lại hoặc nhập tọa độ thủ công.');
        setLocating(false);
      },
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 },
    );
  };

  const validate = (): boolean => {
    const errors: Record<string, string> = {};

    if (!tenChiNhanh.trim()) {
      errors.tenChiNhanh = 'Tên chi nhánh không được để trống';
    } else if (tenChiNhanh.length > 150) {
      errors.tenChiNhanh = 'Tên chi nhánh tối đa 150 ký tự';
    }

    if (!diaChi.trim()) {
      errors.diaChi = 'Địa chỉ không được để trống';
    } else if (diaChi.length > 255) {
      errors.diaChi = 'Địa chỉ tối đa 255 ký tự';
    }

    if (soDienThoai && soDienThoai.length > 20) {
      errors.soDienThoai = 'Số điện thoại tối đa 20 ký tự';
    }

    if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      errors.email = 'Email không hợp lệ';
    }

    if ((latitude.trim() !== '' || longitude.trim() !== '') && !hasPoint) {
      errors.coordinates = 'Nhập đủ vĩ độ từ -90 đến 90 và kinh độ từ -180 đến 180, hoặc để trống cả hai.';
    }
    if (keepingPointAtNewAddress && !confirmCoordinates) {
      errors.coordinates = 'Hãy xác nhận ghim cũ vẫn đúng, nhập vị trí mới hoặc xóa tọa độ.';
    }
    setFormErrors(errors);
    return Object.keys(errors).length === 0;
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (locating || isSubmitting) return;
    if (!validate()) return;

    try {
      setIsSubmitting(true);
      setServerError(null);

      const payload: CreateBranchRequest | UpdateBranchRequest = {
        tenChiNhanh: tenChiNhanh.trim(),
        diaChi: diaChi.trim(),
        soDienThoai: soDienThoai.trim() || undefined,
        email: email.trim() || undefined,
        trangThai,
        latitude: latitude.trim() === '' ? null : Number(latitude),
        longitude: longitude.trim() === '' ? null : Number(longitude),
        ...(isEdit ? { confirmExistingCoordinates: confirmCoordinates } : {}),
      };

      await onSubmit(payload, isEdit);
      onClose();
    } catch (err: unknown) {
      if (err && typeof err === 'object' && 'message' in err) {
        setServerError((err as { message: string }).message);
      } else {
        setServerError('Không thể lưu thông tin chi nhánh. Vui lòng thử lại.');
      }
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-container" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div className="modal-title">
            <span className="material-symbols-outlined" style={{ color: 'var(--primary)' }}>
              {isEdit ? 'edit_location_alt' : 'add_business'}
            </span>
            <span>{isEdit ? `Chỉnh sửa chi nhánh #${branch?.maChiNhanh}` : 'Thêm chi nhánh mới'}</span>
          </div>
          <button className="modal-close-btn" onClick={onClose} aria-label="Đóng">
            <span className="material-symbols-outlined">close</span>
          </button>
        </div>

        <form onSubmit={handleSubmit}>
          <div className="modal-body">
            {serverError && (
              <div className="alert alert-danger" style={{ marginBottom: '16px' }}>
                <span className="material-symbols-outlined">error</span>
                <span>{serverError}</span>
              </div>
            )}

            <div className="form-group" style={{ marginBottom: '16px' }}>
              <label className="form-label" htmlFor="tenChiNhanh">
                Tên chi nhánh <span style={{ color: 'var(--danger)' }}>*</span>
              </label>
              <input
                id="tenChiNhanh"
                type="text"
                className={`form-input ${formErrors.tenChiNhanh ? 'input-error' : ''}`}
                placeholder="VD: Garage Central Chi Nhánh Quận 1"
                value={tenChiNhanh}
                onChange={(e) => setTenChiNhanh(e.target.value)}
                disabled={isSubmitting}
              />
              {formErrors.tenChiNhanh && (
                <span className="form-error" style={{ color: 'var(--danger)', fontSize: '0.8rem' }}>
                  {formErrors.tenChiNhanh}
                </span>
              )}
            </div>

            <div className="form-group" style={{ marginBottom: '16px' }}>
              <label className="form-label" htmlFor="diaChi">
                Địa chỉ <span style={{ color: 'var(--danger)' }}>*</span>
              </label>
              <input
                id="diaChi"
                type="text"
                className={`form-input ${formErrors.diaChi ? 'input-error' : ''}`}
                placeholder="VD: 123 Nguyễn Văn Cừ, Phường 4, Quận 5, TP.HCM"
                value={diaChi}
                onChange={(e) => setDiaChi(e.target.value)}
                disabled={isSubmitting}
              />
              {formErrors.diaChi && (
                <span className="form-error" style={{ color: 'var(--danger)', fontSize: '0.8rem' }}>
                  {formErrors.diaChi}
                </span>
              )}
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(200px, 1fr))', gap: '16px', marginBottom: '16px' }}>
              <div className="form-group">
                <label className="form-label" htmlFor="soDienThoai">
                  Số điện thoại
                </label>
                <input
                  id="soDienThoai"
                  type="text"
                  className={`form-input ${formErrors.soDienThoai ? 'input-error' : ''}`}
                  placeholder="VD: 02838123456"
                  value={soDienThoai}
                  onChange={(e) => setSoDienThoai(e.target.value)}
                  disabled={isSubmitting}
                />
                {formErrors.soDienThoai && (
                  <span className="form-error" style={{ color: 'var(--danger)', fontSize: '0.8rem' }}>
                    {formErrors.soDienThoai}
                  </span>
                )}
              </div>

              <div className="form-group">
                <label className="form-label" htmlFor="email">
                  Email
                </label>
                <input
                  id="email"
                  type="email"
                  className={`form-input ${formErrors.email ? 'input-error' : ''}`}
                  placeholder="VD: branch1@garage.com"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  disabled={isSubmitting}
                />
                {formErrors.email && (
                  <span className="form-error" style={{ color: 'var(--danger)', fontSize: '0.8rem' }}>
                    {formErrors.email}
                  </span>
                )}
              </div>
            </div>

            <fieldset disabled={isSubmitting || locating} style={{ border: '1px solid var(--border-color, #c5c5d3)', borderRadius: 8, padding: 16, marginBottom: 16 }}>
              <legend>Vị trí trên bản đồ</legend>
              <p>Ghim tại lối xe đi vào garage để khách tìm đường chính xác.</p>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(160px, 1fr))', gap: 12 }}>
                <div className="form-group">
                  <label className="form-label" htmlFor="branch-latitude">Vĩ độ</label>
                  <input id="branch-latitude" className="form-input" type="number" step="any" min="-90" max="90"
                    value={latitude} onChange={(e) => { setLatitude(e.target.value); setConfirmCoordinates(false); }} />
                </div>
                <div className="form-group">
                  <label className="form-label" htmlFor="branch-longitude">Kinh độ</label>
                  <input id="branch-longitude" className="form-input" type="number" step="any" min="-180" max="180"
                    value={longitude} onChange={(e) => { setLongitude(e.target.value); setConfirmCoordinates(false); }} />
                </div>
              </div>
              <p>Chỉ dùng vị trí hiện tại khi bạn đang ở đúng chi nhánh.</p>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                <button type="button" className="btn btn-secondary" onClick={getCurrentPosition}>
                  {locating ? 'Đang lấy vị trí…' : 'Lấy vị trí hiện tại'}
                </button>
                {hasPoint && <a className="btn btn-secondary" target="_blank" rel="noopener noreferrer"
                  href={`https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(latitude + ',' + longitude)}`}>
                  Xem ghim Google Maps
                </a>}
                <button type="button" className="btn btn-ghost" onClick={() => {
                  setLatitude(''); setLongitude(''); setConfirmCoordinates(false);
                }}>Xóa tọa độ</button>
              </div>
              {keepingPointAtNewAddress && <label style={{ display: 'block', marginTop: 12 }}>
                <input type="checkbox" checked={confirmCoordinates} onChange={(e) => setConfirmCoordinates(e.target.checked)} />
                {' '}Tôi đã kiểm tra ghim cũ vẫn đúng với địa chỉ mới
              </label>}
              {locationError && <p role="alert" className="form-error">{locationError}</p>}
              {formErrors.coordinates && <p role="alert" className="form-error">{formErrors.coordinates}</p>}
            </fieldset>
            <div className="form-group">
              <label className="form-label" style={{ display: 'flex', alignItems: 'center', gap: '8px', cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={trangThai}
                  onChange={(e) => setTrangThai(e.target.checked)}
                  disabled={isSubmitting}
                  style={{ width: '16px', height: '16px' }}
                />
                <span>Kích hoạt chi nhánh ngay sau khi lưu</span>
              </label>
            </div>
          </div>

          <div className="modal-footer">
            <button type="button" className="btn btn-ghost" onClick={onClose} disabled={isSubmitting}>
              Hủy
            </button>
            <Button variant="primary" type="submit" isLoading={isSubmitting} disabled={locating}>
              <span className="material-symbols-outlined" style={{ fontSize: '18px' }}>
                {isEdit ? 'save' : 'add'}
              </span>
              <span>{isEdit ? 'Lưu thay đổi' : 'Tạo chi nhánh'}</span>
            </Button>
          </div>
        </form>
      </div>
    </div>
  );
};
