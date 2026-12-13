import type { PathNode } from '$lib/api/learning-paths';

/** Peran visual sebuah node di peta. */
export type PathNodeRole = 'start' | 'branch-entry' | 'converge' | 'plain';

/** Keterangan satu lapisan (mis. titik pilihan / titik gabung). */
export interface PathLayerNote {
	icon: string;
	text: string;
	classes: string;
}

export type PathNoteFor = (layer: PathNode[]) => PathLayerNote | null;

/** Data tampil satu node versi peserta (read-only). */
export interface PathPreviewDetails {
	title: string;
	statusText: string;
	requiredText: string;
	requiredOk: boolean;
	role: PathNodeRole;
}

/** Satu baris relasi (prasyarat / lanjutan) yang sudah diuraikan induk. */
export interface PathRelationPeer {
	id: number;
	peerKey: string;
	kind: string;
	dependency: string;
}

/** Nada teks instruktur di kartu node: ok (satu) / warn (kelebihan) / none (kosong). */
export type TeacherTone = 'ok' | 'warn' | 'none';
