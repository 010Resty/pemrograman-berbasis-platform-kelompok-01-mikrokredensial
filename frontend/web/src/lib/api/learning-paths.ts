import { apiRequest } from './backend';
import { cachedGet, invalidateCache } from './cache';
import { getAccessToken, handlePrivateRequestError } from '$lib/stores/auth.svelte';

function req<T>(path: string, options: { method?: string; body?: unknown } = {}): Promise<T> {
	return apiRequest<T>(path, { ...options, token: getAccessToken() }).catch(async (e: unknown) => {
		await handlePrivateRequestError(e);
		throw e;
	});
}

export interface PathSummary {
	id: number;
	slug: string;
	title: string;
	description: string | null;
	coverImage: string | null;
	status: 'draft' | 'published' | 'archived';
	version: number;
	builderMode: 'legacy' | 'staged';
	publishedAt: string | null;
	priceLabel: string;
	priceNominal: number;
}

export interface PathNode {
	id: number;
	pathId: number;
	courseId: number;
	nodeKey: string;
	isStart: boolean;
	isRequired: boolean;
	position: number;
}

export interface PathEdge {
	id: number;
	pathId: number;
	fromNodeId: number;
	toNodeId: number;
	kind: 'requires' | 'branch' | 'converge';
	dependency: 'ALL' | 'ANY';
	branchGroupId: number | null;
}

export interface PathGroup {
	id: number;
	pathId: number;
	key: string;
	title: string;
	description: string | null;
}

export interface PathOption {
	id: number;
	groupId: number;
	fromNodeId: number;
	entryNodeId: number;
	title: string;
	position: number;
}

export async function fetchPaths(): Promise<{ paths: PathSummary[] }> {
	// Anonim: cache 60 dtk agar SSR/hydration berulang tidak menembus limiter publik.
	// Bertoken: selalu segar (admin melihat draft juga).
	if (getAccessToken()) return req('/learning-paths');
	return cachedGet('paths:public', 60_000, () => req('/learning-paths'));
}

export async function fetchPathDetail(id: number): Promise<{
	path: PathSummary;
	nodes: PathNode[];
	edges: PathEdge[];
	groups: PathGroup[];
	options: PathOption[];
	/** Jumlah enrollment Path (konteks admin sebelum pulihkan arsip). */
	enrollmentCount?: number;
}> {
	return req(`/learning-paths/${id}`);
}

export async function createPath(input: { slug: string; title: string; description?: string; coverImage?: string; priceNominal?: number; builderMode?: 'legacy' | 'staged' }): Promise<{ id: number }> {
	return req('/admin/paths', { method: 'POST', body: input });
}

export async function publishPath(id: number): Promise<unknown> {
	const out = await req(`/admin/paths/${id}/publish`, { method: 'POST' });
	invalidateCache('paths:');
	return out;
}

export async function archivePath(id: number): Promise<unknown> {
	const out = await req(`/admin/paths/${id}/archive`, { method: 'POST' });
	invalidateCache('paths:');
	return out;
}

export async function unarchivePath(id: number): Promise<unknown> {
	const out = await req(`/admin/paths/${id}/unarchive`, { method: 'POST' });
	invalidateCache('paths:');
	return out;
}

export async function deletePath(id: number): Promise<unknown> {
	const out = await req(`/admin/paths/${id}`, { method: 'DELETE' });
	invalidateCache('paths:');
	return out;
}

export async function patchPath(
	id: number,
	input: { slug?: string; title?: string; description?: string; coverImage?: string; priceNominal?: number }
): Promise<unknown> {
	return req(`/admin/paths/${id}`, { method: 'PATCH', body: input });
}

export async function assignPathTeacher(
	id: number,
	input: { userId?: number; email?: string }
): Promise<unknown> {
	return req(`/admin/paths/${id}/teachers`, { method: 'POST', body: input });
}

export async function unassignPathTeacher(id: number, userId: number): Promise<unknown> {
	return req(`/admin/paths/${id}/teachers/${userId}`, { method: 'DELETE' });
}

export async function addPathCourse(
	id: number,
	input: { courseId: number; nodeKey: string; isStart?: boolean; isRequired?: boolean; position?: number }
): Promise<{ id: number }> {
	return req(`/admin/paths/${id}/courses`, { method: 'POST', body: input });
}

