import { apiRequest } from './backend';
import { invalidateCache } from './cache';
import { getAccessToken, handlePrivateRequestError } from '$lib/stores/auth.svelte';

/**
 * Status pengumpulan tugas milik sendiri per materi (server yang menilai).
 * Kontrak backend: GET /api/v1/materials/:id/submissions/status →
 * `{attempts, graded, passed, lastStatus, bestScore, ...}`.
 * `passed` menempel di server; `lastStatus` ∈ submitted/reviewed berarti
 * menunggu penilaian bila belum lulus.
 */
export interface TaskStatus {
	materialId: number;
	attempts: number;
	graded: number;
	passed: boolean;
	lastStatus: string | null;
	bestScore: number | null;
}

export async function fetchTaskStatus(
	materialId: number,
	opts?: { pathEnrollmentId?: number }
): Promise<TaskStatus> {
	try {
		const q =
			opts?.pathEnrollmentId && opts.pathEnrollmentId > 0
				? `?pathEnrollmentId=${opts.pathEnrollmentId}`
				: '';
		return await apiRequest<TaskStatus>(`/materials/${materialId}/submissions/status${q}`, {
			token: getAccessToken()
		});
	} catch (e) {
		await handlePrivateRequestError(e);
		throw e;
	}
}

/** Rincian rubrik K-06 (3 kriteria tetap, bobot sama). */
export interface RubricScores {
	kelengkapan: number;
	ketepatan: number;
	kerapian: number;
}

/** Satu baris pengumpulan versi backend (untuk penilai pengampu). */
export interface MaterialSubmissionItem {
	id: number;
	materialId: number;
	userId: number;
	fileId: number | null;
	fileUrl: string;
	originalName: string | null;
	sizeBytes: number | null;
	studentName: string | null;
	/** URL foto profil peserta atau null; absen pada payload lama → null. */
	studentAvatarUrl?: string | null;
	studentNim: string | null;
	note: string | null;
	score: number | null;
	feedback: string | null;
	/** null = dinilai langsung tanpa rubrik. */
	rubricScores: RubricScores | null;
	status: string;
	gradedBy: number | null;
	gradedAt: string | null;
	submittedAt: string;
}

export interface MaterialSubmissionsResult {
	manager: boolean;
	rows: MaterialSubmissionItem[];
}

/**
 * Berkas hanya bisa diunduh bila menunjuk ke endpoint resmi
 * `/api/v1/files/:id/content`. Path warisan (mis. `uploads/...` tanpa
 * baris `files`) tidak dilayani backend mana pun dan pasti 404 —
 * jangan tampilkan tombol unduh untuknya (tampilkan status saja).
 */
export function isServableSubmissionFile(fileUrl: string | null | undefined): boolean {
	if (!fileUrl) return false;
	try {
		const path = fileUrl.startsWith('http') ? new URL(fileUrl).pathname : fileUrl;
		return path.startsWith('/api/v1/files/');
	} catch {
		return false;
	}
}

/**
 * Daftar pengumpulan satu materi (GET /api/v1/materials/:id/submissions).
 * Pengelola (teacher/admin pengampu) menerima semua baris + `manager: true`.
 */
export async function fetchMaterialSubmissions(
	materialId: number,
	opts?: { pathEnrollmentId?: number }
): Promise<MaterialSubmissionsResult> {
	try {
		const q =
			opts?.pathEnrollmentId && opts.pathEnrollmentId > 0
				? `?pathEnrollmentId=${opts.pathEnrollmentId}`
				: '';
		return await apiRequest<MaterialSubmissionsResult>(`/materials/${materialId}/submissions${q}`, {
			token: getAccessToken()
		});
	} catch (e) {
		await handlePrivateRequestError(e);
		throw e;
	}
}

export interface GradeSubmissionInput {
	score: number;
	decision: 'passed' | 'failed' | 'revision_requested';
	feedback?: string;
	/** Bila diisi, server menghitung rata-rata (skor kiriman diabaikan). */
	rubric?: RubricScores;
}

/**
 * Nilai satu pengumpulan (POST /api/v1/materials/:id/submissions/:subId/grade).
 * Hanya teacher pengelola kursus + admin (backend menegakkan).
 */
export async function gradeMaterialSubmission(
	materialId: number,
	submissionId: number,
	input: GradeSubmissionInput
): Promise<MaterialSubmissionItem> {
	try {
		const out = await apiRequest<MaterialSubmissionItem>(
			`/materials/${materialId}/submissions/${submissionId}/grade`,
			{ method: 'POST', body: input, token: getAccessToken() }
		);
		invalidateCache('bell:');
		return out;
	} catch (e) {
		await handlePrivateRequestError(e);
		throw e;
	}
}

export interface ReviewQueueTask {
	materialId: number;
	title: string;
	moduleTitle: string;
	moduleIndex: number;
	duration: string | null;
	pending: number;
	graded: number;
	total: number;
	avgScore: number | null;
}

export interface ReviewQueueCourse {
	id: number;
	title: string;
	category: string | null;
	image: string | null;
	tasks: ReviewQueueTask[];
	pending: number;
	graded: number;
	total: number;
}

export interface ReviewQueueResult {
	courses: ReviewQueueCourse[];
	pendingTotal: number;
	gradedTotal: number;
	avgScore: number | null;
}

/**
 * Antrean penilaian pengelola dalam satu respons, opsional lingkup kursus
 * (GET /api/v1/instructor/review-queue?courseId=). Pengganti kipas N request.
 */
export async function fetchReviewQueue(courseId?: number): Promise<ReviewQueueResult> {
	try {
		const qs = courseId !== undefined ? `?courseId=${courseId}` : '';
		return await apiRequest<ReviewQueueResult>(`/instructor/review-queue${qs}`, {
			token: getAccessToken()
		});
	} catch (e) {
		await handlePrivateRequestError(e);
		throw e;
	}
}
