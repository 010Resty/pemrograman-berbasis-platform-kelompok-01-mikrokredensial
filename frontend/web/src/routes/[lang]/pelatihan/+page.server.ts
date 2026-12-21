import type { PageServerLoad } from './$types';
import { getLandingPathsServer } from '$lib/server/public-catalog';

/**
 * SSR roadmap Learning Path terbit (cermin katalog /pelatihan) agar crawler
 * dan kunjungan pertama tidak melihat daftar kosong. Batas 100 mengikuti
 * batas daftar publik backend; detail tiap Path diambil paralel di helper.
 */
export const load: PageServerLoad = async ({ url, setHeaders }) => {
	setHeaders({ 'cache-control': 'public, max-age=60, stale-while-revalidate=300' });
	return {
		origin: url.origin,
		paths: await getLandingPathsServer(100)
	};
};
