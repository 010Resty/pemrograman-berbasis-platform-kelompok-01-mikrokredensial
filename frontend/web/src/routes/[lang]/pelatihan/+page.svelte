<script lang="ts">
	import { onMount } from 'svelte';
	import { page as routePage } from '$app/state';
	import { lp, jsonLdLang, type Locale } from '$lib/i18n/locale';
	import { t } from '$lib/i18n/index';
	import { altUrls } from '$lib/seo/site';
	import PublicHeader from '$lib/components/public/PublicHeader.svelte';
	import PublicFooter from '$lib/components/public/PublicFooter.svelte';
	import SeoHead from '$lib/components/SeoHead.svelte';
	import { canonicalPath } from '$lib/seo/site';
	import { reveal } from '$lib/actions/reveal';
	import { fetchPublicCourseList } from '$lib/api/courses';
	import { fetchPathDetail, fetchPaths } from '$lib/api/learning-paths';
	import { buildSrcSet } from '$lib/api/responsive';
	import { toast } from '$lib/stores/toast.svelte';

	/** Satu grup cabang + nama kursus di dalamnya (cermin respons detail Path). */
	interface RoadmapGroup {
		id: number;
		title: string;
		courses: string[];
	}

	/** Learning Path terbit versi ringkas: identitas + urutan roadmap kursusnya. */
	interface RoadmapPath {
		id: number;
		slug: string;
		title: string;
		description: string | null;
		coverImage: string | null;
		priceLabel: string;
		priceNominal: number;
		courseCount: number;
		/** Nama kursus unik mengikuti urutan node (posisi menaik) — isi roadmap. */
		courses: string[];
		groups: RoadmapGroup[];
	}

	/** Langkah roadmap yang tampil penuh pada satu baris; sisanya diringkas "+N lagi". */
	const MAX_STEPS = 6;

	let search = $state('');
	let debouncedSearch = $state('');
	let { data }: { data: { origin: string; paths: RoadmapPath[] } } = $props();
	const lang: Locale = $derived(routePage.params.lang === 'en' ? 'en' : 'id');
	// svelte-ignore state_referenced_locally -- seed SSR: snapshot awal, update via fetch browser
	let paths = $state<RoadmapPath[]>(data.paths);
	// svelte-ignore state_referenced_locally -- seed SSR: snapshot awal, update via fetch browser
	let pathsLoading = $state(data.paths.length === 0);
	let loadError = $state('');
	let pathsSeq = 0;

	/** Saring lokal atas Path yang sudah termuat: judul, deskripsi, dan nama kursus/cabang. */
	const filteredPaths = $derived.by(() => {
		const q = debouncedSearch.trim().toLowerCase();
		if (!q) return paths;
		return paths.filter((p) => {
			const haystack = [
				p.title,
				p.description ?? '',
				...p.courses,
				...p.groups.flatMap((g) => [g.title, ...g.courses])
			]
				.join(' ')
				.toLowerCase();
			return haystack.includes(q);
		});
	});

	/**
	 * Muat semua Learning Path terbit + isi roadmapnya (cermin kartu Path landing):
	 * daftar publik dulu, lalu detail tiap Path untuk urutan kursus dan cabangnya.
	 * Path yang detailnya gagal dilewati, bukan menggagalkan seluruh daftar.
	 */
	async function loadPaths(): Promise<void> {
		const my = ++pathsSeq;
		pathsLoading = true;
		loadError = '';
		try {
			const list = await fetchPaths();
			const pubs = list.paths.filter((p) => p.status === 'published');
			let titles = new Map<number, string>();
			try {
				const cs = await fetchPublicCourseList({ status: 'published', limit: 100 });
				titles = new Map(cs.map((c) => [c.id, c.title]));
			} catch {
				titles = new Map();
			}
			const built = await Promise.all(
				pubs.map(async (p): Promise<RoadmapPath | null> => {
					try {
						const d = await fetchPathDetail(p.id);
						const courseByNode = new Map(d.nodes.map((n) => [n.id, n.courseId]));
						const seen: string[] = [];
						const pushName = (courseId: number | undefined) => {
							if (courseId === undefined) return;
							const nm = titles.get(courseId) ?? `Course #${courseId}`;
							if (!seen.includes(nm)) seen.push(nm);
						};
						const orderedNodes = [...d.nodes].sort(
							(a, b) => a.position - b.position || a.id - b.id
						);
						for (const n of orderedNodes) pushName(n.courseId);
						return {
							id: p.id,
							slug: p.slug,
							title: p.title,
							description: p.description,
							coverImage: p.coverImage,
							priceLabel: p.priceLabel,
							priceNominal: p.priceNominal,
							courseCount: new Set(d.nodes.map((n) => n.courseId)).size,
							courses: seen,
							groups: d.groups.map((g) => {
								const names: string[] = [];
								for (const o of d.options.filter((x) => x.groupId === g.id)) {
									const cid = courseByNode.get(o.entryNodeId);
									const nm =
										cid !== undefined ? (titles.get(cid) ?? `Course #${cid}`) : null;
									if (nm && !names.includes(nm)) names.push(nm);
								}
								return { id: g.id, title: g.title, courses: names };
							})
						};
					} catch {
						return null;
					}
				})
			);
			if (my !== pathsSeq) return;
			paths = built.filter((p): p is RoadmapPath => p !== null);
		} catch (e) {
			if (my !== pathsSeq) return;
			loadError = e instanceof Error ? e.message : t(lang, 'catalog.errDefault');
			if ((e as { httpStatus?: number })?.httpStatus !== 429) toast.error(loadError);
		} finally {
			if (my === pathsSeq) pathsLoading = false;
		}
	}

	function resetSearch(): void {
		search = '';
		debouncedSearch = '';
	}

	// Debounce pencarian 400 ms (pola sama dengan katalog lama: tanpa spam backend).
	$effect(() => {
		const q = search;
		const timer = setTimeout(() => {
			if (debouncedSearch !== q) debouncedSearch = q;
		}, 400);
		return () => clearTimeout(timer);
	});

	// Mount pertama: data SSR sudah tampil → tidak perlu fetch ulang.
	onMount(() => {
		if (paths.length === 0) void loadPaths();
	});

	const pelatihanJsonLd = $derived([
		{
			'@context': 'https://schema.org',
			'@type': 'CollectionPage',
			name: t(lang, 'catalog.schemaName'),
			description: t(lang, 'catalog.schemaDesc'),
			url: canonicalPath(lp(lang, '/pelatihan'), data.origin),
			inLanguage: jsonLdLang(lang)
		},
		{
			'@type': 'BreadcrumbList',
			itemListElement: [
				{ '@type': 'ListItem', position: 1, name: t(lang, 'common.home'), item: canonicalPath(lp(lang, '/'), data.origin) },
				{ '@type': 'ListItem', position: 2, name: t(lang, 'nav.pelatihan'), item: canonicalPath(lp(lang, '/pelatihan'), data.origin) }
			]
		}
	]);
