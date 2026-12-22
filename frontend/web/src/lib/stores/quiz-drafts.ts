import type { QuizQuestion } from '$lib/data/material-details';

/** Draf kuis per materi (frontend-only, localStorage). */
export interface QuizDraft {
	title: string;
	intro: string;
	questions: QuizQuestion[];
	/** Nilai minimum 0–100 untuk dinyatakan lulus. Default 70. */
	passScore: number;
	updatedAt: string;
}

export const DEFAULT_PASS_SCORE = 70;

export function normalizePassScore(value: unknown): number {
	if (value === '' || value === null || value === undefined) return DEFAULT_PASS_SCORE;
	const n = typeof value === 'string' ? Number(value) : (value as number);
	if (!Number.isFinite(n)) return DEFAULT_PASS_SCORE;
	return Math.min(100, Math.max(0, Math.round(n)));
}

function quizKey(courseId: number, moduleId: string, materialId: string): string {
	return `materi-kuis-${courseId}-${moduleId}-${materialId}`;
}

/** Fallback kunci lama (masih bersegmen subId) agar draf lokal tidak hilang. */
function legacyQuizKey(courseId: number, moduleId: string, materialId: string): string | null {
	const prefix = `materi-kuis-${courseId}-${moduleId}-`;
	const suffix = `-${materialId}`;
	for (let i = 0; i < localStorage.length; i++) {
		const k = localStorage.key(i);
		if (k && k.startsWith(prefix) && k.endsWith(suffix) && k.length > prefix.length + suffix.length) return k;
	}
	return null;
}

function storageAvailable(): boolean {
	return typeof localStorage !== 'undefined';
}

export function blankQuizQuestion(): QuizQuestion {
	return { question: '', options: ['', '', '', ''], answer: 0, explanation: '' };
}

export function blankQuizDraft(title = ''): QuizDraft {
	return { title, intro: '', questions: [blankQuizQuestion()], passScore: DEFAULT_PASS_SCORE, updatedAt: '' };
}

/** Terima hanya URL berkas server; sisanya dibuang (anti-XSS lokal). */
function pickServerFile(v: unknown): string | undefined {
	if (typeof v !== 'string') return undefined;
	const s = v.trim().slice(0, 500);
	return s.startsWith('/api/v1/files/') ? s : undefined;
}

/** Muat draf kuis. Null bila belum ada / SSR / rusak. */
export function loadQuizDraft(
	courseId: number,
	moduleId: string,
	materialId: string
): QuizDraft | null {
	if (!storageAvailable()) return null;
	try {
		const raw =
			localStorage.getItem(quizKey(courseId, moduleId, materialId)) ??
			(() => {
				const legacy = legacyQuizKey(courseId, moduleId, materialId);
				return legacy ? localStorage.getItem(legacy) : null;
			})();
		if (!raw) return null;
		const parsed = JSON.parse(raw) as QuizDraft;
		if (!parsed || typeof parsed !== 'object' || !Array.isArray(parsed.questions)) return null;
		const questions = parsed.questions
			.filter((q) => q && typeof q === 'object')
			.map((q) => ({
				question: String(q.question ?? ''),
				options: Array.from({ length: 4 }, (_, i) => String(q.options?.[i] ?? '')),
				answer: Number.isInteger(q.answer) && q.answer >= 0 && q.answer < 4 ? q.answer : 0,
				explanation: String(q.explanation ?? ''),
				imageUrl: pickServerFile(q.imageUrl),
				audioUrl: pickServerFile(q.audioUrl),
				fileUrl: pickServerFile(q.fileUrl),
				fileName:
					typeof q.fileName === 'string' && q.fileName.trim()
						? q.fileName.trim().slice(0, 255)
						: undefined
			}));
		return {
			title: String(parsed.title ?? ''),
			intro: String(parsed.intro ?? ''),
			questions,
			passScore: normalizePassScore(
				(parsed as { passScore?: unknown }).passScore ?? DEFAULT_PASS_SCORE
			),
			updatedAt: String(parsed.updatedAt ?? '')
		};
	} catch {
		return null;
	}
}

/** Indeks memori materialId → passScore (hindari scan localStorage tiap panggil). */
const passScoreIndex = new Map<string, number>();

/** Simpan draf kuis. False bila storage penuh / tidak tersedia. */
export function saveQuizDraft(
	courseId: number,
	moduleId: string,
	materialId: string,
	draft: QuizDraft
): boolean {
	if (!storageAvailable()) return false;
	try {
		localStorage.setItem(quizKey(courseId, moduleId, materialId), JSON.stringify(draft));
		passScoreIndex.set(materialId, normalizePassScore(draft.passScore));
		return true;
	} catch {
		return false;
	}
}

/** Hapus draf kuis (dipakai saat draf basi vs server). */
export function clearQuizDraft(
	courseId: number,
	moduleId: string,
	materialId: string
): void {
	if (!storageAvailable()) return;
	passScoreIndex.delete(materialId);
	try {
		localStorage.removeItem(quizKey(courseId, moduleId, materialId));
		const legacy = legacyQuizKey(courseId, moduleId, materialId);
		if (legacy) localStorage.removeItem(legacy);
	} catch {
		// Abaikan.
	}
}

/** Validasi draf kuis untuk tombol simpan. */
export function validateQuizDraft(draft: QuizDraft): string | null {
	const raw = (draft as { passScore?: unknown }).passScore;
	if (raw === undefined || raw === null || raw === '') {
		// Kompatibilitas mundur: draf lama tanpa passScore dianggap 70.
		draft.passScore = DEFAULT_PASS_SCORE;
	} else {
		const num = Number(raw);
		if (!Number.isFinite(num) || num < 0 || num > 100)
			return 'Nilai minimum kelulusan harus 0–100.';
		draft.passScore = Math.round(num);
	}
	if (draft.questions.length === 0) return 'Tambahkan minimal 1 soal.';
	for (let i = 0; i < draft.questions.length; i++) {
		const q = draft.questions[i];
		if (!q.question.trim()) return `Soal ${i + 1} belum ada pertanyaan.`;
		for (let o = 0; o < 4; o++) {
			if (!q.options[o]?.trim()) return `Soal ${i + 1} opsi ${String.fromCharCode(65 + o)} masih kosong.`;
		}
		if (q.answer < 0 || q.answer > 3) return `Soal ${i + 1} belum ada kunci jawaban.`;
	}
	return null;
}

/**
 * Cari nilai minimum kelulusan untuk satu materialId tanpa tahu
 * courseId/moduleId/subId (dipakai sisi peserta pada browser yang sama).
 * Scan key `materi-kuis-*` yang berakhiran `-${materialId}`.
 */
export function findQuizPassScoreByMaterial(materialId: string): number | null {
	if (!storageAvailable() || !materialId) return null;
	// Cepat: indeks memori dari sesi ini (ditulis tiap saveQuizDraft).
	const cached = passScoreIndex.get(materialId);
	if (cached !== undefined) return cached;
	try {
		for (let i = 0; i < localStorage.length; i++) {
			const key = localStorage.key(i);
			if (!key?.startsWith('materi-kuis-') || !key.endsWith(`-${materialId}`)) continue;
			const raw = localStorage.getItem(key);
			if (!raw) continue;
			const parsed = JSON.parse(raw) as Partial<QuizDraft>;
			if (parsed && typeof parsed.passScore !== 'undefined') {
				const v = normalizePassScore(parsed.passScore);
				passScoreIndex.set(materialId, v);
				return v;
			}
		}
	} catch {
		return null;
	}
	return null;
}
