<!-- Perender lapisan peta generik: dipakai peta admin (tone editor)
	dan pratinjau peserta (tone preview). Isi tiap node disuplai
	induk lewat snippet `children` agar komponen ini tetap mandiri.

	Garis alur digambar sebagai overlay SVG dari posisi node yang
	sebenarnya (diukur setelah layout): tiap edge menjadi garis siku
	dari tengah bawah node sumber ke tengah atas node tujuan dengan
	ujung panah — jadi kursus sesudah cabang menunjuk ke cabang
	sumbernya, bukan ke tengah generik. Mitra edges boleh kosong
	(tanpa garis) untuk pemakai yang belum menyuplai relasi. -->
<script lang="ts">
	import { onMount } from 'svelte';
	import type { Snippet } from 'svelte';
	import type { PathEdge, PathNode } from '$lib/api/learning-paths';
	import type { PathNoteFor } from './types';

	interface Props {
		layers: PathNode[][];
		edges?: PathEdge[];
		noteFor?: PathNoteFor;
		tone?: 'editor' | 'preview';
		emptyText?: string;
		endText?: string;
		children: Snippet<[PathNode]>;
	}

	let {
		layers,
		edges,
		noteFor,
		tone = 'editor',
		emptyText,
		endText = 'Selesai',
		children
	}: Props = $props();

	const connector = $derived(tone === 'preview' ? 'bg-blue-300' : 'bg-slate-300');
	const endBadge = $derived(tone === 'preview' ? 'bg-blue-600' : 'bg-slate-900');
	const strokeFor = (kind: string): string =>
		kind === 'branch'
			? '#8b5cf6'
			: kind === 'converge'
				? '#14b8a6'
				: tone === 'preview'
					? '#93c5fd'
					: '#94a3b8';
	/** Latar lembut per lapisan: cabang ungu, gabungan teal, lainnya transparan. */
	const layerTints = $derived(
		layers.map((layer) => {
			const ids = new Set(layer.map((n) => n.id));
			const kinds = new Set((edges ?? []).filter((e) => ids.has(e.toNodeId)).map((e) => e.kind));
			return kinds.has('branch') ? 'branch' : kinds.has('converge') ? 'converge' : 'plain';
		})
	);
	const markerId = $derived(`path-arrow-${tone}-${Math.random().toString(36).slice(2, 8)}`);

	let measureEl = $state<HTMLDivElement | null>(null);
	let edgePaths = $state<Array<{ d: string; kind: string }>>([]);
	let svgSize = $state({ w: 0, h: 0 });
	let layerShifts = $state<number[]>([]);

	/** Posisi layout murni (offset, mengabaikan transform) relatif ke measureEl. */
	function layoutPos(): Map<number, { x: number; y: number; w: number; h: number }> {
		const pos = new Map<number, { x: number; y: number; w: number; h: number }>();
		if (!measureEl) return pos;
		measureEl.querySelectorAll('[data-node-id]').forEach((el) => {
			const id = Number(el.getAttribute('data-node-id'));
			let x = 0;
			let y = 0;
			let node: HTMLElement | null = el as HTMLElement;
			while (node && node !== measureEl) {
				x += node.offsetLeft;
				y += node.offsetTop;
				node = node.offsetParent as HTMLElement | null;
			}
			pos.set(id, { x, y, w: (el as HTMLElement).offsetWidth, h: (el as HTMLElement).offsetHeight });
		});
		return pos;
	}

	/**
	 * Geser tiap lapisan agar sejajar dengan sumber relasinya di lapisan atas:
	 * tengah baris diselaraskan ke rata-rata tengah node sumber (cabang dari
	 * satu pemisah sejajar di bawahnya; gabungan sejajar di bawah kelompok
	 * cabangnya). Tanpa sumber masuk, shift 0 (tetap terpusat oleh layout).
	 */
	function computeShifts(layout: Map<number, { x: number; w: number }>): number[] {
		if (!measureEl || !edges?.length) return layers.map(() => 0);
		const hostWidth = measureEl.offsetWidth;
		return layers.map((layer) => {
			const first = layout.get(layer[0]?.id ?? -1);
			const last = layout.get(layer[layer.length - 1]?.id ?? -1);
			if (!first || !last) return 0;
			const ids = new Set(layer.map((n) => n.id));
			const sources = [...new Set(edges.filter((e) => ids.has(e.toNodeId)).map((e) => e.fromNodeId))];
			const centers = sources
				.map((id) => layout.get(id))
				.filter((p): p is { x: number; w: number } => Boolean(p))
				.map((p) => p.x + p.w / 2);
			if (centers.length === 0) return 0;
			const desired = centers.reduce((a, b) => a + b, 0) / centers.length;
			const current = (first.x + last.x + last.w) / 2;
			let shift = desired - current;
			shift = Math.max(shift, -first.x);
			const maxShift = hostWidth - (last.x + last.w);
			if (maxShift >= 0) shift = Math.min(shift, maxShift);
			return Math.abs(shift) < 1 ? 0 : shift;
		});
	}

	function measureEdges() {
		if (!measureEl || !edges?.length) {
			edgePaths = [];
			return;
		}
		const base = measureEl.getBoundingClientRect();
		const pos = new Map<number, { x: number; y: number; w: number; h: number }>();
		measureEl.querySelectorAll('[data-node-id]').forEach((el) => {
			const id = Number(el.getAttribute('data-node-id'));
			const r = el.getBoundingClientRect();
			pos.set(id, { x: r.left - base.left, y: r.top - base.top, w: r.width, h: r.height });
		});
		const out: Array<{ d: string; kind: string }> = [];
		for (const e of edges) {
			const a = pos.get(e.fromNodeId);
			const b = pos.get(e.toNodeId);
			if (!a || !b) continue;
			const x1 = a.x + a.w / 2;
			const y1 = a.y + a.h;
			const x2 = b.x + b.w / 2;
			const y2 = b.y;
			if (y2 <= y1) continue;
			const midY = y1 + Math.max(10, (y2 - y1) / 2);
			out.push({ d: `M ${x1} ${y1} V ${midY} H ${x2} V ${y2}`, kind: e.kind });
		}
		edgePaths = out;
		svgSize = { w: measureEl.offsetWidth, h: measureEl.offsetHeight };
	}

	function measure() {
		if (!measureEl) return;
		const shifts = computeShifts(layoutPos());
		const changed =
			shifts.length !== layerShifts.length ||
			shifts.some((s, i) => Math.abs(s - (layerShifts[i] ?? 0)) >= 1);
		layerShifts = shifts;
		if (changed) {
			// Transform baru diterapkan renderer; gambar ulang garis sesudahnya.
			requestAnimationFrame(measureEdges);
		} else {
			measureEdges();
		}
	}

	$effect(() => {
		// Ukur ulang setiap layers/edges berubah (mis. panel node terbuka).
		void layers;
		void edges;
		const raf = requestAnimationFrame(measure);
		return () => cancelAnimationFrame(raf);
	});

	onMount(() => {
		if (!measureEl) return;
		const ro = new ResizeObserver(() => measure());
		ro.observe(measureEl);
		window.addEventListener('resize', measure);
		measure();
		return () => {
			ro.disconnect();
			window.removeEventListener('resize', measure);
		};
	});
