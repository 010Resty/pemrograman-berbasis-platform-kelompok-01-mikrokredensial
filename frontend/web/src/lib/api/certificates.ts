import { apiRequest } from './backend';
import { getAccessToken, handlePrivateRequestError } from '$lib/stores/auth.svelte';

/**
 * Kontrak API sertifikat instruktur — sertifikat hanya level kursus.
 *
 * Seluruh fungsi di bawah hanya memanggil endpoint backend dan TIDAK PERNAH
 * mengarang hasil: bila backend tidak terjangkau, `apiRequest` melempar
 * `BackendRequestError` dan UI wajib menampilkan state error/empty + retry.
 *
 * Endpoint backend (kontrak `backend/docs/API_CONTRACT.md` §9):
 * - GET    /instructor/certificates/summary
 * - GET    /instructor/courses/:courseId/certificate-status
 * - GET    /instructor/eligibility?courseId=&status=&q=
 * - GET    /instructor/eligibility/:id   (id = `${courseId}:${userId}`)
 * - GET    /instructor/certificates?courseId=&status=&q=&from=&to=
 * - GET    /instructor/certificates/:id
 * - POST   /instructor/certificates/:id/revoke  { reason: string }
 *
 * Aturan bisnis yang ditegakkan sisi UI:
 * - Penerbitan otomatis oleh backend saat kursus tuntas; frontend TIDAK menyediakan tombol terbit manual.
 * - Pencabutan butuh alasan wajib; status hanya berubah setelah respons sukses.
 * - Sertifikat dicabut tetap tampil di riwayat.
 */

function req<T>(path: string, options: { method?: string; body?: unknown } = {}): Promise<T> {
	return apiRequest<T>(path, { ...options, token: getAccessToken() }).catch(async (e: unknown) => {
		await handlePrivateRequestError(e);
		throw e;
	});
}

export type CertificateStatus = 'aktif' | 'dicabut' | 'digantikan';

/** Status kelayakan sesuai spesifikasi fitur. */
export type EligibilityStatus =
	| 'belum_memenuhi'
	| 'menunggu_penilaian'
	| 'memenuhi'
	| 'sudah_terbit';

export interface SummaryCourseRow {
	courseId: number;
	courseTitle: string;
	eligibleCount: number;
	issuedActiveCount: number;
	notEligibleCount: number;
	revokedCount: number;
}

export interface RecentlyEligible {
	eligibilityId: number | string;
	studentName: string;
	/** URL foto profil peserta atau null; absen pada payload lama → null. */
	studentAvatarUrl?: string | null;
	courseTitle: string;
}

export interface CertificateSummary {
	eligibleCount: number;
	issuedActiveCount: number;
	notEligibleCount: number;
	revokedCount: number;
	perCourse: SummaryCourseRow[];
	recentlyEligible: RecentlyEligible[];
}

export interface CourseCertificateStatus {
	courseId: number;
	courseTitle: string;
	eligibleCount: number;
	issuedCount: number;
	notEligibleCount: number;
	revokedCount: number;
}

export interface EligibilityEntry {
	id: number | string;
	studentName: string;
	/** URL foto profil peserta atau null; absen pada payload lama → null. */
	studentAvatarUrl?: string | null;
	nim: string | null;
	courseId: number;
	courseTitle: string;
	materialDone: number;
	materialTotal: number;
	quizStatus: 'lulus' | 'belum_lulus' | 'tidak_ada';
	taskStatus: 'lulus' | 'belum_lulus' | 'menunggu_penilaian' | 'tidak_ada';
	status: EligibilityStatus;
}

export interface EligibilityRequirementItem {
	id: number | string;
	title: string;
	state: 'selesai' | 'belum' | 'lulus' | 'belum_lulus' | 'menunggu';
	extra?: string | null;
}

export interface EligibilityDetail extends EligibilityEntry {
	certificateId: number | string | null;
	failReasons: string[];
	materials: EligibilityRequirementItem[];
	quizzes: EligibilityRequirementItem[];
	tasks: EligibilityRequirementItem[];
}

