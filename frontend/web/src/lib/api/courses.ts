import { apiRequest, getApiBase } from './backend';
import { cachedGet } from './cache';
import { getAccessToken, handlePrivateRequestError } from '$lib/stores/auth.svelte';
import type { Course, CourseModule } from '$lib/data/courses';
import { normalizeMaterialType, type MaterialType } from '$lib/data/courses';

/** Bentuk kursus mentah dari backend. */
export interface BackendCourse {
	id: number;
	title: string;
	description: string | null;
	category: string | null;
	duration: string | null;
	image: string | null;
	status: 'draft' | 'published' | 'archived';
	priceLabel: string;
	priceNominal: number;
	period: string;
	startMonth: string | null;
	outcomes: string[] | null;
	requirements: string[] | null;
	tools: string[] | null;
	createdBy: number | null;
	instructors?: Array<{ id: number; name: string }>;
	createdAt?: string;
	updatedAt?: string;
}

export interface BackendModule {
	id: number;
	courseId: number;
	title: string;
	description: string | null;
	type: 'materi' | 'tugas' | 'kuis';
	position: number;
}

export interface BackendSubModule {
	id: number;
	moduleId: number;
	title: string;
	description: string | null;
	position: number;
}

export interface BackendMaterial {
	id: number;
	moduleId: number;
	subModuleId: number | null;
	title: string;
	type: string;
	duration: string | null;
	content: string | null;
	contentSchemaVersion: number;
	passScore: number | null;
	position: number;
	/** Cap waktu server (ISO) — dipakai deteksi konflik K-08. */
	updatedAt: string;
}

function req<T>(path: string, options: { method?: string; body?: unknown } = {}): Promise<T> {
	return apiRequest<T>(path, { ...options, token: getAccessToken() }).catch(async (e: unknown) => {
		// 401 → logout+redirect terpusat (sekali); 403/network/5xx → teruskan apa adanya.
		await handlePrivateRequestError(e);
		throw e;
	});
}

/** Minimal: judul + deskripsi. Sisanya opsional (diisi admin/edit menyusul). */
export interface CreateCourseInput {
	title: string;
	description: string;
	category?: string;
	level?: string;
	durationMonths?: number;
	coverUrl?: string | null;
	period?: 'upcoming' | 'ongoing' | 'ended';
	startMonth?: string;
	priceNominal?: number;
	outcomes?: string[];
	tools?: string[];
}

/** Status publikasi server → label UI halaman instruktur. */
export function publishBadge(status: string): 'Aktif' | 'Draft' {
	return status === 'published' ? 'Aktif' : 'Draft';
}

export async function fetchMyCourses(): Promise<BackendCourse[]> {
	const data = await req<{ courses?: BackendCourse[] } | BackendCourse[]>('/instructor/courses');
	return Array.isArray(data) ? data : (data.courses ?? []);
}

/** Katalog publik (tanpa login): kursus published + archived. Di-cache 60 dtk (anonim). */
export async function fetchPublicCourses(limit = 100): Promise<BackendCourse[]> {
	return cachedGet(`courses:public:${limit}`, 60_000, async () => {
		const data = await apiRequest<{ courses?: BackendCourse[] } | BackendCourse[]>(
			`/courses?limit=${limit}`
		);
		return Array.isArray(data) ? data : (data.courses ?? []);
	});
}

export interface PublicCourseListParams {
	q?: string;
	category?: string;
	period?: string;
	status?: 'published' | 'archived';
	level?: string;
	limit?: number;
	page?: number;
}

/**
 * Katalog publik dengan filter server (tanpa login).
 * Tanpa `status` → published + archived (default server); draft tidak bocor.
 */
export async function fetchPublicCourseList(
	params: PublicCourseListParams = {}
): Promise<BackendCourse[]> {
	const sp = new URLSearchParams();
	if (params.q?.trim()) sp.set('q', params.q.trim());
	if (params.category) sp.set('category', params.category);
	if (params.period) sp.set('period', params.period);
	if (params.status) sp.set('status', params.status);
	if (params.level) sp.set('level', params.level);
	sp.set('limit', String(params.limit ?? 20));
	if (params.page !== undefined) sp.set('page', String(params.page));
	sp.set('sort', 'newest');
	const query = sp.toString();
	return cachedGet(`courses:public:${query}`, 60_000, async () => {
		const data = await apiRequest<{ courses?: BackendCourse[] } | BackendCourse[]>(
			`/courses?${query}`
		);
		return Array.isArray(data) ? data : (data.courses ?? []);
	});
}

