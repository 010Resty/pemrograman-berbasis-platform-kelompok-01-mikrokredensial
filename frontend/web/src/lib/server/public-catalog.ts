/**
 * Helper katalog publik khusus server load (+page.server.ts).
 *
 * Disengaja TIDAK memakai `$lib/api/courses` di sini: modul itu menarik
 * `$lib/stores/auth.svelte` → `$app/navigation` yang tidak aman di server.
 * Hanya `apiRequest` (murni fetch + env) + tipe yang dipakai, tanpa token —
 * semua endpoint di bawah ini publik tanpa login.
 *
 * Timeout SSR 8 detik (bukan 15): backend mati tidak boleh menahan TTFB dan
 * budget crawl. Gagal → array kosong/null; halaman melakukan fallback fetch
 * di browser seperti perilaku semula.
 */
import { env } from '$env/dynamic/private';
import { apiRequest } from '$lib/api/backend';

/**
 * Header internal SSR→backend. Token hanya dibaca di server (file ini hanya
 * diimpor load server) dan hanya bila env dikonfigurasi; browser tidak pernah
 * menerima nilai ini. Tanpa token, backend memperlakukan request sebagai
 * eksternal biasa.
 */
function internalHeaders(): Record<string, string> | undefined {
	const token = env.INTERNAL_SERVICE_TOKEN?.trim();
	return token ? { 'x-internal-service-token': token } : undefined;
}
import type { BackendCourse } from '$lib/api/courses';
import type {
	PathGroup,
	PathNode,
	PathOption,
	PathSummary
} from '$lib/api/learning-paths';

const SSR_TIMEOUT_MS = 8000;

type ListEnvelope = { courses?: BackendCourse[] } | BackendCourse[];

function unwrapList(data: ListEnvelope): BackendCourse[] {
	return Array.isArray(data) ? data : (data.courses ?? []);
}

async function getList(query: string): Promise<BackendCourse[]> {
	try {
		return unwrapList(
			await apiRequest<ListEnvelope>(`/courses?${query}`, { timeoutMs: SSR_TIMEOUT_MS, headers: internalHeaders() })
		);
	} catch {
		return [];
	}
}

/** Beranda: sorotan terbit terbaru (cermin loadSorotan). */
export function getSpotServer(): Promise<BackendCourse[]> {
	return getList('status=published&limit=12&sort=newest');
}

/** /pelatihan: 10 pelatihan pertama filter default "Semua" (cermin load awal klien). */
export function getModulServer(): Promise<BackendCourse[]> {
	return getList('status=published&limit=10&sort=newest');
}

/**
 * Detail publik satu kursus. Melempar error asli agar caller bisa bedakan
 * 404 (kursus tidak ada) vs backend mati — JANGAN telan jadi null di sini.
 */
export async function fetchCourseDetailServer(id: number): Promise<BackendCourse> {
	const data = await apiRequest<{ course?: BackendCourse } | BackendCourse>(`/courses/${id}`, {
		timeoutMs: SSR_TIMEOUT_MS,
		headers: internalHeaders()
	});
	return (data as { course?: BackendCourse }).course ?? (data as BackendCourse);
}

export interface LandingPathGroup {
	id: number;
	title: string;
	courses: string[];
}

export interface LandingPath {
	id: number;
	slug: string;
	title: string;
	description: string | null;
	coverImage: string | null;
	priceLabel: string;
	priceNominal: number;
	courseCount: number;
	/** Judul semua kursus dalam Path (urutan node, unik). */
	courses: string[];
	groups: LandingPathGroup[];
}

type PathsEnvelope = { paths?: PathSummary[] };
type DetailEnvelope = {
	path: PathSummary;
	nodes: PathNode[];
	groups: PathGroup[];
	options: PathOption[];
};

/**
 * Beranda: Learning Path terbit terbaru beserta isi cabangnya (untuk kartu
 * landing). Struktur per Path diambil agar kartu bisa menampilkan cabang
 * kursus di dalamnya; Path yang gagal dimuat dilewati.
 */
export async function getLandingPathsServer(limit = 3): Promise<LandingPath[]> {
	try {
		const data = await apiRequest<PathsEnvelope>('/learning-paths', {
			timeoutMs: SSR_TIMEOUT_MS,
			headers: internalHeaders()
		});
		const paths = (data.paths ?? []).filter((p) => p.status === 'published').slice(0, limit);
		if (paths.length === 0) return [];
		let titles = new Map<number, string>();
		try {
			titles = new Map(
				unwrapList(
					await apiRequest<ListEnvelope>('/courses?status=published&limit=100', { headers: internalHeaders(),
						timeoutMs: SSR_TIMEOUT_MS
					})
				).map((c) => [c.id, c.title])
			);
		} catch {
			titles = new Map();
		}
		// Detail tiap Path paralel (urutan hasil tetap urutan daftar): katalog roadmap
		// /pelatihan membaca belasan Path, sekuensial akan menahan TTFB SSR.
		const built = await Promise.all(
			paths.map(async (p): Promise<LandingPath | null> => {
				try {
					const d = await apiRequest<DetailEnvelope>(`/learning-paths/${p.id}`, { headers: internalHeaders(),
						timeoutMs: SSR_TIMEOUT_MS
					});
					const courseByNode = new Map(d.nodes.map((n) => [n.id, n.courseId]));
					const seenCourses: string[] = [];
					const pushCourse = (courseId: number | undefined) => {
						if (courseId === undefined) return;
						const name = titles.get(courseId) ?? `Course #${courseId}`;
						if (!seenCourses.includes(name)) seenCourses.push(name);
					};
					// Urutan roadmap: posisi node menaik, lalu id sebagai penstabil.
					const orderedNodes = [...d.nodes].sort(
						(a, b) => a.position - b.position || a.id - b.id
					);
					for (const n of orderedNodes) pushCourse(n.courseId);
					const groups = d.groups.map((g) => {
						const names: string[] = [];
						for (const o of d.options.filter((x) => x.groupId === g.id)) {
							const cid = courseByNode.get(o.entryNodeId);
							const name =
								cid !== undefined ? (titles.get(cid) ?? `Course #${cid}`) : null;
							if (name && !names.includes(name)) names.push(name);
						}
						return { id: g.id, title: g.title, courses: names };
					});
					return {
						id: p.id,
						slug: p.slug,
						title: p.title,
						description: p.description,
						coverImage: p.coverImage,
						priceLabel: p.priceLabel,
						priceNominal: p.priceNominal,
						courseCount: new Set(d.nodes.map((n) => n.courseId)).size,
						courses: seenCourses,
						groups
					};
				} catch {
					// Lewati Path yang gagal dimuat; jangan gagalkan seluruh daftar.
					return null;
				}
			})
		);
		return built.filter((p): p is LandingPath => p !== null);
	} catch {
		return [];
	}
}