</script>

<SeoHead
	title={t(lang, 'catalog.pageTitle')}
	description={t(lang, 'catalog.pageDesc')}
	path={lp(lang, '/pelatihan')}
	origin={data.origin}
	lang={lang}
	alternates={altUrls(lp(lang, '/pelatihan'), data.origin)}
	jsonLd={pelatihanJsonLd}
/>

<PublicHeader active="pelatihan" />

<main>
	<!-- Hero roadmap -->
	<section class="relative overflow-hidden bg-white">
		<div class="pointer-events-none absolute inset-0" aria-hidden="true">
			<div class="absolute -top-32 right-[10%] h-72 w-72 rounded-full bg-ice blur-3xl"></div>
		</div>
		<div class="relative mx-auto max-w-7xl px-4 py-14 sm:px-6 sm:py-16 lg:px-8">
			<p class="flex items-center gap-3 font-heading text-xs font-bold tracking-[0.18em] text-teal uppercase">
				<span class="h-px w-8 bg-teal" aria-hidden="true"></span>
				{t(lang, 'catalog.heroEyebrow')}
			</p>
			<h1 class="mt-3 max-w-2xl font-heading text-4xl font-extrabold tracking-tight text-abyss sm:text-5xl">
				{t(lang, 'catalog.heroTitle')}
			</h1>
			<p class="mt-3 max-w-2xl text-sm leading-relaxed text-slate-600 sm:text-base">
				{t(lang, 'catalog.heroSub')}
			</p>
		</div>
	</section>

	<!-- Daftar roadmap -->
	<section aria-labelledby="pelatihan-heading" class="border-t border-mist bg-white pb-20">
		<div class="mx-auto max-w-7xl px-4 pt-10 sm:px-6 lg:px-8">
			<h2 id="pelatihan-heading" class="sr-only">{t(lang, 'catalog.listHeading')}</h2>

			<div class="mb-6 flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between">
				<search class="w-full max-w-md">
					<div class="relative">
						<div class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-slate-400">
							<i class="fa-solid fa-magnifying-glass text-sm" aria-hidden="true"></i>
						</div>
						<label for="pelatihan-search" class="sr-only">{t(lang, 'catalog.searchLabel')}</label>
						<input
							id="pelatihan-search"
							name="q"
							type="search"
							bind:value={search}
							placeholder={t(lang, 'catalog.searchPh')}
							autocomplete="off"
							spellcheck="false"
							autocorrect="off"
							autocapitalize="none"
							enterkeyhint="search"
							class="w-full rounded-xl border border-mist bg-white py-2.5 pr-4 pl-10 text-sm text-slate-800 placeholder:text-slate-400 transition-colors duration-200 focus:border-royal focus:ring-2 focus:ring-royal/20 focus:outline-none"
						/>
					</div>
				</search>
				<p class="text-xs font-medium text-slate-500" role="status">
					{#if debouncedSearch.trim()}
						{t(lang, 'catalog.resultsFor', { q: debouncedSearch.trim(), n: filteredPaths.length })}
					{:else}
						{t(lang, 'catalog.showing', { n: filteredPaths.length })}
					{/if}
				</p>
			</div>

			{#if pathsLoading}
				<div class="flex flex-col gap-5" role="status" aria-label={t(lang, 'catalog.pathLoadingAria')}>
					{#each [1, 2, 3] as i (i)}
						<div class="rounded-2xl border border-mist bg-white p-6">
							<div class="h-5 w-1/2 animate-pulse rounded bg-ice"></div>
							<div class="mt-3 h-3 w-2/3 animate-pulse rounded bg-ice"></div>
							<div class="mt-5 flex flex-wrap gap-2">
								<div class="h-9 w-36 animate-pulse rounded-full bg-ice"></div>
								<div class="h-9 w-44 animate-pulse rounded-full bg-ice"></div>
								<div class="h-9 w-40 animate-pulse rounded-full bg-ice"></div>
							</div>
						</div>
					{/each}
				</div>
			{:else if loadError}
				<div role="alert" class="rounded-2xl border border-red-200 bg-red-50 p-8 text-center">
					<p class="font-heading text-sm font-bold text-red-700">{t(lang, 'catalog.pathErrTitle')}</p>
					<p class="mx-auto mt-1 max-w-md text-xs text-red-600">{loadError}</p>
					<button
						type="button"
						onclick={() => void loadPaths()}
						class="mt-4 inline-flex min-h-11 items-center gap-2 rounded-xl bg-red-600 px-5 font-heading text-xs font-bold text-white transition-colors duration-200 hover:bg-red-700 focus-visible:outline-2 focus-visible:outline-red-600"
					>
						<i class="fa-solid fa-rotate-right" aria-hidden="true"></i> {t(lang, 'catalog.retry')}
					</button>
				</div>
			{:else if filteredPaths.length === 0}
				<div class="rounded-2xl border border-dashed border-mist bg-white p-12 text-center">
					<i class="fa-solid fa-route mb-3 text-3xl text-slate-300" aria-hidden="true"></i>
					<p class="font-heading text-sm font-bold text-abyss">{t(lang, 'catalog.emptyTitle')}</p>
					<p class="mt-1 text-xs text-slate-500">
						{#if debouncedSearch.trim()}
							{t(lang, 'catalog.emptyHintFiltered')}
						{:else}
							{t(lang, 'catalog.emptyHintNone')}
						{/if}
					</p>
					{#if debouncedSearch.trim()}
						<button
							type="button"
							onclick={resetSearch}
							class="mt-4 inline-flex min-h-11 items-center gap-2 rounded-xl border border-mist bg-white px-5 font-heading text-xs font-bold text-slate-600 transition-colors duration-200 hover:border-royal hover:text-royal focus-visible:outline-2 focus-visible:outline-royal"
						>
							<i class="fa-solid fa-rotate-left" aria-hidden="true"></i> {t(lang, 'catalog.reset')}
						</button>
					{/if}
				</div>
			{:else}
				<ol class="flex flex-col gap-5">
					{#each filteredPaths as roadmap, i (roadmap.id)}
						<li use:reveal={{ delay: (i % 4) * 60 }}>
							<article
								class="group relative overflow-hidden rounded-2xl border border-mist bg-white transition-all duration-200 hover:border-teal/50 hover:shadow-xl hover:shadow-slate-900/10"
							>
								<div class="grid sm:grid-cols-[190px_1fr]">
									<div class="relative min-h-28 overflow-hidden bg-abyss sm:min-h-full" aria-hidden="true">
										{#if roadmap.coverImage}
											<img
												src={roadmap.coverImage}
												srcset={buildSrcSet(roadmap.coverImage) ?? undefined}
												sizes="(min-width:640px) 190px, 100vw"
												alt=""
												class="absolute inset-0 h-full w-full object-cover transition duration-500 group-hover:scale-[1.03]"
												loading="lazy"
												decoding="async"
											/>
										{:else}
											<div class="flex h-full min-h-28 items-center justify-center bg-gradient-to-br from-abyss via-royal to-teal sm:min-h-full">
												<i class="fa-solid fa-route text-3xl text-white/90"></i>
											</div>
										{/if}
										<span
											class={`absolute top-3 left-3 rounded-md px-2.5 py-1 font-heading text-[11px] font-bold text-white uppercase ${(roadmap.priceNominal ?? 0) <= 0 ? 'bg-teal' : 'bg-abyss'}`}
										>
											{(roadmap.priceNominal ?? 0) <= 0 ? t(lang, 'home.freeBadge') : roadmap.priceLabel}
										</span>
									</div>

									<div class="p-5 sm:p-6">
										<p class="text-[11px] font-bold tracking-wide text-slate-500 uppercase">
											{roadmap.courseCount} {t(lang, 'home.pathCourses')} · {roadmap.groups.length} {t(lang, 'home.pathGroups')}
										</p>
										<h3 class="mt-1.5 font-heading text-lg leading-snug font-extrabold text-abyss sm:text-xl">
											<a
												href={`/user/paths/${roadmap.id}`}
												class="rounded transition-colors duration-200 group-hover:text-royal focus-visible:outline-2 focus-visible:outline-royal after:absolute after:inset-0"
												aria-label={t(lang, 'catalog.cardAria', { title: roadmap.title })}
												>{roadmap.title}</a
											>
										</h3>
										{#if roadmap.description}
											<p class="mt-1 line-clamp-2 text-sm leading-relaxed text-slate-600">{roadmap.description}</p>
										{/if}

										{#if roadmap.courses.length > 0}
											<ol
												class="mt-4 flex flex-wrap items-stretch gap-2"
												aria-label={t(lang, 'catalog.pathStepsAria', { title: roadmap.title })}
											>
												{#each roadmap.courses.slice(0, MAX_STEPS) as step, stepIndex (step)}
													<li class="flex items-center gap-2">
														<span
															class="inline-flex max-w-60 items-center gap-2 rounded-full border border-teal/30 bg-teal/5 py-1.5 pr-3.5 pl-1.5 text-xs font-semibold text-slate-700"
														>
															<span
																class="flex h-6 w-6 shrink-0 items-center justify-center rounded-full bg-teal font-heading text-[11px] font-extrabold text-white"
																aria-hidden="true">{stepIndex + 1}</span
															>
															<span class="truncate">{step}</span>
														</span>
														{#if stepIndex < Math.min(roadmap.courses.length, MAX_STEPS) - 1}
															<i class="fa-solid fa-arrow-right text-[10px] text-slate-300" aria-hidden="true"></i>
														{/if}
													</li>
												{/each}
												{#if roadmap.courses.length > MAX_STEPS}
													<li class="flex items-center">
														<span class="rounded-full bg-ice px-3 py-1.5 text-xs font-bold text-slate-500">
															+{roadmap.courses.length - MAX_STEPS} {t(lang, 'home.pathMore')}
														</span>
													</li>
												{/if}
											</ol>
										{/if}

										{#if roadmap.groups.length > 0}
											<ul class="mt-3 flex flex-wrap gap-2" aria-label={t(lang, 'home.pathGroups')}>
												{#each roadmap.groups as grp (grp.id)}
													<li class="rounded-xl border border-violet-100 bg-violet-50/60 px-3 py-2">
														<p class="flex items-center gap-1.5 text-xs font-bold text-slate-800">
															<i class="fa-solid fa-code-branch text-[11px] text-violet-500" aria-hidden="true"></i>
															<span>{grp.title}</span>
														</p>
														{#if grp.courses.length > 0}
															<p class="mt-0.5 text-xs text-slate-600">{grp.courses.join(' · ')}</p>
														{/if}
													</li>
												{/each}
											</ul>
										{/if}

										<div class="mt-5 flex items-center justify-between border-t border-mist pt-4">
											<span class="font-heading text-base font-extrabold text-teal">{roadmap.priceLabel}</span>
											<span class="inline-flex items-center gap-1.5 text-xs font-bold text-royal">
												{t(lang, 'home.pathCta')} <i class="fa-solid fa-arrow-right text-[11px] transition-transform duration-200 group-hover:translate-x-1" aria-hidden="true"></i>
											</span>
										</div>
									</div>
								</div>
							</article>
						</li>
					{/each}
				</ol>
			{/if}
		</div>
	</section>
</main>

<PublicFooter />
