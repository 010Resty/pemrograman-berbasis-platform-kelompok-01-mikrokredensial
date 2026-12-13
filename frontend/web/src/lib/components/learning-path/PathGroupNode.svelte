<script module lang="ts">
	export interface GroupNodeCourse {
		nodeId: number;
		nodeKey: string;
		title: string;
	}
</script>

<script lang="ts">
	interface Props {
		title: string;
		courses: GroupNodeCourse[];
		selected: boolean;
		ariaLabel: string;
		onselect: () => void;
		onadd: () => void;
		onopen: (nodeId: number) => void;
	}

	let { title, courses, selected, ariaLabel, onselect, onadd, onopen }: Props = $props();
</script>

<div
	class={`rounded-xl border-2 bg-violet-50/70 p-3 text-left transition-shadow hover:shadow-md ${selected ? 'border-violet-500 ring-2 ring-violet-500 ring-offset-1' : 'border-violet-300'}`}
>
	<button
		type="button"
		onclick={onselect}
		aria-label={ariaLabel}
		aria-expanded={selected}
		class="group block w-full text-left focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-violet-600"
	>
		<span class="flex items-center gap-1.5 text-sm font-extrabold text-slate-900 group-hover:text-violet-700">
			<i class="fa-solid fa-code-branch text-violet-500" aria-hidden="true"></i>
			<span class="truncate">{title}</span>
		</span>
		<span class="mt-0.5 block truncate text-[11px] font-medium text-slate-500">
			Grup pilihan · {courses.length} kursus — klik untuk opsi
		</span>
	</button>
	{#if courses.length === 0}
		<p class="mt-1.5 rounded-lg border border-dashed border-violet-300 bg-white/70 p-2 text-center text-[11px] font-medium text-amber-700">
			Belum ada kursus — tambah lewat tombol di bawah atau panel.
		</p>
	{:else}
		<ul class="mt-1.5 space-y-1">
			{#each courses as c (c.nodeId)}
				<li>
					<button
						type="button"
						onclick={() => onopen(c.nodeId)}
						title={`Buka node ${c.nodeKey}`}
						class="flex w-full items-center gap-1.5 rounded-lg bg-white px-2 py-1.5 text-left text-[11px] ring-1 ring-violet-100 transition-colors hover:bg-violet-50 focus-visible:outline-2 focus-visible:outline-violet-600"
					>
						<i class="fa-solid fa-book-open shrink-0 text-[10px] text-slate-400" aria-hidden="true"></i>
						<span class="min-w-0 flex-1 truncate font-medium text-slate-700">{c.nodeKey} — {c.title}</span>
					</button>
				</li>
			{/each}
		</ul>
	{/if}
	<button
		type="button"
		onclick={onadd}
		class="mt-1.5 inline-flex min-h-10 w-full items-center justify-center gap-1.5 rounded-xl bg-violet-600 px-3 py-1.5 text-xs font-bold text-white transition-colors hover:bg-violet-700 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-violet-600"
	>
		<i class="fa-solid fa-plus" aria-hidden="true"></i> Tambah kursus
	</button>
</div>
