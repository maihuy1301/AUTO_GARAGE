import { apiClient } from '@/lib/api/client';
import { API_ENDPOINTS } from '@/lib/api/endpoints';
import { ApiResponse } from '@/types/api.types';

export interface RepairProgressPhoto {
  id: number;
  orderId: number;
  description: string | null;
  recordedAt: string;
  sharedWithCustomer: boolean;
  technicianName: string | null;
  canManage: boolean;
}

export const repairProgressPhotosService = {
  async list(orderId: number, signal: AbortSignal): Promise<RepairProgressPhoto[]> {
    const response = await apiClient.get<ApiResponse<RepairProgressPhoto[]>>(
      `${API_ENDPOINTS.REPAIR_PROGRESS_PHOTOS}/orders/${orderId}`,
      { signal },
    );
    return response.data.data;
  },

  async download(orderId: number, photoId: number, signal: AbortSignal): Promise<Blob> {
    const response = await apiClient.get<Blob>(
      `${API_ENDPOINTS.REPAIR_PROGRESS_PHOTOS}/orders/${orderId}/${photoId}/content`,
      { responseType: 'blob', signal },
    );
    return response.data;
  },

  async changeVisibility(photo: RepairProgressPhoto, sharedWithCustomer: boolean): Promise<void> {
    await apiClient.patch(`${API_ENDPOINTS.REPAIR_PROGRESS_PHOTOS}/orders/${photo.orderId}/${photo.id}/visibility`, {
      sharedWithCustomer,
    });
  },

  async remove(photo: RepairProgressPhoto): Promise<void> {
    await apiClient.delete(`${API_ENDPOINTS.REPAIR_PROGRESS_PHOTOS}/orders/${photo.orderId}/${photo.id}`);
  },
};
