<!-- Perender lapisan peta generik: dipakai peta admin (tone editor)
	dan pratinjau peserta (tone preview). Isi tiap node disuplai
	induk lewat snippet `children` agar komponen ini tetap mandiri. -->
<script lang="ts">
	import type { Snippet } from 'svelte';
	import type { PathNode } from '$lib/api/learning-paths';
	import type { PathNoteFor } from './types';

	interface Props {
		layers: PathNode[][];
		noteFor?: PathNoteFor;
		tone?: 'editor' | 'preview';
		emptyText?: string;
		endText?: string;
		children: Snippet<[PathNode]>;
	}

	let {
		layers,
		noteFor,
		tone = 'editor',
		emptyText,
		endText = 'Selesai',
		children
	}: Props = $props();

	const connector = $derived(tone === 'preview' ? 'bg-blue-300' : 'bg-slate-300');
	const endBadge = $derived(tone === 'preview' ? 'bg-blue-600' : 'bg-slate-900');
</script>

{#if layers.length === 0}
	{#if emptyText}
		<p class="mt-3 text-xs text-slate-500">{emptyText}</p>
	{/if}
{:else}
	<ol class="mt-3 space-y-0">
		{#each layers as layer, li (li)}
			{@const note = noteFor?.(layer)}
			<li>
				{#if li > 0}
					<div class="flex justify-center py-1" aria-hidden="true">
						<span class={`flex h-7 w-px ${connector}`}></span>
					</div>
				{/if}
				{#if note}
					<p
						class={`mx-auto mb-2 flex w-fit max-w-full items-center gap-1.5 rounded-full border px-3 py-1 text-center text-[11px] font-bold ${note.classes}`}
					>
						<i class={`fa-solid ${note.icon}`} aria-hidden="true"></i> {note.text}
					</p>
				{/if}
				<div class={`grid gap-2 ${layer.length > 1 ? 'sm:grid-cols-2' : 'mx-auto max-w-md'}`}>
					{#each layer as n (n.id)}
						{@render children(n)}
					{/each}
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
{/if}
