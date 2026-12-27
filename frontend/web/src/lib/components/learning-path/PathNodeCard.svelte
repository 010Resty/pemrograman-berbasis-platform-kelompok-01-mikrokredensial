<!-- Kartu satu node di peta admin (bisa diklik untuk kelola).
	Murni tampilan: semua data & aksi disuplai induk lewat props.
	Gaya mengikuti mockup builder: kartu putih, chip kode + label peran,
	ikon status kursus di kanan atas, judul, deskripsi singkat, dan
	footer meta. Keadaan terpilih: ring biru lembut ala mockup. -->
<script lang="ts">
	interface Props {
		/** Nama kursus yang ditampilkan pada node. */
		title: string;
		selected: boolean;
		boxClasses: string;
		ariaLabel: string;
		onopen: () => void;
		/** Kode urut kecil (mis. "01") di chip kiri atas. */
		code?: string;
		/** Label peran (Awal / Pilihan cabang / Titik gabung / Tahap wajib). */
		roleLabel?: string;
		roleChipClasses?: string;
		/** Deskripsi singkat kursus (dipotong dua baris). */
		description?: string;
		/** Ikon status kursus (nama ikon FA tanpa prefix `fa-solid`). */
		statusIcon?: string;
		statusIconClasses?: string;
		statusLabel?: string;
		/** Teks footer mono (mis. nodeKey · instruktur). */
		meta?: string;
	}

	let {
		title,
		selected,
		boxClasses,
		ariaLabel,
		onopen,
		code = undefined,
		roleLabel = undefined,
		roleChipClasses = 'bg-slate-100 text-slate-600',
		description = undefined,
		statusIcon = undefined,
		statusIconClasses = 'text-slate-400',
		statusLabel = undefined,
		meta = undefined
	}: Props = $props();
</script>

<button
	type="button"
	title={title}
	onclick={onopen}
	aria-label={ariaLabel}
	aria-expanded={selected}
	class={`node-card group block w-[260px] max-w-[72vw] rounded-lg border bg-white px-4 py-3.5 text-left shadow-[0_2px_8px_-2px_rgba(15,23,42,0.08)] transition hover:shadow-[0_6px_16px_-4px_rgba(15,23,42,0.12)] focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600 ${boxClasses} ${selected ? 'is-selected ring-4 ring-blue-600/15' : ''}`}
>
	<span class="mb-1.5 flex items-center justify-between gap-2">
		<span class="flex min-w-0 items-center gap-1.5">
			{#if code}
				<span class={`shrink-0 rounded-full px-1.5 py-0.5 font-mono text-[11px] font-bold tabular-nums ${roleChipClasses}`}>{code}</span>
			{/if}
			{#if roleLabel}
				<span class={`truncate rounded-full px-1.5 py-0.5 text-[11px] font-bold ${roleChipClasses}`}>{roleLabel}</span>
			{/if}
		</span>
		{#if statusIcon}
			<span class={statusIconClasses} title={statusLabel} aria-label={statusLabel}>
				<i class={`fa-solid ${statusIcon}`} aria-hidden="true"></i>
			</span>
		{/if}
	</span>
	<span class="block truncate text-[15px] leading-snug font-bold text-slate-900">{title}</span>
	{#if description}
		<span class="mt-0.5 block line-clamp-2 text-xs leading-relaxed text-slate-500">{description}</span>
	{/if}
	{#if meta}
		<span class="mt-2 block truncate border-t border-slate-100 pt-1.5 font-mono text-[11px] text-slate-400">{meta}</span>
	{/if}
</button>

<style>
	.node-card.is-selected {
		border-color: #2563eb;
		box-shadow:
			0 0 0 4px rgba(37, 99, 235, 0.14),
			0 8px 20px -4px rgba(37, 99, 235, 0.14);
	}
</style>