export interface CertificateRecord {
	id: number | string;
	code: string;
	studentName: string;
	/** URL foto profil peserta atau null; absen pada payload lama → null. */
	studentAvatarUrl?: string | null;
	printedName: string;
	courseId: number;
	courseTitle: string;
	/** null = baris sertifikat level kursus. */
	moduleId: number | null;
	moduleTitle: string | null;
	issuedAt: string;
	status: CertificateStatus;
	revokedAt: string | null;
	revokeReason: string | null;
}

export interface CertificateListParams {
	courseId?: number;
	status?: CertificateStatus | 'semua';
	q?: string;
	from?: string;
	to?: string;
}

export interface EligibilityListParams {
	courseId?: number;
	status?: EligibilityStatus | 'semua';
	q?: string;
}

function toQuery(params: Record<string, string | number | undefined>): string {
	const sp = new URLSearchParams();
	for (const [k, v] of Object.entries(params)) {
		if (v !== undefined && v !== '') sp.set(k, String(v));
	}
	const s = sp.toString();
	return s ? `?${s}` : '';
}

function unwrapList<T>(data: { items?: T[] } | T[], key: string): T[] {
	if (Array.isArray(data)) return data;
	const items = (data as { items?: T[] }).items;
	if (!Array.isArray(items)) {
		throw new Error(`Format respons ${key} tidak dikenali (tidak ada array items).`);
	}
	return items;
}

function unwrapOne<T>(data: { item?: T } | T): T {
	if (data && typeof data === 'object' && 'item' in (data as Record<string, unknown>)) {
		return (data as { item: T }).item;
	}
	return data as T;
}

/** Ringkasan angka sertifikat untuk seluruh kursus milik instruktur login. */
export async function fetchCertificateSummary(): Promise<CertificateSummary> {
	const data = await req<{ summary?: CertificateSummary } | CertificateSummary>(
		'/instructor/certificates/summary'
	);
	return (data as { summary?: CertificateSummary }).summary ?? (data as CertificateSummary);
}

/** Status sertifikat satu kursus (angka kelayakan/terbit/belum/dicabut). */
export async function fetchCourseCertificateStatus(
	courseId: number
): Promise<CourseCertificateStatus> {
	const data = await req<{ status?: CourseCertificateStatus } | CourseCertificateStatus>(
		`/instructor/courses/${courseId}/certificate-status`
	);
	return (
		(data as { status?: CourseCertificateStatus }).status ?? (data as CourseCertificateStatus)
	);
}

/** Daftar kelayakan peserta (semua angka/status dari backend). */
export async function fetchEligibility(
	params: EligibilityListParams = {}
): Promise<EligibilityEntry[]> {
	const data = await req<{ items?: EligibilityEntry[] } | EligibilityEntry[]>(
		`/instructor/eligibility${toQuery({
			courseId: params.courseId,
			status: params.status === 'semua' ? undefined : params.status,
			q: params.q?.trim() || undefined
		})}`
	);
	return unwrapList(data, 'kelayakan');
}

/** Rincian kelayakan satu peserta pada satu kursus. */
export async function fetchEligibilityDetail(
	id: number | string
): Promise<EligibilityDetail> {
	const data = await req<{ item?: EligibilityDetail } | EligibilityDetail>(
		`/instructor/eligibility/${encodeURIComponent(String(id))}`
	);
	return unwrapOne(data);
}

/** Riwayat sertifikat (termasuk yang dicabut). */
export async function fetchCertificates(
	params: CertificateListParams = {}
): Promise<CertificateRecord[]> {
	const data = await req<{ items?: CertificateRecord[] } | CertificateRecord[]>(
		`/instructor/certificates${toQuery({
			courseId: params.courseId,
			status: params.status === 'semua' ? undefined : params.status,
			q: params.q?.trim() || undefined,
			from: params.from || undefined,
			to: params.to || undefined
		})}`
	);
	return unwrapList(data, 'riwayat sertifikat');
}

