<!-- Kartu satu node di peta admin (bisa diklik untuk kelola).
	Murni tampilan: semua data & aksi disuplai induk lewat props. -->
<script lang="ts">
	import type { TeacherTone } from './types';

	interface Props {
		nodeKey: string;
		teacherText: string;
		teacherTone: TeacherTone;
		selected: boolean;
		boxClasses: string;
		ariaLabel: string;
		onopen: () => void;
	}

	let { nodeKey, teacherText, teacherTone, selected, boxClasses, ariaLabel, onopen }: Props =
		$props();
</script>

<button
	type="button"
	onclick={onopen}
	aria-label={ariaLabel}
	aria-expanded={selected}
	class={`group block w-full rounded-xl border-2 p-3.5 text-left transition-shadow hover:shadow-md focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600 ${boxClasses} ${selected ? 'ring-2 ring-blue-600 ring-offset-1' : ''}`}
>
	<span class="block truncate text-base font-bold text-slate-900 group-hover:text-blue-700"
		>{nodeKey}</span
	>
	<span class="mt-0.5 flex items-center gap-1 truncate text-xs text-slate-600">
		<i
			class="fa-solid fa-chalkboard-user shrink-0 text-[11px] text-slate-400"
			aria-hidden="true"
		></i>
		{#if teacherTone === 'ok'}
			<span class="truncate font-medium">{teacherText}</span>
		{:else if teacherTone === 'warn'}
			<span class="truncate font-bold text-amber-700">{teacherText}</span>
		{:else}
			<span class="italic text-slate-400">{teacherText}</span>
		{/if}
	</span>
</button>
