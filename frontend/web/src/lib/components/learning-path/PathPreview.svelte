<!-- Kotak pratinjau ala peserta (read-only): memakai PathRoadmap
	dengan tone preview. Induk menyuplai data lewat props. -->
<script lang="ts">
	import PathRoadmap from './PathRoadmap.svelte';
	import { roleBoxClasses, roleIconClass } from './pathUi';
	import type { PathEdge, PathNode } from '$lib/api/learning-paths';
	import type { PathNoteFor, PathPreviewDetails } from './types';

	interface Props {
		nodeCount: number;
		layers: PathNode[][];
		edges?: PathEdge[];
		noteFor: PathNoteFor;
		detailsOf: (n: PathNode) => PathPreviewDetails;
	}

	let { nodeCount, layers, edges, noteFor, detailsOf }: Props = $props();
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
		<PathRoadmap {layers} {edges} {noteFor} tone="preview" emptyText="Path ini belum punya isi.">
			{#snippet children(n)}
				{@const d = detailsOf(n)}
				<div class={`rounded-xl border-2 bg-white p-3 text-left ${roleBoxClasses(d.role)}`}>
					<p class="flex items-center gap-1.5 text-sm font-extrabold text-slate-900">
						<i class={`fa-solid ${roleIconClass(d.role)}`} aria-hidden="true"></i>
						<span class="truncate">{n.nodeKey}</span>
					</p>
					<p class="mt-0.5 truncate text-xs text-slate-600">{d.title}</p>
					<p
						class="mt-1 text-[11px] font-semibold {d.requiredOk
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
