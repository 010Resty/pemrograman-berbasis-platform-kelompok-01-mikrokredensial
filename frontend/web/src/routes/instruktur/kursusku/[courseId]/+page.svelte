<script lang="ts">
	import { page } from '$app/state';
	import { tick } from 'svelte';
	import { getCourseById, type Course, type CourseModule } from '$lib/data/courses';
	import { getTrainingStats } from '$lib/data/training';
	import {
		loadCurriculumDraft,
		loadDraftMeta,
		saveCurriculumDraft,
		setDraftEntryKind,
		exportDraft,
		importDraft,
		withSyncedFlat,
		type DraftMeta
	} from '$lib/stores/curriculum';
	import { invalidateCourseTree } from '$lib/stores/instructor-courses.svelte';
	import {
		resolveServerCourse,
		markServerKelola,
		isServerKelola,
		createModule,
		updateModule,
		deleteModule,
		isServerId,
		fetchModules,
		fetchCourseDetail
	} from '$lib/api/courses';
	import { toast } from '$lib/stores/toast.svelte';
	import LearningPathManager from '$lib/components/training/organisms/LearningPathManager.svelte';
	import CourseRoadmap from '$lib/components/training/organisms/CourseRoadmap.svelte';
	import CoursePublishPanel from '$lib/components/instruktur/CoursePublishPanel.svelte';

	const courseId = $derived(Number(page.params.courseId));
	const serverMode = $derived(
		page.url.searchParams.get('src') === 'server' || isServerKelola(courseId)
	);
	const staticCourse = $derived(getCourseById(courseId));

	let serverCourse = $state<
		(Course & { publishState?: string; instructorNames?: string; period?: string }) | null
	>(null);
	let serverLoading = $state(false);
	let serverLoadedFor = $state<number | null>(null);
	let serverError = $state('');

	$effect(() => {
		if (!serverMode || serverLoadedFor === courseId) return;
		serverLoadedFor = courseId;
		serverLoading = true;
		serverError = '';
		void resolveServerCourse(courseId)
			.then((res) => {
				if (!res) {
					serverError = 'Kursus tidak ditemukan di server.';
					toast.error(serverError);
					return;
				}
				serverCourse = res;
				markServerKelola(courseId);
				// Navigasi dengan #kurikulum (tombol Kelola Materi) bisa tiba sebelum
				// section ter-render karena data dimuat async: scroll manual setelah DOM siap.
				if (typeof window !== 'undefined' && window.location.hash === '#kurikulum') {
					void tick().then(() => {
						document.getElementById('kurikulum')?.scrollIntoView();
					});
				}
			})
			.catch((e: unknown) => {
				serverError = e instanceof Error ? e.message : 'Gagal memuat kursus dari server.';
				toast.error(serverError);
			})
			.finally(() => {
				serverLoading = false;
			});
	});

	const course = $derived(serverMode ? serverCourse : staticCourse);
	/** Nama pengampu dari server (detail memuat `instructors[]`); fallback nama tunggal. */
	const instructorNames = $derived(
		serverMode && serverCourse
			? serverCourse.instructorNames || serverCourse.instructor
			: (staticCourse?.instructor ?? '—')
	);

	let editableModules = $state<CourseModule[]>([]);
	let isPublished = $state(true);
	let savedMessage = $state('');
	let initializedFor = $state<number | null>(null);

	/* Muat draf bersama (memori + localStorage) agar suntingan terbawa
	   saat drill-down ke halaman sub-modul / materi. */
	$effect(() => {
		if (!course || initializedFor === courseId) return;
		editableModules = loadCurriculumDraft(courseId).map(withSyncedFlat);
		isPublished = getPublishState(course);
		savedMessage = '';
		initializedFor = courseId;
	});

	/* Simpan setiap perubahan kembali ke draf bersama (+ segarkan versi/log K-08). */
	$effect(() => {
		if (initializedFor !== courseId || !course) return;
		saveCurriculumDraft(courseId, editableModules);
		draftMeta = loadDraftMeta(courseId);
	});

	const totalMats = $derived(editableModules.reduce((n, m) => n + m.materials.length, 0));
	const totalSubs = $derived(editableModules.reduce((n, m) => n + (m.subModules?.length ?? 0), 0));
	const stats = $derived(
		course ? getTrainingStats({ ...course, modules: editableModules }) : undefined
	);

	function markSaved(msg: string) {
		savedMessage = msg;
		draftMeta = loadDraftMeta(courseId);
	}

	/** K-08: versi + jejak draf lokal (bukan versi resmi backend). */
	let draftMeta = $state<DraftMeta>({ version: 0, updatedAt: '', log: [] });
	let backupInput = $state<HTMLInputElement | null>(null);
	let backupMessage = $state('');
	let backupOk = $state(true);

	function markEntryKind(at: string, kind: 'ringan' | 'penting'): void {
		setDraftEntryKind(courseId, at, kind);
		draftMeta = loadDraftMeta(courseId);
	}

	function downloadBackup(): void {
		try {
			const blob = new Blob([JSON.stringify(exportDraft(courseId), null, 2)], {
				type: 'application/json'
			});
			const url = URL.createObjectURL(blob);
			const a = document.createElement('a');
			a.href = url;
			a.download = `draf-kurikulum-${courseId}-v${draftMeta.version}.json`;
			document.body.appendChild(a);
			a.click();
			a.remove();
			setTimeout(() => URL.revokeObjectURL(url), 10_000);
			backupMessage = 'Cadangan draf diunduh.';
			backupOk = true;
		} catch {
			backupMessage = 'Gagal membuat berkas cadangan.';
			backupOk = false;
		}
	}

	async function restoreBackup(file: File | undefined): Promise<void> {
		backupMessage = '';
		if (!file) return;
		try {
			const text = await file.text();
			const res = importDraft(courseId, JSON.parse(text));
			backupMessage = res.message;
			backupOk = res.ok;
			if (res.ok) {
				editableModules = loadCurriculumDraft(courseId).map(withSyncedFlat);
				draftMeta = loadDraftMeta(courseId);
				markSaved(res.message);
			}
		} catch {
			backupMessage = 'Berkas bukan JSON valid.';
			backupOk = false;
		} finally {
			if (backupInput) backupInput.value = '';
		}
	}

	/** Persistensi server untuk LearningPathManager (hanya kursus server). */
	function modulePersist() {
		return {
			create: async (input: { title: string; description: string; position: number }) => {
				const m = await createModule(courseId, { ...input, type: 'materi' });
				invalidateCourseTree(courseId);
				return String(m.id);
			},
			update: async (id: string, input: Record<string, unknown>) => {
				if (!isServerId(id)) return;
				await updateModule(Number(id), input);
				invalidateCourseTree(courseId);
			},
			remove: async (id: string) => {
				if (!isServerId(id)) return;
				await deleteModule(Number(id));
				invalidateCourseTree(courseId);
			},
			move: async (orderedIds: string[]) => {
				await Promise.all(
					orderedIds.map((id, i) =>
						isServerId(id) ? updateModule(Number(id), { position: i }) : Promise.resolve()
					)
				);
				invalidateCourseTree(courseId);
			}
		};
	}

	/** Verifikasi simpanan server: hitung ulang modul dari backend. */
	async function verifySaved(): Promise<void> {
		try {
			const remote = await fetchModules(courseId);
			markSaved(`Tersinkron ke server: ${remote.length} modul tercatat.`);
		} catch (e) {
			const msg = e instanceof Error ? e.message : 'Gagal memeriksa simpanan server.';
			markSaved(msg);
			toast.error(msg);
		}
	}

	function getPublishState(c: { publishState?: unknown; id: number }): boolean {
		if (c && typeof (c as { publishState?: unknown }).publishState === 'string') {
			return (c as { publishState: string }).publishState === 'published';
		}
		return c.id !== 4;
	}

	/** Label badge status 3 nilai server; arsip tidak boleh tampil sebagai Draft. */
	const publishLabel = $derived.by((): 'Terbit' | 'Draft' | 'Diarsipkan' => {
		const s = serverMode && serverCourse ? serverCourse.publishState : undefined;
		if (s === 'published') return 'Terbit';
		if (s === 'archived') return 'Diarsipkan';
		if (s === 'draft') return 'Draft';
		return isPublished ? 'Terbit' : 'Draft';
	});

	/* Menu "Aksi lainnya": Penilaian + Simpan Kurikulum.
	 * Aksi level kursus (terbit/fase/ubah info/hapus) milik admin. */
	let menuOpen = $state(false);
	let menuRoot: HTMLElement | null = $state(null);

	$effect(() => {
		if (!menuOpen) return;
		const onDown = (e: PointerEvent) => {
			if (menuRoot && !menuRoot.contains(e.target as Node)) menuOpen = false;
		};
		const onKey = (e: KeyboardEvent) => {
			if (e.key === 'Escape') menuOpen = false;
		};
		window.addEventListener('pointerdown', onDown);
		window.addEventListener('keydown', onKey);
		return () => {
			window.removeEventListener('pointerdown', onDown);
			window.removeEventListener('keydown', onKey);
		};
	});

