<!-- Kotak pratinjau ala peserta (read-only): memakai PathRoadmap
	dengan tone preview. Induk menyuplai data lewat props. -->
<script lang="ts">
	import PathRoadmap from './PathRoadmap.svelte';
	import { adminRoleChipClasses, adminRoleLabel, roleBoxClasses, roleIconClass } from './pathUi';
	import type { PathEdge, PathNode } from '$lib/api/learning-paths';
	import type { PathNoteFor, PathPreviewDetails } from './types';

	interface Props {
		nodeCount: number;
		layers: PathNode[][];
		edges?: PathEdge[];
		noteFor: PathNoteFor;
		detailsOf: (n: PathNode) => PathPreviewDetails;
		/** Zoom CSS induk (dipakai pengukuran garis agar tetap menempel ke kartu). */
		zoom?: number;
	}

	let { nodeCount, layers, edges, noteFor, detailsOf, zoom = 1 }: Props = $props();
</script>

<div
	class="mt-3 rounded-2xl border border-blue-200 bg-blue-50/40 p-4"
	aria-label="Pratinjau peserta (read-only)"
>
	<p class="text-xs font-bold text-blue-900">
		<i class="fa-solid fa-eye mr-1" aria-hidden="true"></i>Pratinjau peserta — read-only, tanpa
		tombol ubah
	</p>
	<p class="mt-0.5 text-[11px] text-slate-500">
		Gambaran alur dari sudut peserta: mulai dari node START, ikuti panah prasyarat, pilih cabang
		bila ada titik pilihan.
	</p>
	{#if nodeCount === 0}
		<p class="mt-3 text-xs text-slate-500">Path ini belum punya isi.</p>
	{:else}
		<PathRoadmap {layers} {edges} {noteFor} tone="preview" {zoom} emptyText="Path ini belum punya isi.">
			{#snippet children(n)}
				{@const d = detailsOf(n)}
				<div class={`w-[260px] max-w-[72vw] rounded-lg border-2 bg-white px-4 py-3.5 text-left shadow-[0_2px_8px_-2px_rgba(15,23,42,0.08)] ${roleBoxClasses(d.role)}`}>
					<p class="mb-1.5 flex items-center gap-1.5">
						<span class={`rounded-full px-1.5 py-0.5 font-mono text-[11px] font-bold ${adminRoleChipClasses(d.role)}`}>{n.nodeKey}</span>
						<span class={`inline-flex items-center gap-1 rounded-full px-1.5 py-0.5 text-[11px] font-bold ${adminRoleChipClasses(d.role)}`}>
							<i class={`fa-solid ${roleIconClass(d.role)}`} aria-hidden="true"></i>{adminRoleLabel(d.role, d.requiredOk)}
						</span>
					</p>
					<p class="truncate text-[15px] leading-snug font-bold text-slate-900">{d.title}</p>
					<p
						class="mt-1.5 border-t border-slate-100 pt-1.5 text-[11px] font-semibold {d.requiredOk
							? 'text-slate-500'
							: 'text-violet-600'}"
					>
						{d.requiredText} · {d.statusText}
					</p>
				</div>
			{/snippet}
		</PathRoadmap>
	{/if}
</div>
