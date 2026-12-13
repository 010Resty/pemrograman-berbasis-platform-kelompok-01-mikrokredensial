import type { PathEdge, PathNode } from '$lib/api/learning-paths';
import type { PathNodeRole } from './types';

/** Node yang terjangkau dari node awal (BFS mengikuti arah edge). */
export function reachableNodeIds(nodes: PathNode[], edges: PathEdge[]): Set<number> {
	const seen = new Set<number>();
	const adj = new Map<number, number[]>();
	for (const e of edges) {
		const list = adj.get(e.fromNodeId) ?? [];
		list.push(e.toNodeId);
		adj.set(e.fromNodeId, list);
	}
	const stack = nodes.filter((n) => n.isStart).map((n) => n.id);
	while (stack.length > 0) {
		const u = stack.pop()!;
		if (seen.has(u)) continue;
		seen.add(u);
		for (const v of adj.get(u) ?? []) if (!seen.has(v)) stack.push(v);
	}
	return seen;
}

/** Lapisan visual: jalur terpanjang dari node awal (fixpoint, graph asiklik). */
export function computeLayers(nodes: PathNode[], edges: PathEdge[]): PathNode[][] {
	const depth = new Map<number, number>();
	for (const n of nodes) depth.set(n.id, n.isStart ? 0 : -1);
	let changed = true;
	let guard = 0;
	while (changed && guard < nodes.length + 2) {
		changed = false;
		guard++;
		for (const e of edges) {
			const d = depth.get(e.fromNodeId) ?? -1;
			if (d >= 0 && (depth.get(e.toNodeId) ?? -1) < d + 1) {
				depth.set(e.toNodeId, d + 1);
				changed = true;
			}
		}
	}
	const max = Math.max(0, ...[...depth.values()]);
	const out: PathNode[][] = Array.from({ length: max + 1 }, () => []);
	for (const n of nodes) out[Math.max(0, depth.get(n.id) ?? 0)]?.push(n);
	// Urutan tampil dalam satu lapisan mengikuti position.
	for (const l of out) l.sort((a, b) => (a.position ?? 0) - (b.position ?? 0));
	return out.filter((l) => l.length > 0);
}

/** Peran visual sebuah node: awal / pintu cabang / titik gabung / biasa. */
export function nodeRoleOf(n: PathNode, incoming: PathEdge[]): PathNodeRole {
	if (n.isStart) return 'start';
	if (incoming.some((e) => e.kind === 'branch')) return 'branch-entry';
	if (incoming.some((e) => e.kind === 'converge')) return 'converge';
	return 'plain';
}
