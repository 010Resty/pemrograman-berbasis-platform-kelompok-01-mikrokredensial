<!-- Perender lapisan peta generik: dipakai peta admin (tone editor)
	dan pratinjau peserta (tone preview). Isi tiap node disuplai
	induk lewat snippet `children` agar komponen ini tetap mandiri.

	Garis alur digambar sebagai overlay SVG dari posisi node yang
	sebenarnya (diukur setelah layout): tiap edge menjadi kurva kubik
	halus dari tengah bawah node sumber ke tengah atas node tujuan
	dengan ujung panah — jadi kursus sesudah cabang menunjuk ke cabang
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
		/** Skala zoom kanvas dari induk (1 = normal); pengukuran SVG dibagi nilai ini. */
		zoom?: number;
		children: Snippet<[PathNode]>;
	}

	let {
		layers,
		edges,
		noteFor,
		tone = 'editor',
		emptyText,
		endText = 'Selesai',
		zoom = 1,
		children
	}: Props = $props();

	const connector = $derived(tone === 'preview' ? 'bg-blue-300' : 'bg-slate-300');
	const endBadge = $derived(tone === 'preview' ? 'bg-blue-600' : 'bg-slate-900');
	const strokeFor = (kind: string): string =>
		kind === 'branch'
			? '#8b5cf6'
			: kind === 'converge'
				? '#10b981'
				: tone === 'preview'
					? '#93c5fd'
					: '#2563eb';
	/** Nada lapisan: gabungan diberi latar lembut; cabang & lainnya transparan (tanpa kotak). */
	const layerTints = $derived(
		layers.map((layer) => {
			const ids = new Set(layer.map((n) => n.id));
			const kinds = new Set((edges ?? []).filter((e) => ids.has(e.toNodeId)).map((e) => e.kind));
			return kinds.has('branch') ? 'branch' : kinds.has('converge') ? 'converge' : 'plain';
		})
	);
	const markerId = $derived(`path-arrow-${tone}-${Math.random().toString(36).slice(2, 8)}`);

	/**
	 * Jarak antar-node per lapisan. Lapisan yang memberi makan cabang
	 * (jumlah anak berikutnya lebih banyak dari node-nya, atau satu node
	 * bercabang dua+) direnggangkan dua kali lipat agar node cabang atas
	 * punya ruang menjadi tengah bagi cabang turunannya di bawah.
	 */
	const layerGaps = $derived(
		layers.map((layer, li) => {
			const base = tone === 'editor' ? 64 : 24;
			if (tone !== 'editor' || !edges?.length) return base;
			const childTargets = new Set(
				edges.filter((e) => layer.some((n) => n.id === e.fromNodeId)).map((e) => e.toNodeId)
			);
			const anyBranching = layer.some(
				(n) => new Set(edges.filter((e) => e.fromNodeId === n.id).map((e) => e.toNodeId)).size > 1
			);
			return childTargets.size > layer.length || anyBranching ? 128 : base;
		})
	);

	let measureEl = $state<HTMLDivElement | null>(null);
	/**
	 * Delta ujung tiap edge dalam koordinat layout (dibagi zoom CSS induk).
	 * Garis digambar SVG kecil yang melekat pada kartu sumber, dimulai dari
	 * tengah bawah kartu itu — jadi selalu menempel ke node saat zoom berubah.
	 */
	let edgeDeltas = $state(new Map<number, { dx: number; dy: number; kind: string }>());
	/** Geseran horizontal per node (selaras ke induknya, lihat computeNodeShifts). */
	let nodeShifts = $state(new Map<number, number>());
	/** Lebar minimum kanvas editor: ruang napas ekstra di kedua sisi agar
	 * lapisan cabang bertingkat bisa sejajar di tengah node pemisahnya
	 * tanpa terdesak ke pinggir (dihitung dari lapisan terlebar).
	 * Zoom kanvas memakai CSS `zoom` dari induk (layout ikut berubah),
	 * jadi pengukuran di sini selalu dalam koordinat layout yang sama. */
	let hostMinW = $state(0);

	/**
	 * Posisi layout murni relatif ke measureEl, selalu dalam koordinat
	 * layout (tidak terpengaruh zoom CSS induk): rect visual dibagi zoom,
	 * lalu geseran yang sedang diterapkan pada node itu dikurangkan lagi
	 * agar pengukuran tidak mengandung umpan balik dari render sebelumnya.
	 * (offsetLeft/offsetWidth ikut berubah oleh zoom sehingga tidak
	 * konsisten saat kanvas diperkecil/diperbesar.)
	 */
	function layoutPos(): Map<number, { x: number; y: number; w: number; h: number }> {
		const pos = new Map<number, { x: number; y: number; w: number; h: number }>();
		if (!measureEl) return pos;
		const base = measureEl.getBoundingClientRect();
		const z = zoom || 1;
		measureEl.querySelectorAll('[data-node-id]').forEach((el) => {
			const id = Number(el.getAttribute('data-node-id'));
			const r = el.getBoundingClientRect();
			const applied = nodeShifts.get(id) ?? 0;
			pos.set(id, {
				x: (r.left - base.left) / z - applied,
				y: (r.top - base.top) / z,
				w: r.width / z,
				h: r.height / z
			});
		});
		return pos;
	}

	/** Lebar layout murni kanvas (rect dibagi zoom induk). */
	function layoutHostWidth(): number {
		if (!measureEl) return 0;
		return measureEl.getBoundingClientRect().width / (zoom || 1);
	}

	/**
	 * Geseran horizontal per node, dihitung berantai dari atas ke bawah
	 * berdasarkan posisi sumber yang efektif (termasuk geserannya):
	 * - node tunggal sejajar tepat di bawah induknya;
	 * - kelompok saudara dari satu induk dipusatkan sebagai kelompok
	 *   sehingga induk berada di tengah-tengah cabang berikutnya;
	 * - titik gabung berada di tengah rata-rata sumbernya;
	 * - jarak minimum antar tetangga satu lapisan selalu dijaga.
	 * Bila `hostWidth` diberikan, geseran dijepit di dalam kanvas efektif
	 * (dengan tambahan margin pelebaran di sisi kiri).
	 */
	function computeNodeShifts(
		layout: Map<number, { x: number; w: number }>,
		hostWidth: number | null,
		expandMargin = 0
	): Map<number, number> {
		const result = new Map<number, number>();
		if (!measureEl || !edges?.length) return result;
		const effCenter = (id: number): number | null => {
			const p = layout.get(id);
			return p ? p.x + p.w / 2 + (result.get(id) ?? 0) : null;
		};
		// Lebar subtree tiap node (rekursif ke semua keturunannya): node
		// yang di bawahnya bercabang lagi mendapat alokasi lebih lebar,
		// sehingga subtree-subtree berbeda menempati wilayahnya sendiri
		// dan tidak tercampur — makin dalam cabangnya, makin lebar ruangnya.
		const orderIndex = new Map<number, number>();
		layers.flat().forEach((n, i) => orderIndex.set(n.id, i));
		const childrenOf = (id: number): number[] =>
			[...new Set(edges.filter((e) => e.fromNodeId === id).map((e) => e.toNodeId))].sort(
				(a, b) => (orderIndex.get(a) ?? 0) - (orderIndex.get(b) ?? 0)
			);
		const subtreeGap = tone === 'editor' ? 64 : 24;
		const subtreeWidth = (id: number, seen = new Set<number>()): number => {
			const w = layout.get(id)?.w ?? 260;
			if (seen.has(id)) return w;
			seen.add(id);
			const kids = childrenOf(id).filter((k) => !seen.has(k));
			if (kids.length === 0) return w;
			const sum =
				kids.reduce((a, k) => a + subtreeWidth(k, seen), 0) + subtreeGap * (kids.length - 1);
			return Math.max(w, sum);
		};
		layers.forEach((layer) => {
			interface Item {
				n: PathNode;
				x: number;
				w: number;
				/** Lebar alokasi subtree node ini (termasuk semua cabang di bawahnya). */
				reqW: number;
				desired: number;
				/**
				 * Berjangkar lurus di bawah induknya (anak tunggal / anak tengah
				 * dari jumlah ganjil): tetangga yang mengalah saat jarak kurang,
				 * bukan node ini yang bergeser.
				 */
				pinned?: boolean;
			}
			const items: Item[] = [];
			for (const n of layer) {
				const p = layout.get(n.id);
				if (p)
					items.push({ n, x: p.x, w: p.w, reqW: subtreeWidth(n.id), desired: p.x + p.w / 2 });
			}
			if (items.length === 0) return;
			const srcOf = (n: PathNode): number[] => [
				...new Set(edges.filter((e) => e.toNodeId === n.id).map((e) => e.fromNodeId))
			];
			// Kelompok saudara: node-node satu lapisan dari induk tunggal yang sama.
			const siblingGroups = new Map<number, Item[]>();
			for (const it of items) {
				const s = srcOf(it.n);
				if (s.length === 1) siblingGroups.set(s[0]!, [...(siblingGroups.get(s[0]!) ?? []), it]);
			}
			for (const it of items) {
				const s = srcOf(it.n);
				if (s.length === 0) continue;
				const centers = s.map(effCenter).filter((v): v is number => v !== null);
				if (centers.length === 0) continue;
				const avg = centers.reduce((a, b) => a + b, 0) / centers.length;
				if (s.length === 1) {
					const grp = siblingGroups.get(s[0]!) ?? [];
					if (grp.length > 1) {
						// Pusatkan kelompok secara simetris di bawah induknya berdasarkan
						// jumlah anak: langkah antar-tengah diambil dari pasangan alokasi
						// subtree terlebar, sehingga anak tengah (jumlah ganjil) lurus
						// tepat di bawah induk — tidak bergeser mengikuti lebar subtree.
						const step = Math.max(
							subtreeGap,
							...grp.slice(1).map((g, i) => (g.reqW + grp[i]!.reqW) / 2 + subtreeGap)
						);
						const idx = grp.indexOf(it);
						it.desired = avg + (idx - (grp.length - 1) / 2) * step;
						if (grp.length % 2 === 1 && idx === (grp.length - 1) / 2) it.pinned = true;
						continue;
					}
					// Anak tunggal: lurus tepat di bawah induknya.
					it.pinned = true;
				}
				it.desired = avg;
			}
			// Jaga jarak minimum antar tetangga berdasarkan lebar alokasi
			// subtree masing-masing lewat relaksasi dua arah berulang:
			// node berjangkar (lurus di bawah induk) tidak bergerak —
			// tetangganya yang mengalah; node lain berbagi geseran.
			// (Cara lama mendorong semua ke kanan sehingga lapisan
			// berikutnya ikut bergeser makin ke kanan.)
			for (let pass = 0; pass < 80; pass++) {
				let moved = false;
				for (let i = 1; i < items.length; i++) {
					const prev = items[i - 1]!;
					const cur = items[i]!;
					const minC = (prev.reqW + cur.reqW) / 2 + subtreeGap;
					const deficit = minC - (cur.desired - prev.desired);
					if (deficit <= 0) continue;
					if (prev.pinned && !cur.pinned) {
						cur.desired += deficit;
					} else if (cur.pinned && !prev.pinned) {
						prev.desired -= deficit;
					} else if (prev.pinned && cur.pinned) {
						cur.desired += deficit;
					} else {
						prev.desired -= deficit / 2;
						cur.desired += deficit / 2;
					}
					moved = true;
				}
				if (!moved) break;
			}
			for (const it of items) {
				let shift = it.desired - (it.x + it.w / 2);
				if (hostWidth !== null) {
					shift = Math.max(shift, -(it.x + expandMargin));
					const maxShift = hostWidth - (it.x + it.w);
					if (maxShift >= 0) shift = Math.min(shift, maxShift);
				}
				result.set(it.n.id, Math.abs(shift) < 1 ? 0 : shift);
			}
		});
		return result;
	}

	function measureEdges() {
		if (!measureEl || !edges?.length) {
			edgeDeltas = new Map();
			return;
		}
		const base = measureEl.getBoundingClientRect();
		const z = zoom || 1;
		const pos = new Map<number, { x: number; y: number; w: number; h: number }>();
		measureEl.querySelectorAll('[data-node-id]').forEach((el) => {
			const id = Number(el.getAttribute('data-node-id'));
			const r = el.getBoundingClientRect();
			pos.set(id, {
				x: (r.left - base.left) / z,
				y: (r.top - base.top) / z,
				w: r.width / z,
				h: r.height / z
			});
		});
		// Delta dari tengah bawah node sumber ke tengah atas node tujuan,
		// dalam koordinat layout (rect dibagi zoom CSS induk) — dipakai
		// SVG lokal yang melekat pada kartu sumber.
		const out = new Map<number, { dx: number; dy: number; kind: string }>();
		for (const e of edges) {
			const a = pos.get(e.fromNodeId);
			const b = pos.get(e.toNodeId);
			if (!a || !b) continue;
			const dx = b.x + b.w / 2 - (a.x + a.w / 2);
			const dy = b.y - (a.y + a.h);
			if (dy <= 0) continue;
			out.set(e.id, { dx, dy, kind: e.kind });
		}
		edgeDeltas = out;
	}

	function measure() {
		if (!measureEl) return;
		const layout = layoutPos();
		// Kanvas editor diperlebar melebihi lapisan terlebar, dan bila
		// penyelarasan ideal sebuah lapisan cabang masih keluar tepi
		// (cabang bertingkat: node atas harus di tengah cabang bawah),
		// kanvas diperlebar lagi sebesar kekurangan itu di kedua sisi —
		// bukan berhenti di pinggir. Lapisan terpusat oleh margin auto,
		// jadi melebarkan kanvas sebesar Δ menambah ruang Δ/2 per sisi.
		let contentW = 0;
		const hostWNow = layoutHostWidth();
		for (const layer of layers) {
			const f = layout.get(layer[0]?.id ?? -1);
			const l = layout.get(layer[layer.length - 1]?.id ?? -1);
			if (f && l) contentW = Math.max(contentW, l.x + l.w - f.x);
		}
		// Kekurangan ruang dari geser ideal per node (belum di-clamp):
		// kanvas diperlebar dua kali lipatnya agar muat di kedua sisi.
		const idealShifts = computeNodeShifts(layout, null);
		let overflow = 0;
		for (const layer of layers) {
			const f = layout.get(layer[0]?.id ?? -1);
			const l = layout.get(layer[layer.length - 1]?.id ?? -1);
			if (!f || !l) continue;
			const dFirst = idealShifts.get(layer[0]?.id ?? -1) ?? 0;
			const dLast = idealShifts.get(layer[layer.length - 1]?.id ?? -1) ?? 0;
			overflow = Math.max(overflow, -(f.x + dFirst), l.x + l.w + dLast - hostWNow);
		}
		const wantHostW =
			tone === 'editor' && contentW > 0
				? Math.max(contentW + 192, hostWNow + Math.max(0, overflow) * 2)
				: 0;
		if (Math.abs(wantHostW - hostMinW) > 1) hostMinW = wantHostW;
		const expand = Math.max(0, wantHostW - hostWNow);
		const shifts = computeNodeShifts(layout, Math.max(hostWNow, wantHostW), expand / 2);
		const changed =
			shifts.size !== nodeShifts.size ||
			[...shifts].some(([id, v]) => Math.abs(v - (nodeShifts.get(id) ?? 0)) >= 1);
		nodeShifts = shifts;
		if (changed) {
			// Transform baru diterapkan renderer; gambar ulang garis sesudahnya.
			requestAnimationFrame(measureEdges);
		} else {
			measureEdges();
		}
	}

	$effect(() => {
		// Ukur ulang setiap layers/edges/zoom berubah (mis. panel node terbuka).
		void layers;
		void edges;
		void zoom;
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
		<div bind:this={measureEl} class="relative mx-auto w-fit min-w-full px-1" style:min-width={hostMinW ? `${hostMinW}px` : undefined}>
			<ol class="relative z-10 mt-3 space-y-0">
				{#each layers as layer, li (li)}
					{@const note = noteFor?.(layer)}
					<li class={tone === 'editor' ? 'py-5' : 'py-3.5'}>
						{#if note}
							<p
								class={`mx-auto mb-2 flex w-fit max-w-full items-center gap-1.5 rounded-full border px-3 py-1 text-center text-[11px] font-bold ${note.classes}`}
							>
								<i class={`fa-solid ${note.icon}`} aria-hidden="true"></i> {note.text}
							</p>
						{/if}
						<div class={`mx-auto w-fit max-w-full border px-3 py-2.5 ${layerTints[li] === 'converge' ? 'rounded-lg border-emerald-200 bg-emerald-50/60' : 'border-transparent bg-transparent'}`}>
							<div class="flex justify-center">
							<div class="flex w-fit [&>*]:shrink-0" style:gap={`${layerGaps[li] ?? 24}px`}>
								{#each layer as n (n.id)}
									{@const nShift = nodeShifts.get(n.id) ?? 0}
									<div class="relative flex flex-col items-center" data-node-id={n.id} style:transform={nShift ? `translateX(${nShift}px)` : undefined}>
										{#each (edges ?? []).filter((e) => e.fromNodeId === n.id) as e (e.id)}
											{@const ep = edgeDeltas.get(e.id)}
											{#if ep}
												{@const bend = Math.min(ep.dy * 0.5, Math.max(18, ep.dy * 0.45))}
												<svg
													class="pointer-events-none absolute top-full left-1/2 z-0 h-px w-px overflow-visible"
													aria-hidden="true"
												>
													<defs>
														<marker
															id={`${markerId}-${e.id}`}
															viewBox="0 0 8 8"
															refX="7"
															refY="4"
															markerWidth="7"
															markerHeight="7"
															orient="auto-start-reverse"
														>
															<path d="M 0 0 L 8 4 L 0 8 z" fill={strokeFor(e.kind)}></path>
														</marker>
													</defs>
													<path
														d={`M 0 0 C 0 ${bend}, ${ep.dx} ${ep.dy - bend}, ${ep.dx} ${ep.dy}`}
														fill="none"
														stroke={strokeFor(e.kind)}
														stroke-width="2.5"
														marker-end={`url(#${markerId}-${e.id})`}
													></path>
												</svg>
											{/if}
										{/each}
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
