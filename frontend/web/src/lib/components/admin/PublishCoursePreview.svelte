<script lang="ts">
	import { onMount } from 'svelte';
	import type { JSONContent } from '@tiptap/core';
	import {
		fetchCourseDetail,
		fetchCourseTree,
		fetchMaterialDetail,
		type BackendCourse,
		type BackendMaterial
	} from '$lib/api/courses';
	import { fetchQuizQuestions } from '$lib/api/quiz';
	import {
		materialTypeIcon,
		materialTypeLabel,
		type CourseModule,
		type Material
	} from '$lib/data/courses';
	import MaterialPreview from '$lib/components/training/organisms/MaterialPreview.svelte';

	/**
	 * Pratinjau isi kursus untuk admin pada antrean Publikasi Kursus.
	 * Read-only dan TANPA kunci urutan (berbeda dengan tampilan peserta):
	 * semua modul → sub-modul → materi terbuka, dan isi materi dapat dibuka
	 * langsung untuk menilai kelayakan sebelum admin menyetujui penerbitan.
	 * Backend mengizinkan admin membaca kursus draft (canManageCourse).
	 */

	interface PreviewOption {
		id: number;
		optionText: string;
		position: number;
		/** Hanya ada bila server mengirim kunci (pengelola/admin). */
		isCorrect?: boolean;
	}

	interface PreviewQuestion {
		id: number;
		position: number;
		questionText: string;
		explanation?: string | null;
		options: PreviewOption[];
	}

	let { courseId }: { courseId: number } = $props();

	let detail = $state<BackendCourse | null>(null);
	let tree = $state<CourseModule[]>([]);
	let loading = $state(true);
	let loadError = $state('');
	let loadSeq = 0;

	let selected = $state<Material | null>(null);
	let selectedModuleTitle = $state('');
	let lastSelect: { mat: Material; moduleTitle: string } | null = null;
	let matDetail = $state<BackendMaterial | null>(null);
	let matLoading = $state(false);
	let matError = $state('');
	let quizQuestions = $state<PreviewQuestion[]>([]);
	let matSeq = 0;

	const totalSubs = $derived(
		tree.reduce((n, m) => n + (m.subModules?.length ?? 0), 0)
	);
	const totalMaterials = $derived(
		tree.reduce(
			(n, m) =>
				n +
				(m.subModules
					? m.subModules.reduce((a, s) => a + s.materials.length, 0)
					: m.materials.length),
			0
		)
	);
	const quizHasKeys = $derived(
		quizQuestions.some((q) => q.options.some((o) => typeof o.isCorrect === 'boolean'))
	);

	const parsedDoc = $derived.by<JSONContent | null>(() => {
		const raw = matDetail?.content;
		if (!raw) return null;
		try {
			const j = JSON.parse(raw) as JSONContent;
			return j && typeof j === 'object' && j.type === 'doc' ? j : null;
		} catch {
			return null;
		}
	});
	const plainText = $derived(
		!parsedDoc && matDetail?.content?.trim() ? matDetail.content : ''
	);

	function statusLabel(s: string): string {
		if (s === 'published') return 'Terbit';
		if (s === 'archived') return 'Diarsipkan';
		return 'Draf';
	}

	async function load(): Promise<void> {
		const my = ++loadSeq;
		loading = true;
		loadError = '';
		try {
			const [d, t] = await Promise.all([
				fetchCourseDetail(courseId),
				fetchCourseTree(courseId)
			]);
			if (my !== loadSeq) return;
			detail = d;
			tree = t;
		} catch (e) {
			if (my !== loadSeq) return;
			detail = null;
			tree = [];
			loadError = e instanceof Error ? e.message : 'Gagal memuat isi kursus.';
		} finally {
			if (my === loadSeq) loading = false;
		}
	}

	onMount(load);

	async function selectMaterial(mat: Material, moduleTitle: string): Promise<void> {
		const my = ++matSeq;
		lastSelect = { mat, moduleTitle };
		selected = mat;
		selectedModuleTitle = moduleTitle;
		matDetail = null;
		quizQuestions = [];
		matError = '';
		matLoading = true;
		try {
			const d = await fetchMaterialDetail(Number(mat.id));
			if (my !== matSeq) return;
			matDetail = d;
			if (d.type === 'kuis') {
				try {
					const res = await fetchQuizQuestions(d.id);
					if (my !== matSeq) return;
					quizQuestions = res.questions as unknown as PreviewQuestion[];
				} catch {
					if (my === matSeq) quizQuestions = [];
				}
			}
		} catch (e) {
			if (my !== matSeq) return;
			matError = e instanceof Error ? e.message : 'Gagal memuat isi materi.';
		} finally {
			if (my === matSeq) matLoading = false;
		}
	}

	function retrySelected(): void {
		if (lastSelect) void selectMaterial(lastSelect.mat, lastSelect.moduleTitle);
	}
