import { apiClient } from '@/lib/api/client';
import { API_ENDPOINTS } from '@/lib/api/endpoints';
import { ApiResponse } from '@/types/api.types';
import {
  MaintenanceReminderResponse,
  MaintenanceReminderScanResponse,
  MaintenanceReminderSummaryResponse,
} from '@/types/maintenance-reminder.types';

export const maintenanceReminderService = {
  getAll: async (params?: {
    vehicleId?: number;
    status?: string;
    branchId?: number;
    dueWithinDays?: number;
  }): Promise<MaintenanceReminderResponse[]> => {
    const response = await apiClient.get<ApiResponse<MaintenanceReminderResponse[]>>(
      API_ENDPOINTS.MAINTENANCE_REMINDERS,
      { params }
    );
    return response.data.data || [];
  },

  getSummary: async (branchId?: number): Promise<MaintenanceReminderSummaryResponse> => {
    const response = await apiClient.get<ApiResponse<MaintenanceReminderSummaryResponse>>(
      `${API_ENDPOINTS.MAINTENANCE_REMINDERS}/summary`,
      { params: branchId ? { branchId } : undefined }
    );
    return response.data.data;
  },

  scanAndNotify: async (branchId?: number): Promise<MaintenanceReminderScanResponse> => {
    const response = await apiClient.post<ApiResponse<MaintenanceReminderScanResponse>>(
      `${API_ENDPOINTS.MAINTENANCE_REMINDERS}/scan-and-notify`,
      null,
      { params: branchId ? { branchId } : undefined }
    );
    return response.data.data;
  },

  notifySingle: async (id: number): Promise<MaintenanceReminderResponse> => {
    const response = await apiClient.post<ApiResponse<MaintenanceReminderResponse>>(
      `${API_ENDPOINTS.MAINTENANCE_REMINDERS}/${id}/notify`
    );
    return response.data.data;
  },

  dismiss: async (id: number): Promise<MaintenanceReminderResponse> => {
    const response = await apiClient.patch<ApiResponse<MaintenanceReminderResponse>>(
      `${API_ENDPOINTS.MAINTENANCE_REMINDERS}/${id}/dismiss`
    );
    return response.data.data;
  },
};
