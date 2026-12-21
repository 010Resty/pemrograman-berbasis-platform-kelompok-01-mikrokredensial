<!-- Kartu satu node di peta admin (bisa diklik untuk kelola).
	Murni tampilan: semua data & aksi disuplai induk lewat props.
	Desain ramping: pil berisi nama kursus saja, teks di tengah. -->
<script lang="ts">
	interface Props {
		/** Nama kursus yang ditampilkan pada node. */
		title: string;
		selected: boolean;
		boxClasses: string;
		ariaLabel: string;
		onopen: () => void;
	}

	let { title, selected, boxClasses, ariaLabel, onopen }: Props = $props();
</script>

<button
	type="button"
	title={title}
	onclick={onopen}
	aria-label={ariaLabel}
	aria-expanded={selected}
	class={`group mx-auto block w-fit max-w-full border-2 px-3.5 py-1.5 text-center shadow-sm transition-shadow hover:shadow-md focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600 ${boxClasses} ${selected ? 'ring-2 ring-slate-900 ring-offset-2' : ''}`}
>
	<span class="block truncate text-sm font-bold">{title}</span>
</button>