/** Detail satu sertifikat (termasuk info pencabutan bila ada). */
export async function fetchCertificateDetail(
	id: number | string
): Promise<CertificateRecord> {
	const data = await req<{ item?: CertificateRecord } | CertificateRecord>(
		`/instructor/certificates/${encodeURIComponent(String(id))}`
	);
	return unwrapOne(data);
}

/**
 * Mencabut sertifikat aktif. `reason` wajib tidak kosong (divalidasi UI +
 * backend). Mengembalikan record terbaru dari server — UI hanya boleh
 * mengubah status setelah promise ini resolve.
 */
export async function revokeCertificate(
	id: number | string,
	reason: string
): Promise<CertificateRecord> {
	const data = await req<{ item?: CertificateRecord } | CertificateRecord>(
		`/instructor/certificates/${encodeURIComponent(String(id))}/revoke`,
		{ method: 'POST', body: { reason: reason.trim() } }
	);
	return unwrapOne(data);
}

/**
 * Tautan verifikasi publik sertifikat (halaman `/verifikasi`).
 */
export function publicVerifyHref(code?: string): string {
	return code ? `/verifikasi?code=${encodeURIComponent(code)}` : '/verifikasi';
}

/** Tanda tangan milik sendiri (GET /api/v1/instructor/signature). */
export interface InstructorSignature {
	fileId: number | null;
	url: string | null;
}

export async function fetchMySignature(): Promise<InstructorSignature> {
	return req<InstructorSignature>('/instructor/signature');
}

/**
 * Pasang/ganti tanda tangan ({fileId} hasil unggah kind `signature`).
 * Berhasil = cache PDF kursus yang ditandatangani ikut dibersihkan server.
 */
export async function setMySignature(
	fileId: number
): Promise<{ fileId: number; url: string; clearedPdfs: number }> {
	return req<{ fileId: number; url: string; clearedPdfs: number }>('/instructor/signature', {
		method: 'POST',
		body: { fileId }
	});
}

/** Lepas tanda tangan (kembali ke fallback nama diketik di PDF). */
export async function removeMySignature(): Promise<{ fileId: number | null }> {
	return req<{ fileId: number | null }>('/instructor/signature', { method: 'DELETE' });
}

/** Kelayakan sertifikat kursus milik sendiri (GET /api/v1/me/courses/:id/certificate-status). */
export interface MyCourseRequirementItem {
	materialId: number;
	title: string;
	type: string;
	state: string;
	extra: string | null;
}

export interface MyCourseModuleProgress {
	moduleId: number;
	title: string;
	eligible: boolean;
	failReasons: string[];
	requirements: MyCourseRequirementItem[];
}

export interface MyCourseCertificateStatus {
	courseId: number;
	eligible: boolean;
	failReasons: string[];
	modules: MyCourseModuleProgress[];
	certificate: { id: number; code: string; status: string } | null;
}

export async function fetchMyCourseCertificateStatus(
	courseId: number
): Promise<MyCourseCertificateStatus> {
	const data = await req<{ item?: MyCourseCertificateStatus } | MyCourseCertificateStatus>(
		`/me/courses/${courseId}/certificate-status`
	);
	return unwrapOne(data);
}

/** Label Indonesia untuk status kelayakan. */
export function eligibilityLabel(s: EligibilityStatus): string {
	switch (s) {
		case 'belum_memenuhi':
			return 'Belum memenuhi syarat';
		case 'menunggu_penilaian':
			return 'Menunggu penilaian tugas';
		case 'memenuhi':
			return 'Memenuhi syarat';
		case 'sudah_terbit':
			return 'Sertifikat sudah diterbitkan';
	}
}

/** Label Indonesia untuk status sertifikat. */
export function certificateStatusLabel(s: CertificateStatus): string {
	if (s === 'aktif') return 'Aktif';
	if (s === 'digantikan') return 'Digantikan';
	return 'Dicabut';
}