export async function addPathEdge(
	id: number,
	input: { fromNodeId: number; toNodeId: number; kind?: string; dependency?: string; branchGroupId?: number }
): Promise<{ id: number }> {
	return req(`/admin/paths/${id}/graph/edges`, { method: 'POST', body: input });
}

export async function createBranchGroup(
	id: number,
	input: { key: string; title: string; description?: string }
): Promise<{ id: number }> {
	return req(`/admin/paths/${id}/branches/groups`, { method: 'POST', body: input });
}

export async function createBranchOption(
	id: number,
	groupId: number,
	input: { fromNodeId: number; entryNodeId: number; title: string }
): Promise<{ id: number }> {
	return req(`/admin/paths/${id}/branches/groups/${groupId}/options`, { method: 'POST', body: input });
}

export async function removeBranchGroup(id: number, groupId: number): Promise<unknown> {
	return req(`/admin/paths/${id}/branches/groups/${groupId}`, { method: 'DELETE' });
}

export async function updateBranchGroup(
	id: number,
	groupId: number,
	input: { title: string }
): Promise<{ id: number }> {
	return req(`/admin/paths/${id}/branches/groups/${groupId}`, { method: 'PATCH', body: input });
}

export async function removePathEdge(id: number, edgeId: number): Promise<unknown> {
	return req(`/admin/paths/${id}/graph/edges/${edgeId}`, { method: 'DELETE' });
}

export async function removePathNode(id: number, nodeId: number): Promise<unknown> {
	return req(`/admin/paths/${id}/nodes/${nodeId}`, { method: 'DELETE' });
}

export async function patchPathNode(
	id: number,
	nodeId: number,
	input: { nodeKey?: string; isStart?: boolean; isRequired?: boolean; position?: number }
): Promise<unknown> {
	return req(`/admin/paths/${id}/nodes/${nodeId}`, { method: 'PATCH', body: input });
}

export async function enrollPath(id: number): Promise<{ enrollmentId: number; already: boolean }> {
	return req(`/paths/${id}/enroll`, { method: 'POST' });
}

export async function fetchMyPathEnrollments(): Promise<{ enrollments: Array<{ id: number; pathId: number; status: string }> }> {
	return req('/me/path-enrollments');
}

export async function fetchPathAccess(id: number): Promise<{
	hasAccess: boolean;
	enrollment: { id: number; pathId: number; status: string } | null;
	unlockedCourseIds: number[];
}> {
	return req(`/paths/${id}/access`);
}

export async function fetchPathProgress(id: number): Promise<{
	enrollment: { id: number };
	total: number;
	completed: number;
	percent: number;
	nodes: PathNode[];
	progresses: Array<{ nodeId: number | null; courseId: number; status: string; progressPercent: number }>;
	selections: Array<{ optionId: number; status: string }>;
}> {
	return req(`/paths/${id}/progress`);
}

export async function selectBranch(pathId: number, enrollmentId: number, optionId: number): Promise<unknown> {
	return req(`/paths/${pathId}/enrollments/${enrollmentId}/branches/select`, {
		method: 'POST',
		body: { optionId }
	});
}

export async function leaveBranch(pathId: number, enrollmentId: number, optionId: number): Promise<unknown> {
	return req(`/paths/${pathId}/enrollments/${enrollmentId}/branches/leave`, {
		method: 'POST',
		body: { optionId }
	});
}

export async function claimPathCertificate(
	pathId: number,
	enrollmentId: number,
	courseId: number
): Promise<{ id: number; created: boolean }> {
	return req(`/paths/${pathId}/enrollments/${enrollmentId}/courses/${courseId}/certificate`, {
		method: 'POST'
	});
}

export async function fetchPathCourseAccess(
	pathId: number,
	enrollmentId: number,
	courseId: number
): Promise<{ available: boolean; completion: { eligible: boolean } }> {
	return req(`/paths/${pathId}/enrollments/${enrollmentId}/courses/${courseId}/access`);
}

export async function fetchBranchSelections(
	pathId: number,
	enrollmentId: number
): Promise<{ selections: Array<{ optionId: number; status: string }> }> {
	return req(`/paths/${pathId}/enrollments/${enrollmentId}/branches/selections`);
}

export async function fetchBranchHistory(
	pathId: number,
	enrollmentId: number
): Promise<{ history: Array<{ optionId: number | null; action: string; createdAt: string }> }> {
	return req(`/paths/${pathId}/enrollments/${enrollmentId}/branches/history`);
}
