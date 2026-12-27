import type { Course, CourseModule, Material } from './courses';
import { getModuleMaterials } from './courses';

/** Level hierarki pelatihan — discriminated union untuk type-safe traversal. */
export type TrainingLevel = 'pelatihan' | 'modul' | 'materi';

export interface TrainingNodeBase<L extends TrainingLevel> {
	level: L;
	path: string;
}

export type TrainingNode =
	| (TrainingNodeBase<'pelatihan'> & { course: Course })
	| (TrainingNodeBase<'modul'> & { course: Course; module: CourseModule; moduleIndex: number })
	| (TrainingNodeBase<'materi'> & {
			course: Course;
			module: CourseModule;
			moduleIndex: number;
			material: Material;
			materialIndex: number;
	  });

export interface TrainingStats {
	moduleCount: number;
	materialCount: number;
	byType: Record<Material['type'], number>;
	estimatedLabel: string;
}

export function flattenTrainingMaterials(course: Course): Material[] {
	return course.modules.flatMap((m) => getModuleMaterials(m));
}

export function getTrainingStats(course: Course): TrainingStats {
	const materials = flattenTrainingMaterials(course);
	const byType: TrainingStats['byType'] = {
		materi: 0,
		video: 0,
		bacaan: 0,
		audio: 0,
		foto: 0,
		kuis: 0,
		tugas: 0
	};
	for (const m of materials) {
		const k = m.type as keyof typeof byType;
		if (k in byType) byType[k] += 1;
		else byType.materi += 1;
	}
	return {
		moduleCount: course.modules.length,
		materialCount: materials.length,
		byType,
		estimatedLabel: `${course.modules.length} modul · ${materials.length} materi`
	};
}

export type ProgressReader = (id: string) => boolean;

export function moduleProgress(
	module: CourseModule,
	isDone: ProgressReader
): { done: number; total: number; percent: number } {
	const mats = getModuleMaterials(module);
	const done = mats.filter((m) => isDone(m.id)).length;
	const total = mats.length;
	return { done, total, percent: total === 0 ? 0 : Math.round((done / total) * 100) };
}

export function courseProgress(
	course: Course,
	isDone: ProgressReader
): { done: number; total: number; percent: number } {
	const mats = flattenTrainingMaterials(course);
	const done = mats.filter((m) => isDone(m.id)).length;
	const total = mats.length;
	return { done, total, percent: total === 0 ? 0 : Math.round((done / total) * 100) };
}

/** Cari lokasi materi dalam hierarki (modul + index materi). */
export function locateMaterial(
	course: Course,
	materialId: string
): Extract<TrainingNode, { level: 'materi' }> | null {
	for (let mi = 0; mi < course.modules.length; mi++) {
		const module = course.modules[mi];
		const idx = module.materials.findIndex((m) => m.id === materialId);
		if (idx >= 0) {
			return {
				level: 'materi',
				path: `/modules/${course.id}#${module.id}/${materialId}`,
				course,
				module,
				moduleIndex: mi,
				material: module.materials[idx],
				materialIndex: idx
			};
		}
	}
	return null;
}

/** Seleksi node roadmap untuk drawer info (modul). */
export type RoadmapSelection = {
	kind: 'module';
	module: CourseModule;
	moduleIndex: number;
	materialCount: number;
};

/** Ubah id node terpilih menjadi konteks info siap tampil. Null bila tak dikenal. */
export function resolveRoadmapSelection(
	modules: CourseModule[],
	id: string | null
): RoadmapSelection | null {
	if (!id) return null;
	for (let mi = 0; mi < modules.length; mi++) {
		const module = modules[mi];
		if (module.id === id) {
			return {
				kind: 'module',
				module,
				moduleIndex: mi,
				materialCount: module.materials.length
			};
		}
	}
	return null;
}

/** Breadcrumb label generik untuk setiap node: Pelatihan › Modul n › Materi. */
export function nodeBreadcrumb(node: TrainingNode): string[] {
	if (node.level === 'pelatihan') return [node.course.title];
	if (node.level === 'modul')
		return [node.course.title, `Modul ${node.moduleIndex + 1}: ${node.module.title}`];
	return [
		node.course.title,
		`Modul ${node.moduleIndex + 1}: ${node.module.title}`,
		node.material.title
	];
}

/* ---------- Geometri canvas roadmap (dipakai ulang publik + user) ---------- */

export const ROADMAP_NODE_W = 200;
export const ROADMAP_NODE_H = 56;

/** Palet editorial per modul. */
export interface RoadmapHue {
	from: string;
	to: string;
	soft: string;
	ink: string;
	ring: string;
	shadow: string;
}