/**
 * Peringkat publik per jumlah peserta (tanpa login, tanpa rating).
 * Top kursus published diurutkan enrollment aktif terbanyak.
 */
export interface CourseRanking {
	courseId: number;
	title: string;
	category: string | null;
	image: string | null;
	priceLabel: string;
	priceNominal: number;
	period: string;
	studentCount: number;
	instructorNames: string[];
}

export async function fetchCourseRankings(limit = 10): Promise<CourseRanking[]> {
	const data = await apiRequest<CourseRanking[]>(
		`/courses/rankings?limit=${Math.min(Math.max(limit, 1), 50)}`
	);
	return Array.isArray(data) ? data : [];
}

export async function fetchCourseDetail(id: number): Promise<BackendCourse> {
	const data = await req<{ course?: BackendCourse } | BackendCourse>(`/courses/${id}`);
	return (data as { course?: BackendCourse }).course ?? (data as BackendCourse);
}

/** Ikut kursus (POST /api/v1/courses/:id/enroll). Gratis → aktif; berbayar/arsip/draf ditolak server. */
export async function enrollCourse(courseId: number): Promise<{
	courseId: number;
	status: string;
	source: string;
	reactivated: boolean;
}> {
	return req<{ courseId: number; status: string; source: string; reactivated: boolean }>(
		`/courses/${courseId}/enroll`,
		{ method: 'POST' }
	);
}

/** Status akses belajar milik sendiri (GET /api/v1/courses/:id/access). */
export interface CourseAccessState {
	hasAccess: boolean;
	isManager: boolean;
	enrollment: { status: string; source: string; enrolledAt: string } | null;
}

export async function fetchCourseAccess(courseId: number): Promise<CourseAccessState> {
	return req<CourseAccessState>(`/courses/${courseId}/access`);
}

export async function createCourse(input: CreateCourseInput): Promise<BackendCourse> {
	const data = await req<{ course?: BackendCourse } | BackendCourse>('/courses', {
		method: 'POST',
		body: input
	});
	const course = (data as { course?: BackendCourse }).course ?? (data as BackendCourse);
	return course;
}

export async function updateCourse(
	id: number,
	input: Record<string, unknown>
): Promise<BackendCourse> {
	const data = await req<{ course?: BackendCourse } | BackendCourse>(`/courses/${id}`, {
		method: 'PATCH',
		body: input
	});
	return (data as { course?: BackendCourse }).course ?? (data as BackendCourse);
}

/** Hapus kursus + seluruh tree di server (admin saja, K-01 kurikulum). */
export async function deleteCourse(id: number): Promise<void> {
	await req(`/courses/${id}`, { method: 'DELETE' });
}

export async function fetchModules(courseId: number): Promise<BackendModule[]> {
	const data = await req<{ modules?: BackendModule[] } | BackendModule[]>(
		`/courses/${courseId}/modules`
	);
	return Array.isArray(data) ? data : (data.modules ?? []);
}

export async function createModule(
	courseId: number,
	input: { title: string; description?: string | null; type: 'materi' | 'tugas' | 'kuis'; position: number }
): Promise<BackendModule> {
	const data = await req<{ module?: BackendModule } | BackendModule>(
		`/courses/${courseId}/modules`,
		{ method: 'POST', body: input }
	);
	return (data as { module?: BackendModule }).module ?? (data as unknown as BackendModule);
}

export async function updateModule(id: number, input: Record<string, unknown>): Promise<BackendModule> {
	const data = await req<{ module?: BackendModule } | BackendModule>(`/modules/${id}`, {
		method: 'PATCH',
		body: input
	});
	return (data as { module?: BackendModule }).module ?? (data as unknown as BackendModule);
}

export async function deleteModule(id: number): Promise<void> {
	await req(`/modules/${id}`, { method: 'DELETE' });
}

export async function fetchSubModules(moduleId: number): Promise<BackendSubModule[]> {
	const data = await req<{ subModules?: BackendSubModule[] } | BackendSubModule[]>(
		`/modules/${moduleId}/submodules`
	);
	return Array.isArray(data)
		? data
		: ((data as { subModules?: BackendSubModule[] }).subModules ?? []);
}

export async function createSubModule(
	moduleId: number,
	input: { title: string; description?: string | null; position: number }
): Promise<BackendSubModule> {
	const data = await req<{ subModule?: BackendSubModule } | BackendSubModule>(
		`/modules/${moduleId}/submodules`,
		{ method: 'POST', body: input }
	);
	return (
		(data as { subModule?: BackendSubModule }).subModule ?? (data as unknown as BackendSubModule)
	);
}

export async function updateSubModule(id: number, input: Record<string, unknown>): Promise<unknown> {
	return req(`/submodules/${id}`, { method: 'PATCH', body: input });
}

