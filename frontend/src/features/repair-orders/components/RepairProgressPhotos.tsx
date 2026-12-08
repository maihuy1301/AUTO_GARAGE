import { useEffect, useRef, useState } from 'react';
import { RepairProgressPhoto, repairProgressPhotosService } from '../services/repairProgressPhotos.service';
import './repair-progress-photos.css';

function ProgressPhoto({ photo, onChanged }: { photo: RepairProgressPhoto; onChanged: () => void }) {
  const [url, setUrl] = useState<string>();
  const [failed, setFailed] = useState(false);
  const [attempt, setAttempt] = useState(0);
  const [saving, setSaving] = useState(false);
  const [actionError, setActionError] = useState<string>();
  const preview = useRef<HTMLDialogElement>(null);
  const { id, orderId, description, sharedWithCustomer, technicianName, recordedAt } = photo;
  const recordedTime = new Date(recordedAt).toLocaleString('vi-VN');
  const alt = description || 'Ảnh tiến độ sửa chữa';

  useEffect(() => {
    const request = new AbortController();
    let objectUrl: string | undefined;
    repairProgressPhotosService.download(orderId, id, request.signal).then(blob => {
      if (request.signal.aborted) return;
      objectUrl = URL.createObjectURL(blob);
      setUrl(objectUrl);
    }).catch(() => {
      if (!request.signal.aborted) setFailed(true);
    });
    return () => {
      request.abort();
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  }, [orderId, id, attempt]);

  async function changePhoto(remove: boolean) {
    const warning = remove
      ? 'Xóa ảnh này khỏi lệnh sửa chữa? Không thể khôi phục ảnh đã xóa.'
      : sharedWithCustomer
        ? 'Gỡ chia sẻ ảnh này với khách? Ảnh sẽ được giữ nội bộ.'
        : 'Chia sẻ ảnh và ghi chú với khách hàng?';
    if (!window.confirm(warning)) return;
    setSaving(true);
    setActionError(undefined);
    try {
      if (remove) {
        await repairProgressPhotosService.remove(photo);
      } else {
        await repairProgressPhotosService.changeVisibility(photo, !sharedWithCustomer);
      }
      onChanged();
    } catch (error) {
      setActionError(error instanceof Error ? error.message : 'Không thể cập nhật ảnh. Vui lòng thử lại.');
    } finally {
      setSaving(false);
    }
  }

  return (
    <article className="repair-progress-photo">
      {url ? (
        <button type="button" className="repair-progress-photo-preview" onClick={() => preview.current?.showModal()}
          aria-label={`Phóng to: ${alt}`}>
          <img src={url} alt={alt} />
        </button>
      ) : (
        <div className="repair-progress-photo-placeholder">
          {failed ? <button type="button" className="btn btn-secondary" onClick={() => {
            setFailed(false);
            setAttempt(value => value + 1);
          }}>Tải lại ảnh</button> : (
            <span className="repair-progress-photo-loading" role="status">
              <span className="repair-progress-photo-spinner" aria-hidden="true" /> Đang tải ảnh…
            </span>
          )}
        </div>
      )}
      <div className="repair-progress-photo-info">
        <strong>{sharedWithCustomer ? 'Đã gửi cho khách' : 'Nội bộ'}</strong>
        {description && <p>{description}</p>}
        <small>{[recordedTime, technicianName].filter(Boolean).join(' · ')}</small>
        {photo.canManage && (
          <div className="repair-progress-photo-actions">
            <button type="button" className="btn btn-secondary" disabled={saving} onClick={() => void changePhoto(false)}>
              {sharedWithCustomer ? 'Gỡ chia sẻ' : 'Gửi cho khách'}
            </button>
            <button type="button" className="btn btn-secondary" disabled={saving} onClick={() => void changePhoto(true)}>
              Xóa ảnh
            </button>
            {saving && <span role="status">Đang cập nhật…</span>}
          </div>
        )}
        {actionError && <p role="alert">{actionError}</p>}
      </div>
      {url && (
        <dialog ref={preview} className="repair-progress-photo-dialog" aria-label="Ảnh tiến độ sửa chữa">
          <button type="button" className="btn btn-secondary" onClick={() => preview.current?.close()}>Đóng</button>
          <img src={url} alt={alt} />
        </dialog>
      )}
    </article>
  );
}

export function RepairProgressPhotos({ orderId }: { orderId: number }) {
  const [photos, setPhotos] = useState<RepairProgressPhoto[]>();
  const [failed, setFailed] = useState(false);
  const [loading, setLoading] = useState(true);
  const [attempt, setAttempt] = useState(0);
  const [visible, setVisible] = useState(12);

  useEffect(() => {
    const request = new AbortController();
    let fetching = false;
    async function load(interactive: boolean) {
      if (fetching) return;
      fetching = true;
      try {
        const result = await repairProgressPhotosService.list(orderId, request.signal);
        if (!request.signal.aborted) {
          setPhotos(result);
          setFailed(false);
        }
      } catch {
        if (interactive && !request.signal.aborted) setFailed(true);
      } finally {
        fetching = false;
        if (interactive && !request.signal.aborted) setLoading(false);
      }
    }
    void load(true);
    const timer = window.setInterval(() => {
      if (document.visibilityState === 'visible') void load(false);
    }, 5000);
    return () => {
      window.clearInterval(timer);
      request.abort();
    };
  }, [orderId, attempt]);

  function refresh() {
    setLoading(true);
    setFailed(false);
    setAttempt(value => value + 1);
  }

  return (
    <>
      <div className="repair-progress-photo-toolbar">
        <button type="button" className="btn btn-secondary" disabled={loading} onClick={refresh}>Làm mới ảnh</button>
        {loading && (
          <span className="repair-progress-photo-loading" role="status">
            <span className="repair-progress-photo-spinner" aria-hidden="true" /> Đang tải danh sách ảnh…
          </span>
        )}
      </div>
      {failed && <p role="alert">Không thể tải danh sách ảnh tiến độ. Hãy bấm Làm mới ảnh để thử lại.</p>}
      {!loading && !failed && photos?.length === 0 && <p>Chưa có ảnh tiến độ cho lệnh này.</p>}
      <div className="repair-progress-photo-grid">
        {photos?.slice(0, visible).map(photo => <ProgressPhoto key={photo.id} photo={photo} onChanged={refresh} />)}
      </div>
      {photos && visible < photos.length && (
        <button type="button" className="btn btn-secondary" onClick={() => setVisible(count => count + 12)}>
          Xem thêm ảnh
        </button>
      )}
    </>
  );
}
