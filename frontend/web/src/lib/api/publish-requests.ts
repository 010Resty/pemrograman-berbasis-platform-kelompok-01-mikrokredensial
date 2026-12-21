import { apiRequest } from './backend';
import { getAccessToken, handlePrivateRequestError } from '$lib/stores/auth.svelte';

function req<T>(path: string, options: { method?: string; body?: unknown } = {}): Promise<T> {
	return apiRequest<T>(path, { ...options, token: getAccessToken() }).catch(async (e: unknown) => {
		await handlePrivateRequestError(e);
		throw e;
	});
}

export interface PublishRequest {
	id: number;
	courseId: number;
	courseTitle: string;
	courseStatus: string;
	requestedBy?: number | null;
	requesterName?: string | null;
	note: string | null;
	status: 'pending' | 'approved' | 'rejected';
	decidedBy?: number | null;
	decidedNote: string | null;
	seenAt: string | null;
	createdAt: string;
	decidedAt: string | null;
}

/** Instruktur: minta kursus draft-nya diterbitkan (satu antrean pending per kursus). */
export async function requestCoursePublish(
	courseId: number,
	input: { note?: string } = {}
): Promise<PublishRequest> {
	return req(`/instructor/courses/${courseId}/publish-request`, { method: 'POST', body: input });
}

/** Instruktur: riwayat pengajuan penerbitan milik sendiri. */
export async function fetchMyPublishRequests(): Promise<PublishRequest[]> {
	return req('/instructor/publish-requests');
}

/** Instruktur: tandai semua keputusan penerbitan sudah dibaca. */
export async function markPublishRequestsSeen(): Promise<{ seen: number }> {
	return req('/instructor/publish-requests/seen', { method: 'POST' });
}

/** Admin: antrean pengajuan penerbitan (filter status opsional). */
export async function fetchAdminPublishRequests(
	status?: 'pending' | 'approved' | 'rejected'
): Promise<PublishRequest[]> {
	return req(`/admin/publish-requests${status ? `?status=${status}` : ''}`);
}

/** Admin: setujui — pengajuan approved + kursus langsung terbit. */
export async function approvePublishRequest(id: number): Promise<PublishRequest> {
	return req(`/admin/publish-requests/${id}/approve`, { method: 'POST' });
}

/** Admin: tolak — alasan wajib; kursus tetap draft. */
export async function rejectPublishRequest(id: number, note: string): Promise<PublishRequest> {
	return req(`/admin/publish-requests/${id}/reject`, { method: 'POST', body: { note } });
}