export async function deleteSubModule(id: number): Promise<void> {
	await req(`/submodules/${id}`, { method: 'DELETE' });
}

export async function fetchMaterialsBySub(subId: number): Promise<BackendMaterial[]> {
	const data = await req<{ materials?: BackendMaterial[] } | BackendMaterial[]>(
		`/submodules/${subId}/materials`
	);
	return Array.isArray(data) ? data : ((data as { materials?: BackendMaterial[] }).materials ?? []);
}

/** Daftar materi langsung di bawah modul (flat Tahap 8, tanpa sub-modul). */
export async function fetchModuleMaterials(moduleId: number): Promise<BackendMaterial[]> {
	const data = await req<{ materials?: BackendMaterial[] } | BackendMaterial[]>(
		`/modules/${moduleId}/materials`
	);
	return Array.isArray(data) ? data : ((data as { materials?: BackendMaterial[] }).materials ?? []);
}

export async function createMaterial(
	subId: number,
	input: {
		title: string;
		type: string;
		duration?: string | null;
		content: string;
		position: number;
	}
): Promise<BackendMaterial> {
	const data = await req<{ material?: BackendMaterial } | BackendMaterial>(
		`/submodules/${subId}/materials`,
		{ method: 'POST', body: input }
	);
	return (data as { material?: BackendMaterial }).material ?? (data as unknown as BackendMaterial);
}

/**
 * Buat materi langsung di bawah modul (flat Tahap 8, tanpa sub-modul).
 * Jalur utama baru: POST /modules/:mid/materials (subModuleId NULL).
 * Jalur lama via sub-modul Deprecated (Sunset 01 Mar 2027).
 */
export async function createMaterialFlat(
	moduleId: number,
	input: {
		title: string;
		type: string;
		duration?: string | null;
		content: string;
		position: number;
	}
): Promise<BackendMaterial> {
	const data = await req<{ material?: BackendMaterial } | BackendMaterial>(
		`/modules/${moduleId}/materials`,
		{ method: 'POST', body: input }
	);
	return (data as { material?: BackendMaterial }).material ?? (data as unknown as BackendMaterial);
}

export async function updateMaterial(id: number, input: Record<string, unknown>): Promise<unknown> {
	return req(`/materials/${id}`, { method: 'PATCH', body: input });
}

/** Klasifikasi perubahan K-08 (diputus instruktur pemilik saat menyimpan). */
export type ChangeSignificance = 'ringan' | 'penting';

export interface MaterialChangeRow {
	id: number;
	action: string;
	actorUserId: number | null;
	actorName: string | null;
	metadata: {
		materialId?: number;
		changed?: string[];
		significance?: ChangeSignificance;
		reason?: string;
	} | null;
	createdAt: string;
}

/** Riwayat perubahan resmi materi dari audit (K-08; pengelola kursus saja). */
export async function fetchMaterialChanges(
	materialId: number,
	limit = 20
): Promise<MaterialChangeRow[]> {
	return req<MaterialChangeRow[]>(`/materials/${materialId}/changes?limit=${limit}`);
}

/** Detail satu materi (termasuk passScore server untuk kuis). */
export async function fetchMaterialDetail(id: number): Promise<BackendMaterial> {
	const data = await req<{ material?: BackendMaterial } | BackendMaterial>(`/materials/${id}`);
	return (data as { material?: BackendMaterial }).material ?? (data as BackendMaterial);
}

export async function deleteMaterial(id: number): Promise<void> {
	await req(`/materials/${id}`, { method: 'DELETE' });
}

/** Peta tipe backend (string bebas) ke tipe materi UI. */
function toMaterialType(t: unknown): MaterialType {
	const known = ['materi', 'tugas', 'kuis', 'video', 'bacaan', 'audio', 'foto'] as const;
	if (typeof t === 'string' && (known as readonly string[]).includes(t)) return t as MaterialType;
	return normalizeMaterialType(String(t ?? 'materi')) as MaterialType;
}