export const ROADMAP_PALETTE: RoadmapHue[] = [
	{
		from: '#2563eb',
		to: '#1d4ed8',
		soft: '#eff6ff',
		ink: '#1d4ed8',
		ring: 'rgb(37 99 235 / 30%)',
		shadow: 'rgb(29 78 216 / 40%)'
	},
	{
		from: '#0284c7',
		to: '#075985',
		soft: '#f0f9ff',
		ink: '#0369a1',
		ring: 'rgb(2 132 199 / 30%)',
		shadow: 'rgb(7 89 133 / 40%)'
	},
	{
		from: '#1e3a8a',
		to: '#0f172a',
		soft: '#eef2f7',
		ink: '#1e3a8a',
		ring: 'rgb(30 58 138 / 30%)',
		shadow: 'rgb(15 23 42 / 42%)'
	},
	{
		from: '#0ea5e9',
		to: '#0369a1',
		soft: '#f0f9ff',
		ink: '#0284c7',
		ring: 'rgb(14 165 233 / 30%)',
		shadow: 'rgb(3 105 161 / 40%)'
	},
	{
		from: '#475569',
		to: '#1e293b',
		soft: '#f1f5f9',
		ink: '#334155',
		ring: 'rgb(71 85 105 / 30%)',
		shadow: 'rgb(30 41 59 / 42%)'
	},
	{
		from: '#0d9488',
		to: '#115e59',
		soft: '#effaf8',
		ink: '#0f766e',
		ring: 'rgb(13 148 136 / 30%)',
		shadow: 'rgb(17 94 89 / 40%)'
	}
];

export function roadmapHue(index: number): RoadmapHue {
	const n = ROADMAP_PALETTE.length;
	return ROADMAP_PALETTE[((index % n) + n) % n];
}

/** Hijau status untuk node yang sudah tuntas (konsisten di semua hue). */
export const ROADMAP_DONE_HUE: RoadmapHue = {
	from: '#16a34a',
	to: '#15803d',
	soft: '#edf7f0',
	ink: '#15803d',
	ring: 'rgb(22 163 74 / 30%)',
	shadow: 'rgb(21 128 61 / 40%)'
};

export interface RoadmapFlowNode {
	id: string;
	label: string;
	x: number;
	y: number;
	kind: 'module';
}

export interface RoadmapCurve {
	key: string;
	d: string;
}

export interface RoadmapLayout {
	nodes: RoadmapFlowNode[];
	connections: Array<[string, string]>;
	curves: RoadmapCurve[];
	w: number;
	h: number;
}

const ROADMAP_Y0 = 76;
const ROADMAP_PAD = 64;
const ROADMAP_SIDE_GAP = 48;
const ROADMAP_SUB_STEP = 78;
const ROADMAP_MODULE_GAP = 76;
const ROADMAP_CURVE_BOW = 14;

/**
 * Hitung posisi node + garis canvas roadmap dari data modul.
 * Modul mengalir vertikal di sumbu tengah: Modul 1 → Modul 2 →
 * seterusnya, dihubungkan kurva Bezier halus yang sedikit
 * melengkung (bukan garis lurus kaku / siku). Deterministik.
 */
export function computeRoadmapLayout(modules: CourseModule[]): RoadmapLayout {
	const cx = ROADMAP_PAD + ROADMAP_NODE_W / 2;
	const nodes: RoadmapFlowNode[] = [];
	const connections: Array<[string, string]> = [];
	const curves: RoadmapCurve[] = [];
	let cursor = ROADMAP_Y0;
	modules.forEach((m, i) => {
		const modCy = cursor;
		nodes.push({
			id: m.id,
			label: m.title,
			x: cx - ROADMAP_NODE_W / 2,
			y: modCy - ROADMAP_NODE_H / 2,
			kind: 'module'
		});
		if (i > 0) {
			connections.push([modules[i - 1].id, m.id]);
			const prevCy = modCy - ROADMAP_MODULE_GAP - ROADMAP_NODE_H;
			const y1 = prevCy + ROADMAP_NODE_H / 2;
			const y2 = modCy - ROADMAP_NODE_H / 2;
			const midY = (y1 + y2) / 2;
			const bow = ROADMAP_CURVE_BOW;
			curves.push({
				key: `m${i}`,
				d: `M ${cx} ${y1} C ${cx + bow} ${midY}, ${cx + bow} ${midY}, ${cx} ${y2}`
			});
		}
		cursor = modCy + ROADMAP_NODE_H / 2 + ROADMAP_MODULE_GAP;
	});
	return {
		nodes,
		connections,
		curves,
		w: cx + ROADMAP_NODE_W / 2 + ROADMAP_PAD,
		h: modules.length > 0 ? cursor - ROADMAP_MODULE_GAP + ROADMAP_PAD : 200
	};
}
/* ---------- Navigasi belajar (materi pertama yang belum selesai) ---------- */

/** Materi pertama yang belum selesai dalam daftar, atau undefined bila tuntas. */
export function firstUnfinishedMaterial(
	materials: Material[],
	isDone: ProgressReader
): Material | undefined {
	return materials.find((m) => !isDone(m.id));
}

/** Materi pertama yang belum selesai dalam satu modul (urutan flatten). */
export function firstUnfinishedInModule(
	module: CourseModule,
	isDone: ProgressReader
): Material | undefined {
	return firstUnfinishedMaterial(getModuleMaterials(module), isDone);
}

/** Materi pertama yang belum selesai dalam satu kursus + konteks modulnya. */
export function firstUnfinishedInCourse(
	course: Course,
	isDone: ProgressReader
): { module: CourseModule; moduleIndex: number; material: Material } | null {
	return firstUnfinishedInModules(course.modules, isDone);
}

/** Materi pertama yang belum selesai dalam daftar modul + konteks modulnya. */
export function firstUnfinishedInModules(
	modules: CourseModule[],
	isDone: ProgressReader
): { module: CourseModule; moduleIndex: number; material: Material } | null {
	for (let i = 0; i < modules.length; i++) {
		const mat = firstUnfinishedInModule(modules[i], isDone);
		if (mat) return { module: modules[i], moduleIndex: i, material: mat };
	}
	return null;
}