</script>

<div class="space-y-4">
	{#if loading}
		<div class="rounded-xl border border-slate-200 bg-white p-8 text-center" role="status" aria-label="Memuat isi kursus">
			<i class="fa-solid fa-circle-notch fa-spin text-slate-400" aria-hidden="true"></i>
			<p class="mt-2 text-xs text-slate-500">Memuat modul dan materi…</p>
		</div>
	{:else if loadError}
		<div class="rounded-xl border border-red-200 bg-red-50 p-5 text-center" role="alert">
			<p class="text-sm font-bold text-red-700">Gagal memuat isi kursus</p>
			<p class="mt-1 text-xs text-red-600">{loadError}</p>
			<button
				type="button"
				onclick={() => void load()}
				class="mt-3 inline-flex min-h-10 items-center gap-2 rounded-xl bg-red-600 px-4 py-2 text-xs font-bold text-white hover:bg-red-700 focus-visible:outline-2 focus-visible:outline-red-600"
			>
				<i class="fa-solid fa-rotate-right" aria-hidden="true"></i> Coba lagi
			</button>
		</div>
	{:else}
		<!-- Ringkasan kursus -->
		<div class="rounded-xl border border-slate-200 bg-slate-50 p-4">
			{#if detail?.description}
				<p class="text-sm leading-relaxed text-slate-700">{detail.description}</p>
			{/if}
			<div class="mt-3 flex flex-wrap gap-1.5 text-[11px] font-bold text-slate-600">
				{#if detail?.category}
					<span class="rounded-full bg-white px-2.5 py-1 ring-1 ring-slate-200">{detail.category}</span>
				{/if}
				{#if detail}
					<span class="rounded-full bg-white px-2.5 py-1 ring-1 ring-slate-200">{statusLabel(detail.status)}</span>
					<span class="rounded-full bg-white px-2.5 py-1 ring-1 ring-slate-200">{detail.priceLabel}</span>
				{/if}
				{#if detail?.duration}
					<span class="rounded-full bg-white px-2.5 py-1 ring-1 ring-slate-200">{detail.duration}</span>
				{/if}
			</div>
			{#if detail && ((detail.outcomes?.length ?? 0) > 0 || (detail.requirements?.length ?? 0) > 0 || (detail.tools?.length ?? 0) > 0)}
				<div class="mt-4 grid gap-4 sm:grid-cols-3">
					{#if (detail.outcomes?.length ?? 0) > 0}
						<div>
							<p class="text-xs font-bold text-slate-800">Capaian pembelajaran</p>
							<ul class="mt-1 list-disc space-y-0.5 pl-4 text-xs text-slate-600">
								{#each detail.outcomes ?? [] as o (o)}
									<li>{o}</li>
								{/each}
							</ul>
						</div>
					{/if}
					{#if (detail.requirements?.length ?? 0) > 0}
						<div>
							<p class="text-xs font-bold text-slate-800">Prasyarat</p>
							<ul class="mt-1 list-disc space-y-0.5 pl-4 text-xs text-slate-600">
								{#each detail.requirements ?? [] as o (o)}
									<li>{o}</li>
								{/each}
							</ul>
						</div>
					{/if}
					{#if (detail.tools?.length ?? 0) > 0}
						<div>
							<p class="text-xs font-bold text-slate-800">Peralatan / tools</p>
							<ul class="mt-1 list-disc space-y-0.5 pl-4 text-xs text-slate-600">
								{#each detail.tools ?? [] as o (o)}
									<li>{o}</li>
								{/each}
							</ul>
						</div>
					{/if}
				</div>
			{/if}
			<p class="mt-3 text-xs font-semibold text-slate-500">
				{tree.length} modul · {totalSubs} sub-modul · {totalMaterials} materi — semua dapat dibuka langsung untuk
				pratinjau admin.
			</p>
		</div>

		{#if tree.length === 0}
			<div class="rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center">
				<i class="fa-solid fa-folder-open mb-2 text-2xl text-slate-300" aria-hidden="true"></i>
				<p class="text-sm font-bold text-slate-700">Kursus ini belum memiliki modul atau materi.</p>
				<p class="mt-1 text-xs text-slate-500">Instruktur perlu melengkapi isinya sebelum diajukan terbit.</p>
			</div>
		{:else}
			<div class="grid items-start gap-4 xl:grid-cols-[0.95fr_1.05fr]">
				<!-- Pohon modul → sub-modul → materi (selalu terbuka, tanpa kunci) -->
				<ol class="space-y-3" aria-label="Daftar modul dan materi">
					{#each tree as m, mi (m.id)}
						<li class="overflow-hidden rounded-xl border border-slate-200 bg-white">
							<div class="border-b border-slate-100 bg-slate-50 px-4 py-3">
								<p class="text-[11px] font-extrabold tracking-wider text-blue-700 uppercase">Modul {mi + 1}</p>
								<p class="mt-0.5 text-sm font-extrabold text-slate-900">{m.title}</p>
								{#if m.description}
									<p class="mt-0.5 text-xs text-slate-500">{m.description}</p>
								{/if}
							</div>
							{#if m.subModules && m.subModules.length > 0}
								{#each m.subModules as s (s.id)}
									<div class="border-b border-slate-100 last:border-b-0">
										{#if s.title !== 'Materi langsung'}
											<p class="px-4 pt-3 pb-1 text-xs font-bold text-slate-700">{s.title}</p>
											{#if s.description}
												<p class="px-4 pb-1 text-xs text-slate-500">{s.description}</p>
											{/if}
										{/if}
										{#if s.materials.length === 0}
											<p class="px-4 py-2 text-xs text-slate-400">Belum ada materi pada bagian ini.</p>
										{:else}
											<ul class="divide-y divide-slate-100">
												{#each s.materials as mat (mat.id)}
													<li class="flex items-center gap-3 px-4 py-2.5">
														<i class="fa-solid {materialTypeIcon(mat.type)} w-5 shrink-0 text-center" aria-hidden="true"></i>
														<span class="min-w-0 flex-1">
															<span class="block truncate text-sm font-semibold text-slate-800">{mat.title}</span>
															<span class="block text-[11px] text-slate-500">
																{materialTypeLabel(mat.type)}{#if mat.duration} · {mat.duration}{/if}
															</span>
														</span>
														<button
															type="button"
															onclick={() => void selectMaterial(mat, m.title)}
															aria-pressed={selected?.id === mat.id}
															class={`inline-flex min-h-9 shrink-0 items-center gap-1.5 rounded-lg px-3 text-[11px] font-bold transition-colors focus-visible:outline-2 focus-visible:outline-blue-600 ${
																selected?.id === mat.id
																	? 'bg-blue-600 text-white'
																	: 'border border-slate-200 bg-white text-slate-600 hover:bg-slate-50'
															}`}
														>
															<i class="fa-solid fa-eye" aria-hidden="true"></i> Lihat
														</button>
													</li>
												{/each}
											</ul>
										{/if}
									</div>
								{/each}
							{:else if m.materials.length > 0}
								<ul class="divide-y divide-slate-100">
									{#each m.materials as mat (mat.id)}
										<li class="flex items-center gap-3 px-4 py-2.5">
											<i class="fa-solid {materialTypeIcon(mat.type)} w-5 shrink-0 text-center" aria-hidden="true"></i>
											<span class="min-w-0 flex-1">
												<span class="block truncate text-sm font-semibold text-slate-800">{mat.title}</span>
												<span class="block text-[11px] text-slate-500">
													{materialTypeLabel(mat.type)}{#if mat.duration} · {mat.duration}{/if}
												</span>
											</span>
											<button
												type="button"
												onclick={() => void selectMaterial(mat, m.title)}
												aria-pressed={selected?.id === mat.id}
												class={`inline-flex min-h-9 shrink-0 items-center gap-1.5 rounded-lg px-3 text-[11px] font-bold transition-colors focus-visible:outline-2 focus-visible:outline-blue-600 ${
													selected?.id === mat.id
														? 'bg-blue-600 text-white'
														: 'border border-slate-200 bg-white text-slate-600 hover:bg-slate-50'
												}`}
											>
												<i class="fa-solid fa-eye" aria-hidden="true"></i> Lihat
											</button>
										</li>
									{/each}
								</ul>
							{:else}
								<p class="px-4 py-3 text-xs text-slate-400">Modul ini belum memiliki materi.</p>
							{/if}
						</li>
					{/each}
				</ol>

				<!-- Detail materi terpilih -->
				<div class="xl:sticky xl:top-24" aria-live="polite">
					{#if !selected}
						<div class="rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center">
							<i class="fa-solid fa-eye mb-2 text-2xl text-slate-300" aria-hidden="true"></i>
							<p class="text-sm font-bold text-slate-700">Pilih materi untuk melihat isinya.</p>
							<p class="mt-1 text-xs text-slate-500">Semua materi terbuka — tidak ada urutan kunci untuk admin.</p>
						</div>
					{:else if matLoading}
						<div class="rounded-xl border border-slate-200 bg-white p-8 text-center" role="status" aria-label="Memuat materi">
							<i class="fa-solid fa-circle-notch fa-spin text-slate-400" aria-hidden="true"></i>
							<p class="mt-2 text-xs text-slate-500">Memuat “{selected.title}”…</p>
						</div>
					{:else if matError}
						<div class="rounded-xl border border-red-200 bg-red-50 p-5 text-center" role="alert">
							<p class="text-sm font-bold text-red-700">Gagal memuat materi</p>
							<p class="mt-1 text-xs text-red-600">{matError}</p>
							<button
								type="button"
								onclick={retrySelected}
								class="mt-3 inline-flex min-h-10 items-center gap-2 rounded-xl bg-red-600 px-4 py-2 text-xs font-bold text-white hover:bg-red-700 focus-visible:outline-2 focus-visible:outline-red-600"
							>
								<i class="fa-solid fa-rotate-right" aria-hidden="true"></i> Coba lagi
							</button>
						</div>
					{:else if matDetail}
						<div class="overflow-hidden rounded-xl border border-slate-200 bg-white">
							<div class="border-b border-slate-100 bg-slate-50 px-5 py-4">
								<p class="inline-flex items-center gap-1.5 rounded-full bg-blue-50 px-3 py-1 text-[10px] font-extrabold tracking-widest text-blue-700 uppercase ring-1 ring-blue-200">
									<i class="fa-solid {materialTypeIcon(selected.type)}" aria-hidden="true"></i>
									{materialTypeLabel(selected.type)} · {selectedModuleTitle}
								</p>
								<h3 class="mt-2 text-base font-extrabold text-slate-900">{matDetail.title}</h3>
								<p class="mt-1 text-xs text-slate-500">
									{#if matDetail.duration}{matDetail.duration} · {/if}{#if matDetail.type === 'kuis' && matDetail.passScore != null}Nilai lulus minimal {matDetail.passScore}{/if}
								</p>
							</div>
							<div class="px-5 py-5">
								{#if matDetail.type === 'kuis'}
									{#if quizQuestions.length === 0}
										<p class="rounded-xl border border-dashed border-slate-300 bg-slate-50 p-6 text-center text-sm font-semibold text-slate-500">
											Kuis ini belum memiliki soal.
										</p>
									{:else}
										<ol class="space-y-5">
											{#each quizQuestions as q, qi (q.id)}
												<li>
													<p class="text-sm font-bold text-slate-900">Soal {qi + 1}. {q.questionText}</p>
													<ul class="mt-2 space-y-1.5">
														{#each q.options as o (o.id)}
															<li
																class={`flex items-center gap-2 rounded-lg border px-3 py-2 text-sm ${
																	o.isCorrect === true
																		? 'border-emerald-200 bg-emerald-50 font-semibold text-emerald-900'
																		: 'border-slate-200 bg-white text-slate-700'
																}`}
															>
																{#if o.isCorrect === true}
																	<i class="fa-solid fa-circle-check text-emerald-600" aria-hidden="true"></i>
																{:else}
																	<i class="fa-regular fa-circle text-slate-300" aria-hidden="true"></i>
																{/if}
																<span>{o.optionText}</span>
															</li>
														{/each}
													</ul>
													{#if q.explanation}
														<p class="mt-2 rounded-lg bg-amber-50 px-3 py-2 text-xs leading-relaxed text-amber-900">
															<span class="font-bold">Pembahasan:</span> {q.explanation}
														</p>
													{/if}
												</li>
											{/each}
										</ol>
										{#if quizHasKeys}
											<p class="mt-4 text-[11px] text-slate-400">Opsi berwarna hijau adalah kunci jawaban.</p>
										{/if}
									{/if}
								{:else if parsedDoc}
									<MaterialPreview content={parsedDoc} title={matDetail.title} />
								{:else if plainText.trim()}
									<div class="rounded-xl border border-slate-200 bg-white p-5 text-sm leading-relaxed whitespace-pre-line text-slate-700">
										{plainText}
									</div>
								{:else}
									<p class="rounded-xl border border-dashed border-slate-300 bg-slate-50 p-6 text-center text-sm font-semibold text-slate-500">
										Materi ini belum memiliki isi.
									</p>
								{/if}

								{#if matDetail.type === 'tugas'}
									<p class="mt-4 rounded-lg bg-violet-50 px-3 py-2 text-xs leading-relaxed text-violet-900">
										<span class="font-bold">Penilaian tugas</span> memakai rubrik 3 kriteria standar: Kelengkapan, Ketepatan isi,
										dan Kerapian.
									</p>
								{/if}
							</div>
						</div>
					{/if}
				</div>
			</div>
		{/if}
	{/if}
</div>
