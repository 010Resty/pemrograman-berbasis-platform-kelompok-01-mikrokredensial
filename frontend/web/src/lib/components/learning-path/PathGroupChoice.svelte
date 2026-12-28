<!-- Satu grup pilihan di sisi peserta: daftar opsi + tombol pilih/batalkan.
	Murni tampilan; induk menangani aksi lewat callback. -->
<script module lang="ts">
	export interface GroupChoiceOption {
		id: number;
		title: string;
		courseLabel: string;
		statusText: string;
		selected: boolean;
	}
</script>

<script lang="ts">
	interface Props {
		title: string;
		options: GroupChoiceOption[];
		locked: boolean;
		busyId: number | null;
		onpick: (optionId: number) => void;
		onleave: (optionId: number) => void;
	}

	let { title, options, locked, busyId, onpick, onleave }: Props = $props();
</script>

<article
	class="rounded-2xl border-2 border-violet-200 bg-violet-50/50 p-4"
	aria-label={`Pilihan ${title}`}
>
	<header class="flex items-start justify-between gap-2">
		<h3 class="flex min-w-0 items-center gap-1.5 text-sm font-bold text-slate-900">
			<i class="fa-solid fa-code-branch shrink-0 text-violet-500" aria-hidden="true"></i>
			<span class="truncate">{title}</span>
		</h3>
		<span class="shrink-0 rounded-full bg-violet-100 px-2 py-0.5 text-xs font-bold text-violet-700">
			{options.filter((o) => o.selected).length}/{options.length} dipilih
		</span>
	</header>
	<p class="mt-1 text-[11px] text-slate-500">
		Pilih satu atau lebih sesuai minatmu. Pilihan yang sudah ada kursus selesainya tidak bisa dibatalkan.
	</p>

	<ul class="mt-2 space-y-1.5">
		{#each options as o (o.id)}
			<li
				class={`flex items-center gap-2 rounded-xl bg-white px-2.5 py-2 text-xs ring-1 transition-colors ${o.selected ? 'ring-2 ring-violet-400' : 'ring-violet-100'}`}
			>
				<i class="fa-solid fa-signpost shrink-0 text-violet-500" aria-hidden="true"></i>
				<span class="min-w-0 flex-1">
					<span class="block truncate font-bold text-slate-800">{o.title}</span>
					<span class="block truncate text-slate-500">{o.courseLabel} · {o.statusText}</span>
				</span>
				{#if !locked}
					{#if o.selected}
						<span
							class="inline-flex shrink-0 items-center gap-1 rounded-full bg-violet-100 px-2 py-1 text-[11px] font-bold text-violet-700"
						>
							<i class="fa-solid fa-check" aria-hidden="true"></i> Dipilih
						</span>
						<button
							type="button"
							disabled={busyId === o.id}
							onclick={() => onleave(o.id)}
							aria-label={`Batalkan pilihan ${o.title}`}
							class="inline-flex min-h-11 shrink-0 items-center rounded-xl px-2.5 text-[11px] font-bold text-slate-400 transition-colors hover:bg-red-50 hover:text-red-600 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-red-600"
						>
							{#if busyId === o.id}
								<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i>
							{:else}
								Batalkan
							{/if}
						</button>
					{:else}
						<button
							type="button"
							disabled={busyId === o.id}
							onclick={() => onpick(o.id)}
							aria-pressed="false"
							aria-label={`Pilih ${o.title}`}
							class="inline-flex min-h-11 shrink-0 items-center gap-1 rounded-xl bg-violet-600 px-3 text-[11px] font-bold text-white transition-colors hover:bg-violet-700 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-violet-600"
						>
							{#if busyId === o.id}
								<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i>
							{:else}
								<i class="fa-solid fa-plus" aria-hidden="true"></i> Pilih
							{/if}
						</button>
					{/if}
				{/if}
			</li>
		{/each}
	</ul>
</article>