/** Bangun pohon CourseModule UI dari endpoint tree backend. */
export async function fetchCourseTree(courseId: number): Promise<CourseModule[]> {
	const modules = await fetchModules(courseId);
	// Paralel per modul (hindari waterfall N+1): submodul + materi langsung jalan bersamaan.
	const out = await Promise.all(
		modules.map(async (m) => {
			const [subs, direct] = await Promise.all([
				fetchSubModules(m.id),
				req<{ materials?: BackendMaterial[] } | BackendMaterial[]>(
					`/modules/${m.id}/materials`
				).then((d) => (Array.isArray(d) ? d : (d.materials ?? [])))
			]);
			// Materi per sub juga paralel, bukan sekuensial.
			const subModules = await Promise.all(
				subs.map(async (s) => {
					const mats = await fetchMaterialsBySub(s.id);
					return {
						id: String(s.id),
						title: s.title,
						description: s.description ?? '',
						materials: mats.map((t) => ({
							id: String(t.id),
							title: t.title,
							type: toMaterialType(t.type),
							duration: t.duration ?? '',
							completed: false
						}))
					};
				})
			);
			// Materi langsung di modul (tanpa sub) ikut sebagai sub sintetis agar UI konsisten.
			const directMats = direct.filter((t) => t.subModuleId === null);
			const allSubs =
				directMats.length > 0
					? [
							...subModules,
							{
								id: `${m.id}-direct`,
								title: 'Materi langsung',
								description: '',
								materials: directMats.map((t) => ({
									id: String(t.id),
									title: t.title,
									type: toMaterialType(t.type),
									duration: t.duration ?? '',
									completed: false
								}))
							}
						]
					: subModules;
			return {
				id: String(m.id),
				title: m.title,
				description: m.description ?? '',
				materials: allSubs.flatMap((s) => s.materials),
				subModules: allSubs
			};
		})
	);
	return out;
}

/** Adaptasi kursus backend ke bentuk Course UI (untuk daftar & header kelola). */
export function toCourseView(b: BackendCourse): Course & { publishState: string; instructorNames: string; period: string } {
	return {
		id: b.id,
		title: b.title,
		category: b.category ?? 'Umum',
		instructor: b.instructors?.[0]?.name ?? 'Instruktur',
		image: b.image ?? '',
		description: b.description ?? '',
		duration: b.duration ?? '',
		progress: 0,
		totalMaterials: 0,
		completedMaterials: 0,
		status: 'not-started',
		lastAccessed: '-',
		modules: [],
		publishState: b.status,
		period: b.period ?? 'upcoming',
		instructorNames: (b.instructors ?? []).map((i) => i.name).join(', ') || 'Instruktur'
	};
}

/** URL absolut berkas untuk <img src> dkk (same backend).
 * Path /api/v1/... dipotong prefixnya karena getApiBase() sudah mengandungnya. */
export function fileUrl(path: string): string {
	if (/^https?:\/\//i.test(path)) return path;
	const base = getApiBase().replace(/\/+$/, '');
	const rel = path.startsWith('/api/v1/') ? path.slice('/api/v1'.length) : path;
	return `${base}${rel.startsWith('/') ? rel : `/${rel}`}`;
}

/** Registry sesi: id kursus server yg sedang dikelola (agar drill-down + back-nav jalan). */
const REG_KEY = 'aristoteles:server-kelola:v1';

function readRegistry(): Set<string> {
	try {
		if (typeof sessionStorage === 'undefined') return new Set();
		const raw = sessionStorage.getItem(REG_KEY);
		if (!raw) return new Set();
		const arr = JSON.parse(raw) as unknown;
		return new Set(Array.isArray(arr) ? arr.map(String) : []);
	} catch {
		return new Set();
	}
}

export function markServerKelola(id: number | string): void {
	try {
		if (typeof sessionStorage === 'undefined') return;
		const set = readRegistry();
		set.add(String(id));
		sessionStorage.setItem(REG_KEY, JSON.stringify([...set]));
	} catch {
		/* abaikan */
	}
}

export function isServerKelola(id: number | string): boolean {
	return readRegistry().has(String(id));
}

/** True bila id berasal dari server (numerik), bukan draf lokal. */
export function isServerId(id: string | number | null | undefined): boolean {
	if (id === null || id === undefined) return false;
	return /^\d+$/.test(String(id));
}

/** Ambil kursus server + tanam draf lokal sekali (agar halaman kelola yg ada langsung jalan). */
export async function resolveServerCourse(
	courseId: number
): Promise<(Course & { publishState: string; instructorNames: string }) | null> {
	try {
		const detail = await fetchCourseDetail(courseId);
		const adapted = toCourseView(detail);
		if (typeof localStorage !== 'undefined' && localStorage.getItem(`kurikulum-draft-${courseId}`) === null) {
			const tree = await fetchCourseTree(courseId).catch(() => []);
			const { saveCurriculumDraft, withSyncedFlat } = await import('$lib/stores/curriculum');
			saveCurriculumDraft(
				courseId,
				tree.map((m) => withSyncedFlat({ ...m, materials: m.materials ?? [] }))
			);
		}
		return adapted;
	} catch {
		return null;
	}
}
