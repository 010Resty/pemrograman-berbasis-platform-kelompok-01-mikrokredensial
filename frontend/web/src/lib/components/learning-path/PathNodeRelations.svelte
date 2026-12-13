<!-- Panel "Prasyarat & lanjutan" satu node: daftar relasi masuk/keluar
	beserta tombol putus relasi. Induk menyuplai data yang sudah
	diuraikan (peerKey) dan menangani aksi lewat `onunlink`. -->
<script lang="ts">
	import type { PathRelationPeer } from './types';

	interface Props {
		nodeKey: string;
		isStart: boolean;
		incoming: PathRelationPeer[];
		outgoing: PathRelationPeer[];
		locked: boolean;
		busyId: number | null;
		onunlink: (edgeId: number) => void;
	}

	let { nodeKey, isStart, incoming, outgoing, locked, busyId, onunlink }: Props = $props();
</script>

<div
	class="mx-auto mt-1.5 w-full max-w-md rounded-xl border border-slate-100 bg-slate-50/70 p-2.5 text-left"
	aria-label={`Relasi node ${nodeKey}`}
>
	<p class="text-[11px] font-bold text-slate-600">Prasyarat & lanjutan</p>
	{#if incoming.length === 0 && !isStart}
		<p class="mt-0.5 text-[11px] text-amber-600">
			Tanpa prasyarat dan bukan START — node ini orphan, publish akan ditolak.
		</p>
	{/if}
	{#if isStart}
		<p class="mt-0.5 text-[11px] text-slate-500">Node awal — terbuka begitu peserta mendaftar.</p>
	{/if}
	{#if incoming.length > 0}
		<ul class="mt-1 space-y-1">
			{#each incoming as e (e.id)}
				<li
					class="flex items-center gap-1.5 rounded-lg bg-white px-2 py-1.5 text-[11px] ring-1 ring-slate-100"
				>
					<i class="fa-solid fa-arrow-right text-slate-400" aria-hidden="true"></i>
					<span class="min-w-0 flex-1 truncate font-medium text-slate-700"
						>{e.peerKey} → <span class="font-bold">{e.kind}</span>{e.kind === 'converge'
							? ` (${e.dependency})`
							: ''}</span
					>
					{#if !locked}
						<button
							type="button"
							disabled={busyId === e.id}
							onclick={() => onunlink(e.id)}
							title="Putus relasi ini"
							aria-label={`Putus relasi dari ${e.peerKey}`}
							class="flex min-h-8 min-w-8 items-center justify-center rounded-lg p-1.5 text-slate-400 transition-colors hover:bg-red-50 hover:text-red-600 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-red-600"
						>
							{#if busyId === e.id}
								<i class="fa-solid fa-circle-notch fa-spin text-xs" aria-hidden="true"></i>
							{:else}
								<i class="fa-solid fa-unlink text-xs" aria-hidden="true"></i>
							{/if}
						</button>
					{/if}
				</li>
			{/each}
		</ul>
	{/if}
	{#if outgoing.length > 0}
		<ul class="mt-1 space-y-1">
			{#each outgoing as e (e.id)}
				<li
					class="flex items-center gap-1.5 rounded-lg bg-white px-2 py-1 text-[11px] ring-1 ring-slate-100"
				>
					<i class="fa-solid fa-arrow-left text-slate-400" aria-hidden="true"></i>
					<span class="min-w-0 flex-1 truncate font-medium text-slate-700"
						>ke {e.peerKey} · <span class="font-bold">{e.kind}</span>{e.kind === 'converge'
							? ` (${e.dependency})`
							: ''}</span
					>
					{#if !locked}
						<button
							type="button"
							disabled={busyId === e.id}
							onclick={() => onunlink(e.id)}
							title="Putus relasi ini"
							aria-label={`Putus relasi ke ${e.peerKey}`}
							class="flex min-h-8 min-w-8 items-center justify-center rounded-lg p-1.5 text-slate-400 transition-colors hover:bg-red-50 hover:text-red-600 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-red-600"
						>
							{#if busyId === e.id}
								<i class="fa-solid fa-circle-notch fa-spin text-xs" aria-hidden="true"></i>
							{:else}
								<i class="fa-solid fa-unlink text-xs" aria-hidden="true"></i>
							{/if}
						</button>
					{/if}
				</li>
			{/each}
		</ul>
	{/if}
</div>