</script>

{#if layers.length === 0}
	{#if emptyText}
		<p class="mt-3 text-xs text-slate-500">{emptyText}</p>
	{/if}
{:else}
	<div class="overflow-x-auto bg-[radial-gradient(circle_at_1px_1px,rgba(100,116,139,0.16)_1px,transparent_0)] bg-[size:22px_22px] pb-1">
		<div bind:this={measureEl} class="relative mx-auto w-fit min-w-full px-1">
			<svg
				class="pointer-events-none absolute top-0 left-0 z-0"
				width={svgSize.w}
				height={svgSize.h}
				viewBox={`0 0 ${svgSize.w} ${svgSize.h}`}
				aria-hidden="true"
			>
				<defs>
					{#each ['requires', 'branch', 'converge'] as kind (kind)}
						<marker
							id={`${markerId}-${kind}`}
							viewBox="0 0 8 8"
							refX="7"
							refY="4"
							markerWidth="7"
							markerHeight="7"
							orient="auto-start-reverse"
						>
							<path d="M 0 0 L 8 4 L 0 8 z" fill={strokeFor(kind)}></path>
						</marker>
					{/each}
				</defs>
				{#each edgePaths as entry, i (i)}
					<path
						d={entry.d}
						fill="none"
						stroke={strokeFor(entry.kind)}
						stroke-width="2.5"
						marker-end={`url(#${markerId}-${entry.kind})`}
					></path>
				{/each}
			</svg>
			<ol class="relative z-10 mt-3 space-y-0">
				{#each layers as layer, li (li)}
					{@const note = noteFor?.(layer)}
					<li class="py-3.5">
						{#if note}
							<p
								class={`mx-auto mb-2 flex w-fit max-w-full items-center gap-1.5 border px-3 py-1 text-center text-[11px] font-bold ${note.classes}`}
							>
								<i class={`fa-solid ${note.icon}`} aria-hidden="true"></i> {note.text}
							</p>
						{/if}
						<div class={`mx-auto w-fit max-w-full border px-3 py-2.5 ${layerTints[li] === 'branch' ? 'border-violet-200 bg-violet-50/70' : layerTints[li] === 'converge' ? 'border-teal-200 bg-teal-50/80' : 'border-transparent bg-transparent'}`} style:transform={layerShifts[li] ? `translateX(${layerShifts[li]}px)` : undefined}>
							<div class="flex justify-center">
							<div class="flex w-fit gap-6 [&>*]:shrink-0">
								{#each layer as n (n.id)}
									<div class="flex flex-col items-center" data-node-id={n.id}>
										{@render children(n)}
									</div>
								{/each}
							</div>
						</div>
						</div>
					</li>
				{/each}
				<li>
					<div
						class="flex justify-center {tone === 'preview' ? 'py-1' : 'pt-1'}"
						aria-hidden="true"
					>
						<span class={`flex h-7 w-px ${connector}`}></span>
					</div>
					<p
						class={`mx-auto flex w-fit items-center gap-1.5 rounded-full px-3 py-1 text-center text-[11px] font-bold text-white ${endBadge}`}
					>
						<i class="fa-solid fa-flag-checkered" aria-hidden="true"></i> {endText}
					</p>
				</li>
			</ol>
		</div>
	</div>
{/if}
