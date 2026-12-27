<script lang="ts">
	import { page } from '$app/state';
	import PublicHeader from '$lib/components/public/PublicHeader.svelte';
	import PublicFooter from '$lib/components/public/PublicFooter.svelte';
	import SeoHead from '$lib/components/SeoHead.svelte';
	import { canonicalPath, getSiteUrl, altUrls } from '$lib/seo/site';
	import { lp, jsonLdLang, type Locale } from '$lib/i18n/locale';
	import { reveal } from '$lib/actions/reveal';
	import { t, ta } from '$lib/i18n/index';
	import kamiBg from '$lib/assets/kami.jpg';
	import { TENTANG_FEATURES, TENTANG_FORMATS, TENTANG_STATS, TENTANG_SUBPAGES } from '$lib/data/tentang';

	const lang: Locale = $derived(page.params.lang === 'en' ? 'en' : 'id');

	/** Sub-halaman, statistik, fitur, dan format mengikuti bahasa aktif. */
	const siblings = $derived.by(() => {
		const text: Record<string, { title: string; desc: string }> = {
			'arti-nama': { title: t(lang, 'about.subArtiNamaTitle'), desc: t(lang, 'about.subArtiNamaDesc') },
			'cara-kerja': { title: t(lang, 'about.subCaraKerjaTitle'), desc: t(lang, 'about.subCaraKerjaDesc') },
			kontak: { title: t(lang, 'about.subKontakTitle'), desc: t(lang, 'about.subKontakDesc') },
			keunggulan: { title: t(lang, 'about.subKeunggulanTitle'), desc: t(lang, 'about.subKeunggulanDesc') }
		};
		return TENTANG_SUBPAGES.filter((s) => s.id !== 'keunggulan').map((s) => ({
			...s,
			title: text[s.id]?.title ?? s.title,
			desc: text[s.id]?.desc ?? s.desc
		}));
	});
	const statItems = $derived(
		TENTANG_STATS.map((s, i) => ({
			value: s.value,
			label: [t(lang, 'about.statRoleLabel'), t(lang, 'about.statStepLabel'), t(lang, 'about.statCertLabel')][i] ?? s.label,
			desc: [t(lang, 'about.statRoleDesc'), t(lang, 'about.statStepDesc'), t(lang, 'about.statCertDesc')][i] ?? s.desc
		}))
	);
	const featItems = $derived.by(() => {
		const titles = ta(lang, 'about.featTitles');
		const descs = ta(lang, 'about.featDescs');
		return TENTANG_FEATURES.map((f, i) => ({
			icon: f.icon,
			title: titles[i] ?? f.title,
			desc: descs[i] ?? f.desc
		}));
	});
	const fmtItems = $derived.by(() => {
		const labels = ta(lang, 'about.fmtLabels');
		const descs = ta(lang, 'about.fmtDescs');
		return TENTANG_FORMATS.map((f, i) => ({
			icon: f.icon,
			label: labels[i] ?? f.label,
			desc: descs[i] ?? f.desc
		}));
	});

	/** Aksen gradasi medali fitur (berurutan, berputar per fitur). */
	const featAccents = [
		'from-royal to-teal',
		'from-teal to-emerald-500',
		'from-amber-400 to-orange-500',
		'from-violet-500 to-royal'
	];

	const keunggulanJsonLd = $derived([
		{
			'@context': 'https://schema.org',
			'@type': 'AboutPage',
			name: t(lang, 'about.unggulPageTitle'),
			description: t(lang, 'about.unggulPageDesc'),
			url: canonicalPath(lp(lang, '/tentang/keunggulan')),
			inLanguage: jsonLdLang(lang),
			isPartOf: { '@type': 'WebSite', name: 'ARISTOTELES', url: getSiteUrl() }
		}
	]);
</script>

