import type { PathNodeRole } from './types';

/**
 * Warna cerah solid untuk node ramping di peta admin (bukan putih/kaca):
 * awal biru, cabang ungu, gabungan hijau, biasa kuning terang — teks kontras
 * mengikuti latarnya (putih di atas biru/ungu/hijau, gelap di atas kuning).
 */
export function brightNodeBoxClasses(role: PathNodeRole): string {
	if (role === 'start') return 'border-blue-700 bg-blue-600 text-white shadow-lg shadow-blue-600/25';
	if (role === 'branch-entry') return 'border-violet-700 bg-violet-600 text-white shadow-lg shadow-violet-600/25';
	if (role === 'converge') return 'border-teal-800 bg-teal-700 text-white shadow-lg shadow-teal-700/25';
	return 'border-amber-500 bg-amber-400 text-slate-900 shadow-lg shadow-amber-400/30';
}

/** Warna kotak node menurut perannya (dipakai pratinjau peserta). */
export function roleBoxClasses(role: PathNodeRole): string {
	if (role === 'start') return 'border-blue-600 bg-blue-50/70 ring-1 ring-blue-600/30';
	if (role === 'branch-entry') return 'border-violet-300 bg-violet-50';
	if (role === 'converge') return 'border-emerald-300 bg-emerald-50';
	return 'border-slate-300 bg-amber-50/60';
}

/** Ikon + warna ikon menurut perannya (tanpa prefix `fa-solid`). */
export function roleIconClass(role: PathNodeRole): string {
	if (role === 'start') return 'fa-play text-blue-600';
	if (role === 'branch-entry') return 'fa-code-branch text-violet-500';
	if (role === 'converge') return 'fa-arrow-right-to-bracket text-emerald-600';
	return 'fa-book-open text-slate-400';
}