</script>

<svelte:head>
	<title
		>{course ? `Kelola ${course.title}` : 'Kursus tidak ditemukan'} — Instruktur Aristoteles</title
	>
	<meta
		name="description"
		content={course
			? `Kelola kurikulum, modul, sub-modul, dan materi ${course.title}`
			: 'Kelola kurikulum kursus'}
	/>
</svelte:head>

<div class="p-4 sm:p-6 lg:p-8">
	{#if serverMode && serverLoading}
		<div
			class="flex items-center justify-center gap-2 rounded-2xl border border-slate-200 bg-white p-12 text-sm font-semibold text-slate-500"
			role="status"
			aria-label="Memuat kursus"
		>
			<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Memuat kursus dari server...
		</div>
	{:else if !course}
		<div class="mx-auto max-w-lg rounded-2xl border border-slate-200 bg-white p-10 text-center">
			<i class="fa-solid fa-triangle-exclamation mb-3 text-3xl text-amber-500" aria-hidden="true"
			></i>
			<h1 class="text-xl font-bold text-slate-900">Kursus tidak ditemukan</h1>
			<p class="mt-1 text-sm text-slate-500">
				{#if serverError}{serverError}{:else}ID kursus “{page.params.courseId}” tidak terdaftar di
					Kursusku.{/if}
			</p>
			<a
				href="/instruktur/kursusku"
				class="mt-5 inline-flex items-center gap-2 rounded-xl bg-blue-600 px-5 py-2.5 text-xs font-bold text-white transition-all duration-200 ease-smooth hover:bg-blue-700 active:scale-[0.98]"
			>
				<i class="fa-solid fa-arrow-left" aria-hidden="true"></i> Kembali ke Kursusku
			</a>
		</div>
	{:else}
		<nav aria-label="Breadcrumb" class="mb-4 flex items-center gap-2 text-xs text-slate-500">
			<a
				href="/instruktur/kursusku"
				class="rounded font-semibold text-blue-600 transition-colors duration-200 ease-smooth hover:text-blue-700 focus-visible:outline-2 focus-visible:outline-blue-600"
			>
				Kursusku
			</a>
			<i class="fa-solid fa-chevron-right text-[10px] text-slate-300" aria-hidden="true"></i>
			<span aria-current="page" class="truncate font-medium text-slate-700">{course.title}</span>
		</nav>

		<header class="mb-6 rounded-2xl border border-slate-200/70 bg-white">
			<div class="relative flex min-h-48 flex-col justify-end overflow-hidden rounded-t-2xl sm:min-h-56">
				<img
					src={course.image}
					alt={`Sampul pelatihan ${course.title}`}
					class="absolute inset-0 h-full w-full object-cover"
					loading="eager"
				/>
				<div
					class="absolute inset-0 bg-gradient-to-t from-slate-900/85 via-slate-900/40 to-slate-900/10"
					aria-hidden="true"
				></div>
				<div class="relative flex flex-wrap gap-2 p-4 pb-2 sm:px-6">
					<span
						class="rounded-full bg-blue-600 px-3 py-1 text-[11px] font-bold text-white uppercase"
						>{course.category}</span
					>
					<span
						class="inline-flex items-center gap-1.5 rounded-full border px-3 py-1 text-[11px] font-bold uppercase {publishLabel ===
						'Terbit'
							? 'border-emerald-200 bg-emerald-50 text-emerald-700'
							: publishLabel === 'Diarsipkan'
								? 'border-white/30 bg-slate-500/40 text-white backdrop-blur'
								: 'border-white/30 bg-white/15 text-white backdrop-blur'}"
					>
						<i
							class="fa-solid {publishLabel === 'Terbit'
								? 'fa-eye'
								: publishLabel === 'Diarsipkan'
									? 'fa-box-archive'
									: 'fa-pen'}"
							aria-hidden="true"
						></i>
						{publishLabel}
					</span>
				</div>
				<div class="relative p-4 pt-1 sm:px-6 sm:pb-5">
					<h1 class="text-xl leading-snug font-extrabold text-white sm:text-2xl">{course.title}</h1>
					<p class="mt-1 text-xs text-slate-200 sm:text-sm">
						Oleh {instructorNames} · {course.duration}
					</p>
					<p class="mt-1 text-[11px] font-semibold tracking-wide text-blue-200 uppercase">
						Kelola · {editableModules.length} modul · {totalSubs} sub-modul · {totalMats} materi
					</p>
				</div>
			</div>
			<div class="flex flex-col gap-3 p-4 sm:p-6 lg:flex-row lg:items-center lg:justify-between">
				<p class="max-w-2xl flex-1 text-sm leading-relaxed text-slate-600">{course.description}</p>
				{#if serverMode && serverCourse}
					<div class="flex shrink-0 flex-wrap items-center gap-2">
						<div class="relative" bind:this={menuRoot}>
							<button
								type="button"
								onclick={() => (menuOpen = !menuOpen)}
								aria-expanded={menuOpen}
								aria-haspopup="menu"
								aria-label="Aksi lainnya"
								title="Aksi lainnya"
								class="flex min-h-10 min-w-10 items-center justify-center rounded-xl border border-slate-200 bg-white p-2.5 text-slate-600 transition-colors hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-slate-500"
							>
								<i class="fa-solid fa-ellipsis-vertical" aria-hidden="true"></i>
							</button>
							{#if menuOpen}
								<div
									role="menu"
									aria-label="Aksi lainnya"
									class="absolute right-0 z-50 mt-2 w-56 overflow-hidden rounded-2xl border border-slate-200/70 bg-white py-1.5 shadow-xl"
								>
									<a
										href="/instruktur/penilaian"
										role="menuitem"
										onclick={() => (menuOpen = false)}
										class="flex w-full items-center gap-2.5 px-4 py-2.5 text-left text-xs font-bold text-slate-700 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-slate-500"
									>
										<i class="fa-solid fa-clipboard-check w-4 text-center text-slate-400" aria-hidden="true"></i>
										Penilaian
									</a>
									<button
										type="button"
										role="menuitem"
										onclick={() => {
											menuOpen = false;
											serverMode
												? void verifySaved()
												: markSaved('Draf kurikulum tersimpan (simulasi sisi klien).');
										}}
										class="flex w-full items-center gap-2.5 px-4 py-2.5 text-left text-xs font-bold text-slate-700 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-slate-500"
									>
										<i class="fa-solid fa-floppy-disk w-4 text-center text-slate-400" aria-hidden="true"></i>
										Simpan Kurikulum
									</button>
								</div>
							{/if}
						</div>
					</div>
				{:else}
				<div class="flex shrink-0 flex-wrap items-center gap-2">
					<a
						href="/instruktur/penilaian"
						class="inline-flex items-center justify-center gap-2 rounded-xl border border-slate-200 bg-white px-4 py-2 text-xs font-bold text-slate-700 transition-all hover:bg-slate-50 active:scale-[0.98] focus-visible:outline-2 focus-visible:outline-slate-500"
					>
						<i class="fa-solid fa-clipboard-check" aria-hidden="true"></i> Penilaian
					</a>
					<button
						type="button"
						onclick={() =>
							serverMode
								? void verifySaved()
								: markSaved('Draf kurikulum tersimpan (simulasi sisi klien).')}
						class="inline-flex items-center justify-center gap-2 rounded-xl bg-blue-600 px-4 py-2 text-xs font-bold text-white transition-all hover:bg-blue-700 active:scale-[0.98] focus-visible:outline-2 focus-visible:outline-blue-600"
					>
						<i class="fa-solid fa-floppy-disk" aria-hidden="true"></i> Simpan Kurikulum
					</button>
				</div>
				{/if}
			</div>
			{#if savedMessage}
				<p
					role="status"
					class="flex items-center gap-2 border-t border-slate-100 bg-emerald-50/60 px-4 py-2.5 text-xs font-semibold text-emerald-700 sm:px-6"
				>
					<i class="fa-solid fa-circle-check" aria-hidden="true"></i>
					{savedMessage}
				</p>
			{/if}
		</header>


		{#if serverMode && serverCourse}
			<div class="mb-4">
				<CoursePublishPanel courseId={courseId} courseStatus={serverCourse.publishState} />
			</div>
		{/if}
		<!-- Daftar modul kursus -->
		<div id="kurikulum" class="mb-4 scroll-mt-24">
			<h2 class="text-lg font-bold text-slate-900">
				Kurikulum ({editableModules.length} Modul · {totalSubs} Sub-modul)
			</h2>
			<p class="text-xs text-slate-500">
				Susun modul di bawah; sub-modul dan materi diatur di halaman tiap modul.
			</p>
		</div>

		<LearningPathManager
			bind:modules={editableModules}
			onnotice={markSaved}
			persist={serverMode ? modulePersist() : undefined}
			withDefaultSub={!serverMode}
			moduleHref={(mod) =>
				`/instruktur/kursusku/${courseId}/${mod.id}${serverMode ? '?src=server' : ''}`}
		/>

		<!-- ORGANISM: pratinjau alur belajar draf (langsung mengikuti edit) -->
		<section aria-labelledby="roadmap-preview-heading" class="mt-6">
			<div class="mb-3">
				<h2 id="roadmap-preview-heading" class="text-lg font-bold text-slate-900">
					Pratinjau Alur Belajar
				</h2>
				<p class="text-xs text-slate-500">
					Tampilan jalur Modul → Sub-modul seperti yang dilihat peserta. Klik node untuk info.
					{#if stats}
						({stats.estimatedLabel}){/if}
				</p>
			</div>
			<CourseRoadmap modules={editableModules} {courseId} preview />
		</section>

		<div
			class="mt-6 flex flex-col gap-3 rounded-2xl border border-slate-200 bg-white p-5 sm:flex-row sm:items-center sm:justify-between"
		>
			<div>
				<p class="text-sm font-bold text-slate-900">
					{serverMode
						? 'Perubahan struktur kurikulum tersimpan langsung ke server'
						: 'Kurikulum tersimpan sebagai draf lokal'}
				</p>
				<p class="text-xs text-slate-500">
					Total {editableModules.length} modul · {totalSubs} sub-modul · {totalMats} materi. {serverMode
						? 'Klik Simpan untuk memverifikasi sinkronisasi.'
						: 'Klik Simpan untuk menerbitkan perubahan.'}
				</p>
			</div>
			<div class="flex gap-2">
				<a
					href="/instruktur/kursusku"
					class="inline-flex items-center justify-center gap-2 rounded-xl border border-slate-200 bg-white px-5 py-2.5 text-xs font-bold text-slate-700 transition-all duration-200 ease-smooth hover:bg-slate-50 active:scale-[0.98] focus-visible:outline-2 focus-visible:outline-slate-500"
				>
					<i class="fa-solid fa-arrow-left" aria-hidden="true"></i> Kursusku
				</a>
				<button
					type="button"
					onclick={() =>
						serverMode
							? void verifySaved()
							: markSaved('Draf kurikulum tersimpan (simulasi sisi klien).')}
					class="inline-flex items-center justify-center gap-2 rounded-xl bg-blue-600 px-5 py-2.5 text-xs font-bold text-white transition-all duration-200 ease-smooth hover:bg-blue-700 active:scale-[0.98] focus-visible:outline-2 focus-visible:outline-blue-600"
				>
					<i class="fa-solid fa-floppy-disk" aria-hidden="true"></i> Simpan Kurikulum
				</button>
			</div>
		</div>

		<!-- K-08: jejak perubahan draf lokal (bukan versi resmi backend) -->
		<details class="mt-6 overflow-hidden rounded-2xl border border-slate-200 bg-white">
			<summary
				class="flex min-h-11 cursor-pointer list-none items-center gap-2.5 px-5 py-3.5 text-sm font-bold text-slate-800 transition-colors hover:bg-slate-50 focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-blue-600 [&::-webkit-details-marker]:hidden"
			>
				<i class="fa-solid fa-clock-rotate-left text-slate-400" aria-hidden="true"></i>
				Riwayat perubahan draf
				<span class="rounded-full bg-slate-100 px-2.5 py-0.5 text-[11px] font-bold text-slate-600"
					>v{draftMeta.version} · lokal</span
				>
			</summary>
			<div class="border-t border-slate-100 px-5 py-4">
				{#if draftMeta.log.length === 0}
					<p class="text-xs text-slate-500">Belum ada perubahan tercatat pada draf ini.</p>
				{:else}
					<ol class="space-y-2">
						{#each draftMeta.log as entry (entry.at)}
							<li
								class="flex flex-col gap-2 rounded-xl bg-slate-50 px-3.5 py-2.5 text-xs sm:flex-row sm:items-center sm:justify-between"
							>
								<div class="min-w-0">
									<p class="font-semibold text-slate-700">{entry.summary}</p>
									<p class="mt-0.5 text-[11px] text-slate-400">
										{new Date(entry.at).toLocaleString('id-ID', {
											day: 'numeric',
											month: 'short',
											hour: '2-digit',
											minute: '2-digit'
										})}
									</p>
								</div>
								<div
									class="flex shrink-0 items-center gap-1.5"
									role="group"
									aria-label={`Klasifikasi perubahan ${entry.summary}`}
								>
									<button
										type="button"
										onclick={() => markEntryKind(entry.at, 'ringan')}
										aria-pressed={entry.kind === 'ringan'}
										title="Ringan: typo/format/sampul/judul — tanpa pengulangan progres"
										class={`rounded-lg px-2.5 py-1.5 text-[11px] font-bold transition-colors focus-visible:outline-2 focus-visible:outline-emerald-600 ${entry.kind === 'ringan' ? 'bg-emerald-600 text-white' : 'border border-slate-200 bg-white text-slate-500 hover:bg-emerald-50 hover:text-emerald-700'}`}
									>
										Ringan
									</button>
									<button
										type="button"
										onclick={() => markEntryKind(entry.at, 'penting')}
										aria-pressed={entry.kind === 'penting'}
										title="Penting: ubah isi kuis/tugas/ambang lulus atau hapus materi"
										class={`rounded-lg px-2.5 py-1.5 text-[11px] font-bold transition-colors focus-visible:outline-2 focus-visible:outline-red-600 ${entry.kind === 'penting' ? 'bg-red-600 text-white' : 'border border-slate-200 bg-white text-slate-500 hover:bg-red-50 hover:text-red-700'}`}
									>
										Penting
									</button>
								</div>
							</li>
						{/each}
					</ol>
				{/if}
				<div class="mt-3 flex flex-wrap gap-2">
					<button
						type="button"
						onclick={downloadBackup}
						class="inline-flex min-h-10 items-center justify-center gap-2 rounded-xl border border-slate-200 bg-white px-4 py-2 text-xs font-bold text-slate-700 transition-colors hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-blue-600"
					>
						<i class="fa-solid fa-download" aria-hidden="true"></i> Unduh cadangan
					</button>
					<button
						type="button"
						onclick={() => backupInput?.click()}
						class="inline-flex min-h-10 items-center justify-center gap-2 rounded-xl border border-slate-200 bg-white px-4 py-2 text-xs font-bold text-slate-700 transition-colors hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-blue-600"
					>
						<i class="fa-solid fa-upload" aria-hidden="true"></i> Pulihkan cadangan
					</button>
					<input
						type="file"
						accept="application/json,.json"
						class="sr-only"
						bind:this={backupInput}
						onchange={(e) => void restoreBackup(e.currentTarget.files?.[0])}
						aria-label="Pilih berkas cadangan draf (JSON)"
					/>
				</div>
				{#if backupMessage}
					<p
						role="status"
						class="mt-2 text-xs font-semibold {backupOk ? 'text-emerald-700' : 'text-red-600'}"
					>
						{backupMessage}
					</p>
				{/if}
				<p role="note" class="mt-3 text-[11px] leading-relaxed text-slate-400">
					Catatan perangkat ini saja — progres peserta tidak ikut berubah. Cadangan melindungi draf
					bila penyimpanan browser dibersihkan. Klasifikasi penting vs ringan diputus instruktur
					pemilik kursus.
				</p>
			</div>
		</details>
	{/if}

</div>