<SeoHead
	title={t(lang, 'about.unggulPageTitle')}
	description={t(lang, 'about.unggulPageDesc')}
	path={lp(lang, '/tentang/keunggulan')}
	lang={lang}
	alternates={altUrls(lp(lang, '/tentang/keunggulan'))}
	jsonLd={keunggulanJsonLd}
/>

<PublicHeader active="tentang" />

<main>
	<!-- Hero: copy + foto dengan strip statistik menyatu -->
	<section class="relative overflow-hidden bg-abyss">
		<div class="pointer-events-none absolute inset-0" aria-hidden="true">
			<div class="absolute -top-32 -left-24 h-96 w-96 rounded-full bg-royal/30 blur-3xl"></div>
			<div class="absolute -right-24 -bottom-32 h-80 w-80 rounded-full bg-teal/20 blur-3xl"></div>
		</div>

		<div class="relative mx-auto grid max-w-7xl grid-cols-1 items-center gap-12 px-4 pt-12 pb-24 sm:px-6 sm:pt-16 lg:grid-cols-2 lg:gap-16 lg:px-8 lg:pb-28">
			<div>
				<nav aria-label="Breadcrumb">
					<ol class="flex flex-wrap items-center gap-2 text-xs font-semibold">
						<li>
							<a href={lp(lang, '/')} class="rounded text-slate-300 transition-colors hover:text-white focus-visible:outline-2 focus-visible:outline-white">
								{t(lang, 'about.crumbHome')}
							</a>
						</li>
						<li aria-hidden="true" class="text-slate-500">/</li>
						<li>
							<a href={lp(lang, '/tentang/arti-nama')} class="rounded text-slate-300 transition-colors hover:text-white focus-visible:outline-2 focus-visible:outline-white">
								{t(lang, 'about.crumbAbout')}
							</a>
						</li>
						<li aria-hidden="true" class="text-slate-500">/</li>
						<li aria-current="page" class="text-teal">{t(lang, 'about.subKeunggulanTitle')}</li>
					</ol>
				</nav>
				<p class="mt-8 inline-flex items-center gap-2 rounded-full border border-teal/40 bg-teal/10 px-4 py-1.5 font-heading text-xs font-bold tracking-[0.18em] text-teal uppercase">
					<span class="h-1.5 w-1.5 rounded-full bg-teal" aria-hidden="true"></span>
					{t(lang, 'about.unggulEyebrow')}
				</p>
				<h1 class="mt-6 font-heading text-4xl leading-[1.08] font-extrabold tracking-tight text-balance text-white sm:text-5xl">
					{t(lang, 'about.unggulHeroTitle')}
				</h1>
				<p class="mt-5 max-w-xl text-sm leading-relaxed text-slate-300 sm:text-base">
					{t(lang, 'about.unggulPageDesc')}
				</p>
				<div class="mt-8 flex flex-col gap-3 sm:flex-row sm:items-center">
					<a
						href={lp(lang, '/register')}
						class="group inline-flex min-h-[52px] items-center justify-center gap-2 rounded-full bg-teal px-8 font-heading text-sm font-bold text-abyss shadow-xl shadow-teal/25 transition-all duration-200 hover:-translate-y-0.5 hover:bg-white focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-teal"
					>
						{t(lang, 'about.unggulCtaStart')} <i class="fa-solid fa-arrow-right text-xs transition-transform duration-200 group-hover:translate-x-1" aria-hidden="true"></i>
					</a>
					<a
						href={lp(lang, '/pelatihan')}
						class="inline-flex min-h-[52px] items-center justify-center gap-2 rounded-full border border-white/25 bg-white/5 px-8 font-heading text-sm font-bold text-white backdrop-blur transition-all duration-200 hover:-translate-y-0.5 hover:border-white/60 hover:bg-white/15 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-white"
					>
						<i class="fa-solid fa-layer-group text-xs text-teal" aria-hidden="true"></i>
						{t(lang, 'about.unggulCtaCatalog')}
					</a>
				</div>
			</div>

			<div use:reveal>
				<figure class="relative">
					<div class="relative overflow-hidden rounded-3xl shadow-2xl shadow-black/40 ring-1 ring-white/15">
						<img src={kamiBg} alt="" aria-hidden="true" class="aspect-[4/3] w-full object-cover" loading="eager" fetchpriority="high" />
						<div class="absolute inset-0 bg-gradient-to-t from-abyss/70 via-transparent to-transparent" aria-hidden="true"></div>
						<p class="absolute bottom-4 left-4 inline-flex items-center gap-2 rounded-full bg-black/35 px-4 py-2 font-heading text-xs font-bold text-white backdrop-blur">
							<i class="fa-solid fa-award text-teal" aria-hidden="true"></i>
							{t(lang, 'about.unggulFactLabel')}
						</p>
					</div>
					<dl class="relative z-10 mx-4 -mt-10 grid grid-cols-3 divide-x divide-mist rounded-2xl bg-white p-4 shadow-xl shadow-slate-900/15 sm:mx-8 sm:p-5">
						{#each statItems as stat, i (stat.label)}
							<div use:reveal={{ delay: i * 80 }} class="px-3 text-center first:pl-0 sm:px-5">
								<dt class="font-heading text-[10px] font-extrabold tracking-[0.14em] text-slate-500 uppercase sm:text-[11px]">{stat.label}</dt>
								<dd class="mt-1 font-heading text-3xl font-extrabold text-abyss tabular-nums sm:text-4xl">{stat.value}</dd>
								<dd class="mt-0.5 hidden text-[11px] leading-snug text-slate-500 sm:block">{stat.desc}</dd>
							</div>
						{/each}
					</dl>
				</figure>
			</div>
		</div>

		<div class="relative h-10 overflow-hidden" aria-hidden="true">
			<svg viewBox="0 0 1440 40" preserveAspectRatio="none" class="h-full w-full">
				<path d="M0,40 C360,0 1080,0 1440,40 L1440,40 L0,40 Z" class="fill-white"></path>
			</svg>
		</div>
	</section>

	<!-- Keunggulan: heading lengket + daftar fitur -->
	<section aria-labelledby="keunggulan-heading" class="bg-white">
		<div class="mx-auto grid max-w-7xl grid-cols-1 gap-10 px-4 py-14 sm:px-6 sm:py-20 lg:grid-cols-[0.85fr_1.35fr] lg:gap-16 lg:px-8">
			<div use:reveal class="self-start lg:sticky lg:top-24">
				<p class="flex items-center gap-3 font-heading text-xs font-bold tracking-[0.18em] text-royal uppercase">
					<span class="h-px w-8 bg-royal" aria-hidden="true"></span>
					{t(lang, 'about.unggulEyebrow')}
				</p>
				<h2 id="keunggulan-heading" class="mt-3 font-heading text-3xl font-extrabold tracking-tight text-balance text-abyss sm:text-4xl">
					{t(lang, 'about.unggulFeatTitle')}
				</h2>
				<p class="mt-4 max-w-md text-sm leading-relaxed text-slate-600 sm:text-base">
					{t(lang, 'about.unggulFeatSub')}
				</p>
				<svg viewBox="0 0 220 36" class="mt-6 hidden h-9 w-56 text-teal lg:block" aria-hidden="true" fill="none">
					<path d="M4 6 C60 30 120 4 216 24" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-dasharray="1 10"></path>
					<path d="M206 14 L218 24 L204 30" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"></path>
				</svg>
				<a
					href={lp(lang, '/pelatihan')}
					class="group mt-6 inline-flex min-h-[44px] items-center gap-2 rounded text-sm font-bold text-royal transition-colors hover:text-royal-hover focus-visible:outline-2 focus-visible:outline-royal"
				>
					{t(lang, 'about.unggulCtaCatalog')}
					<i class="fa-solid fa-arrow-right text-xs transition-transform duration-200 group-hover:translate-x-1" aria-hidden="true"></i>
				</a>
			</div>

			<ol class="space-y-4">
				{#each featItems as item, i (item.title)}
					<li
						use:reveal={{ delay: i * 70 }}
						class="group flex items-start gap-5 rounded-3xl border border-mist bg-ice/40 p-6 transition-all duration-200 hover:-translate-y-1 hover:border-royal/40 hover:bg-white hover:shadow-xl hover:shadow-slate-900/10 sm:p-7"
					>
						<span
							class={`flex h-14 w-14 shrink-0 items-center justify-center rounded-2xl bg-gradient-to-br text-xl text-white shadow-lg shadow-slate-900/10 transition-transform duration-200 group-hover:scale-105 ${featAccents[i % featAccents.length]}`}
							aria-hidden="true"
						>
							<i class="fa-solid {item.icon}"></i>
						</span>
						<div class="min-w-0">
							<h3 class="font-heading text-lg font-extrabold text-balance text-abyss sm:text-xl">{item.title}</h3>
							<p class="mt-1.5 text-sm leading-relaxed text-slate-600 sm:text-base">{item.desc}</p>
						</div>
					</li>
				{/each}
			</ol>
		</div>
	</section>

	<!-- Format belajar: kartu terang -->
	<section aria-labelledby="format-heading" class="border-y border-mist bg-ice/60">
		<div class="mx-auto max-w-7xl px-4 py-14 sm:px-6 sm:py-20 lg:px-8">
			<div use:reveal class="mx-auto max-w-2xl text-center">
				<p class="flex items-center justify-center gap-3 font-heading text-xs font-bold tracking-[0.18em] text-royal uppercase">
					<span class="h-px w-8 bg-royal" aria-hidden="true"></span>
					<i class="fa-solid fa-shapes text-xs" aria-hidden="true"></i>
					{t(lang, 'about.unggulFormatTitle')}
					<span class="h-px w-8 bg-royal" aria-hidden="true"></span>
				</p>
				<h2 id="format-heading" class="mt-3 font-heading text-3xl font-extrabold tracking-tight text-balance text-abyss sm:text-4xl">
					{t(lang, 'about.unggulFormatTitle')}
				</h2>
				<p class="mt-3 text-sm leading-relaxed text-slate-600 sm:text-base">{t(lang, 'about.unggulFormatSub')}</p>
			</div>

			<ul class="mt-10 grid grid-cols-1 gap-5 sm:grid-cols-2 lg:grid-cols-3">
				{#each fmtItems as format, i (format.label)}
					<li
						use:reveal={{ delay: (i % 3) * 70 }}
						class="group flex items-center gap-4 rounded-2xl border border-mist bg-white p-5 transition-all duration-200 hover:-translate-y-1 hover:border-royal/40 hover:shadow-xl hover:shadow-slate-900/10"
					>
						<span class="flex h-12 w-12 shrink-0 items-center justify-center rounded-full bg-ice text-lg text-royal transition-colors duration-200 group-hover:bg-royal group-hover:text-white" aria-hidden="true">
							<i class="fa-solid {format.icon}"></i>
						</span>
						<span class="min-w-0">
							<span class="block font-heading text-base font-bold text-abyss">{format.label}</span>
							<span class="mt-0.5 block text-sm text-slate-500">{format.desc}</span>
						</span>
					</li>
				{/each}
			</ul>
		</div>
	</section>

	<!-- CTA panel gelap -->
	<section aria-label="Ajakan mulai belajar" class="bg-white">
		<div class="mx-auto max-w-7xl px-4 py-14 sm:px-6 sm:py-20 lg:px-8">
			<div use:reveal class="relative overflow-hidden rounded-[2rem] bg-abyss px-6 py-14 text-center shadow-2xl shadow-abyss/20 sm:px-12 sm:py-16">
				<div class="pointer-events-none absolute inset-0" aria-hidden="true">
					<div class="absolute -top-24 left-[15%] h-64 w-64 rounded-full bg-teal/25 blur-3xl"></div>
					<div class="absolute -right-16 -bottom-24 h-64 w-64 rounded-full bg-royal/40 blur-3xl"></div>
				</div>
				<div class="relative mx-auto max-w-2xl">
					<h2 class="font-heading text-3xl font-extrabold tracking-tight text-balance text-white sm:text-4xl">
						{t(lang, 'about.unggulCtaTitle')}
					</h2>
					<p class="mt-3 text-sm leading-relaxed text-slate-300 sm:text-base">
						{t(lang, 'about.unggulCtaSub')}
					</p>
					<div class="mt-8 flex flex-col justify-center gap-3 sm:flex-row sm:items-center">
						<a
							href={lp(lang, '/register')}
							class="group inline-flex min-h-[52px] items-center justify-center gap-2 rounded-full bg-white px-8 font-heading text-sm font-bold text-abyss shadow-xl shadow-black/30 transition-all duration-200 hover:-translate-y-0.5 hover:bg-ice focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-white"
						>
							{t(lang, 'about.unggulCtaStart')} <i class="fa-solid fa-arrow-right text-xs transition-transform duration-200 group-hover:translate-x-1" aria-hidden="true"></i>
						</a>
						<a
							href={lp(lang, '/pelatihan')}
							class="inline-flex min-h-[52px] items-center justify-center gap-2 rounded-full border border-white/25 bg-white/5 px-8 font-heading text-sm font-bold text-white backdrop-blur transition-all duration-200 hover:-translate-y-0.5 hover:border-white/60 hover:bg-white/15 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-white"
						>
							{t(lang, 'about.unggulCtaCatalog')}
						</a>
					</div>
				</div>
			</div>
		</div>
	</section>

	<!-- Sub-halaman lain: kartu -->
	<section aria-labelledby="tentang-lain-heading" class="border-t border-mist bg-white">
		<div class="mx-auto max-w-7xl px-4 py-14 sm:px-6 sm:py-16 lg:px-8">
			<div use:reveal class="flex flex-wrap items-end justify-between gap-3">
				<h2 id="tentang-lain-heading" class="font-heading text-xl font-extrabold text-abyss sm:text-2xl">
					{t(lang, 'about.exploreTitle')}
				</h2>
				<a href={lp(lang, '/tentang/arti-nama')} class="group inline-flex min-h-[44px] items-center gap-2 rounded text-sm font-bold text-royal hover:text-royal-hover focus-visible:outline-2 focus-visible:outline-royal">
					{t(lang, 'about.exploreFromStart')} <i class="fa-solid fa-arrow-right text-xs transition-transform duration-200 group-hover:translate-x-1" aria-hidden="true"></i>
				</a>
			</div>
			<div class="mt-6 grid grid-cols-1 gap-5 sm:grid-cols-3">
				{#each siblings as sib, i (sib.id)}
					<a
						use:reveal={{ delay: i * 70 }}
						href={lp(lang, sib.href)}
						class="group flex flex-col rounded-2xl border border-mist bg-white p-5 transition-all duration-200 hover:-translate-y-1 hover:border-royal/40 hover:shadow-xl hover:shadow-slate-900/10 focus-visible:outline-2 focus-visible:outline-royal"
					>
						<span class="flex h-11 w-11 items-center justify-center rounded-xl bg-ice text-lg text-royal transition-colors duration-200 group-hover:bg-royal group-hover:text-white" aria-hidden="true">
							<i class="fa-solid {sib.icon}"></i>
						</span>
						<span class="mt-4 block font-heading text-base font-bold text-abyss">{sib.title}</span>
						<span class="mt-0.5 block truncate text-sm text-slate-500">{sib.desc}</span>
						<span class="mt-4 inline-flex items-center gap-2 text-sm font-bold text-royal">
							<i class="fa-solid fa-arrow-right text-xs transition-transform duration-200 group-hover:translate-x-1" aria-hidden="true"></i>
						</span>
					</a>
				{/each}
			</div>
		</div>
	</section>
</main>

<PublicFooter />
