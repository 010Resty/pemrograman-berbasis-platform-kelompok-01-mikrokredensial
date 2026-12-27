import type { PathNodeRole } from './types';

/**
 * Kartu node admin mengikuti mockup builder: kartu putih dengan aksen
 * warna per peran (awal biru, cabang ungu, gabungan hijau, biasa slate).
 * Teks tetap gelap di atas putih agar terbaca dan konsisten design system.
 */
export function adminNodeBoxClasses(role: PathNodeRole): string {
	if (role === 'start') return 'border-blue-600/50 bg-white';
	if (role === 'branch-entry') return 'border-violet-400/60 bg-white';
	if (role === 'converge') return 'border-emerald-500/60 bg-white';
	return 'border-slate-300 bg-white';
}

/** Label peran node (dipakai chip di kartu + badge panel konfigurasi). */
export function adminRoleLabel(role: PathNodeRole, isRequired: boolean): string {
	if (role === 'start') return 'Awal';
	if (role === 'branch-entry') return 'Pilihan cabang';
	if (role === 'converge') return 'Titik gabung';
	return isRequired ? 'Tahap wajib' : 'Tahap';
}

/** Kelas chip kode/label kecil di kartu node menurut perannya. */
export function adminRoleChipClasses(role: PathNodeRole): string {
	if (role === 'start') return 'bg-blue-50 text-blue-700';
	if (role === 'branch-entry') return 'bg-violet-50 text-violet-700';
	if (role === 'converge') return 'bg-emerald-50 text-emerald-700';
	return 'bg-slate-100 text-slate-600';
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
