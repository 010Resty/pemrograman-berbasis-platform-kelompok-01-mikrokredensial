import type { PathNodeRole } from './types';

/** Warna kotak node menurut perannya (dipakai peta admin & pratinjau peserta). */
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
