<script lang="ts">
	import { page } from '$app/state';
	import PublicHeader from '$lib/components/public/PublicHeader.svelte';
	import PublicFooter from '$lib/components/public/PublicFooter.svelte';
	import SeoHead from '$lib/components/SeoHead.svelte';
	import { canonicalPath, getSiteUrl, altUrls } from '$lib/seo/site';
	import { lp, jsonLdLang, type Locale } from '$lib/i18n/locale';
	import { reveal } from '$lib/actions/reveal';
	import { t, ta } from '$lib/i18n/index';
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

<style>
	@keyframes unggul-ticker {
		from {
			transform: translateX(0);
		}
		to {
			transform: translateX(-50%);
		}
	}
	.unggul-ticker-track {
		animation: unggul-ticker 30s linear infinite;
	}
	@keyframes unggul-float {
		0%,
		100% {
			transform: translateY(0);
		}
		50% {
			transform: translateY(-12px);
		}
	}
	.unggul-float {
		animation: unggul-float 7s ease-in-out infinite;
	}
	@media (prefers-reduced-motion: reduce) {
		.unggul-ticker-track,
		.unggul-float {
			animation: none;
		}
	}
</style>

<PublicHeader active="tentang" />

<main>
	<!-- Hero editorial gelap -->
	<section class="relative overflow-hidden bg-abyss">
		<div class="pointer-events-none absolute inset-0" aria-hidden="true">
			<div class="absolute -top-32 -left-24 h-96 w-96 rounded-full bg-royal/40 blur-3xl"></div>
			<div class="absolute top-1/3 -right-28 h-80 w-80 rounded-full bg-teal/25 blur-3xl"></div>
			<div class="absolute inset-0 bg-[linear-gradient(rgba(255,255,255,0.05)_1px,transparent_1px),linear-gradient(90deg,rgba(255,255,255,0.05)_1px,transparent_1px)] bg-[size:56px_56px] [mask-image:radial-gradient(ellipse_75%_70%_at_50%_35%,black,transparent)]"></div>
			<span class="absolute top-16 right-[6%] hidden font-heading text-[11rem] leading-none font-extrabold text-white/5 select-none lg:block">01</span>
		</div>

		<div class="relative mx-auto max-w-7xl px-4 pt-16 pb-28 sm:px-6 sm:pt-20 sm:pb-32 lg:px-8">
			<div class="max-w-3xl">
				<p class="inline-flex items-center gap-2 rounded-full border border-teal/40 bg-teal/10 px-4 py-1.5 font-heading text-xs font-bold tracking-[0.18em] text-teal uppercase">
					<span class="h-1.5 w-1.5 rounded-full bg-teal" aria-hidden="true"></span>
					{t(lang, 'about.unggulEyebrow')}
				</p>
				<h1 class="mt-6 font-heading text-4xl leading-[1.06] font-extrabold tracking-tight text-balance text-white sm:text-6xl">
					{t(lang, 'about.unggulHeroTitle')}
				</h1>
				<div class="mt-4 h-1.5 w-28 rounded-full bg-gradient-to-r from-teal to-royal" aria-hidden="true"></div>
				<div class="mt-9 flex flex-col gap-3 sm:flex-row sm:items-center">
					<a
						href={lp(lang, '/register')}
						class="group inline-flex min-h-[52px] items-center justify-center gap-2 rounded-2xl bg-teal px-8 font-heading text-sm font-bold text-abyss shadow-xl shadow-teal/25 transition-all duration-200 hover:-translate-y-0.5 hover:bg-white focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-teal"
					>
						{t(lang, 'about.unggulCtaStart')} <i class="fa-solid fa-arrow-right text-xs transition-transform duration-200 group-hover:translate-x-1" aria-hidden="true"></i>
					</a>
					<a
						href={lp(lang, '/pelatihan')}
						class="inline-flex min-h-[52px] items-center justify-center gap-2 rounded-2xl border border-white/25 bg-white/5 px-8 font-heading text-sm font-bold text-white backdrop-blur transition-all duration-200 hover:-translate-y-0.5 hover:border-white/60 hover:bg-white/15 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-white"
					>
						<i class="fa-solid fa-layer-group text-xs text-teal" aria-hidden="true"></i>
						{t(lang, 'about.unggulCtaCatalog')}
					</a>
				</div>
			</div>
		</div>

		<!-- Pita berjalan: judul-judul keunggulan -->
		<div class="relative border-t border-white/10 bg-white/5 py-3.5 backdrop-blur" aria-hidden="true">
			<div class="flex overflow-hidden">
				<div class="unggul-ticker-track flex shrink-0 items-center gap-8 pr-8 whitespace-nowrap">
					{#each [...featItems, ...featItems] as item, k (k)}
						<span class="flex items-center gap-8 font-heading text-xs font-bold tracking-[0.22em] text-white/60 uppercase">
							{item.title}
							<i class="fa-solid fa-star text-[10px] text-teal/70"></i>
						</span>
					{/each}
				</div>
			</div>
		</div>
	</section>

	<!-- Angka struktural: kartu bertumpuk -->
	<section aria-label={t(lang, 'about.unggulFactLabel')} class="bg-white">
		<div class="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
			<dl class="relative z-10 -mt-14 grid grid-cols-1 gap-5 sm:-mt-16 sm:grid-cols-3">
				{#each statItems as stat, i (stat.label)}
					<div use:reveal={{ delay: i * 90 }} class="group relative overflow-hidden rounded-3xl border border-mist bg-white p-6 shadow-xl shadow-slate-900/5 transition-all duration-200 hover:-translate-y-1 hover:shadow-2xl hover:shadow-royal/10 sm:p-7">
						<div class="flex items-start justify-between gap-4">
							<dd class="font-heading text-5xl font-extrabold text-abyss tabular-nums sm:text-6xl" aria-hidden="true">{stat.value}</dd>
							<span class="rounded-full bg-ice px-3 py-1 font-heading text-xs font-extrabold text-royal" aria-hidden="true">
								{String(i + 1).padStart(2, '0')}
							</span>
						</div>
						<div class="mt-4 border-t-2 border-dashed border-mist pt-4">
							<dt class="font-heading text-base font-bold text-abyss">{stat.label}</dt>
							<dd class="mt-1 text-sm leading-relaxed text-slate-500">{stat.desc}</dd>
						</div>
						<span class="pointer-events-none absolute -right-5 -bottom-7 font-heading text-8xl font-extrabold text-ice transition-colors duration-200 group-hover:text-royal/10" aria-hidden="true">
							{stat.value}
						</span>
					</div>
				{/each}
			</dl>
		</div>
	</section>

	<!-- Keunggulan: bento -->
	<section aria-label="Keunggulan platform" class="bg-white">
		<div class="mx-auto max-w-7xl px-4 py-14 sm:px-6 sm:py-20 lg:px-8">
			<ul class="grid grid-cols-1 gap-5 sm:grid-cols-2 lg:grid-cols-3">
				{#each featItems as item, i (item.title)}
					{#if i === 0}
						<li use:reveal class="group relative overflow-hidden rounded-3xl bg-abyss p-7 transition-all duration-200 hover:-translate-y-1 hover:shadow-2xl hover:shadow-abyss/30 sm:col-span-2 sm:p-8">
							<div class="pointer-events-none absolute inset-0" aria-hidden="true">
								<div class="absolute -top-20 -right-20 h-64 w-64 rounded-full bg-royal/40 blur-3xl transition-opacity duration-300 group-hover:opacity-100"></div>
								<div class="absolute -bottom-24 -left-16 h-56 w-56 rounded-full bg-teal/25 blur-3xl"></div>
								<span class="absolute right-6 bottom-2 font-heading text-8xl font-extrabold text-white/5 select-none">01</span>
							</div>
							<div class="relative flex flex-col gap-5 sm:flex-row sm:items-start sm:gap-6">
								<span class="unggul-float flex h-16 w-16 shrink-0 items-center justify-center rounded-2xl bg-gradient-to-br from-teal to-royal text-2xl text-white shadow-lg shadow-teal/30" aria-hidden="true">
									<i class="fa-solid {item.icon}"></i>
								</span>
								<div>
									<h2 class="mt-2 font-heading text-2xl font-extrabold text-balance text-white sm:text-3xl">{item.title}</h2>
									<p class="mt-2 max-w-xl text-sm leading-relaxed text-white/75 sm:text-base">{item.desc}</p>
								</div>
							</div>
						</li>
					{:else}
						<li use:reveal={{ delay: (i % 3) * 80 }} class="group relative flex gap-4 overflow-hidden rounded-3xl border border-mist bg-ice/40 p-6 transition-all duration-200 hover:-translate-y-1 hover:border-royal/40 hover:bg-white hover:shadow-xl hover:shadow-slate-900/10">
							<span class="pointer-events-none absolute top-4 right-5 font-heading text-sm font-extrabold text-slate-300 tabular-nums" aria-hidden="true">
								{String(i + 1).padStart(2, '0')}
							</span>
							<span class="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-white text-lg text-royal shadow-sm ring-1 ring-mist transition-all duration-200 group-hover:bg-royal group-hover:text-white group-hover:ring-royal" aria-hidden="true">
								<i class="fa-solid {item.icon}"></i>
							</span>
							<div class="min-w-0">
								<h2 class="font-heading text-base font-bold text-abyss">{item.title}</h2>
								<p class="mt-1 text-sm leading-relaxed text-slate-600">{item.desc}</p>
							</div>
						</li>
					{/if}
				{/each}
			</ul>

			<!-- Format belajar: panel jalur -->
			<div use:reveal class="mt-10 overflow-hidden rounded-3xl bg-abyss">
				<div class="flex flex-wrap items-end justify-between gap-3 p-6 sm:p-8 sm:pb-6">
					<div>
						<p class="flex items-center gap-2 font-heading text-[11px] font-extrabold tracking-[0.24em] text-teal uppercase">
							<i class="fa-solid fa-shapes text-xs" aria-hidden="true"></i>
							{t(lang, 'about.unggulFormatTitle')}
						</p>
						<h2 class="mt-2 max-w-xl font-heading text-xl font-extrabold text-balance text-white sm:text-2xl">{t(lang, 'about.unggulFormatSub')}</h2>
					</div>
				</div>
				<ol class="grid grid-cols-2 gap-px bg-white/10 sm:grid-cols-3 lg:grid-cols-6">
					{#each fmtItems as format, i (format.label)}
						<li use:reveal={{ delay: i * 50 }} class="group relative bg-abyss p-5 text-center transition-colors duration-200 hover:bg-royal/25 sm:p-6">
							<span class="mx-auto flex h-12 w-12 items-center justify-center rounded-2xl border border-white/15 bg-white/5 text-lg text-teal transition-all duration-200 group-hover:scale-105 group-hover:border-teal/50 group-hover:bg-teal group-hover:text-white" aria-hidden="true">
								<i class="fa-solid {format.icon}"></i>
							</span>
							<p class="mt-3 font-heading text-sm font-bold text-white">{format.label}</p>
							<p class="mt-1 text-[11px] leading-snug text-white/60">{format.desc}</p>
							<span class="pointer-events-none absolute top-5 left-4 font-heading text-[11px] font-extrabold text-white/25 tabular-nums" aria-hidden="true">
								{String(i + 1).padStart(2, '0')}
							</span>
						</li>
					{/each}
				</ol>
			</div>
		</div>
	</section>

	<!-- CTA dua sisi -->
	<section aria-label="Ajakan mulai belajar" class="bg-ice/60">
		<div class="mx-auto max-w-7xl px-4 py-14 sm:px-6 sm:py-20 lg:px-8">
			<div use:reveal class="relative grid overflow-hidden rounded-3xl bg-white shadow-xl shadow-slate-900/5 ring-1 ring-mist lg:grid-cols-[1.4fr_1fr]">
				<div class="relative p-8 sm:p-12">
					<div class="pointer-events-none absolute inset-0" aria-hidden="true">
						<div class="absolute -top-16 -left-16 h-56 w-56 rounded-full bg-ice blur-2xl"></div>
					</div>
					<h2 class="relative font-heading text-2xl font-extrabold tracking-tight text-balance text-abyss sm:text-4xl">
						{t(lang, 'about.unggulCtaTitle')}
					</h2>
					<p class="relative mt-3 max-w-lg text-sm leading-relaxed text-slate-600 sm:text-base">
						{t(lang, 'about.unggulCtaSub')}
					</p>
					<div class="relative mt-7 flex flex-col gap-3 sm:flex-row sm:items-center">
						<a
							href={lp(lang, '/register')}
							class="group inline-flex min-h-[52px] items-center justify-center gap-2 rounded-2xl bg-abyss px-8 font-heading text-sm font-bold text-white shadow-lg shadow-abyss/20 transition-all duration-200 hover:-translate-y-0.5 hover:bg-royal focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-royal"
						>
							{t(lang, 'about.unggulCtaStart')} <i class="fa-solid fa-arrow-right text-xs transition-transform duration-200 group-hover:translate-x-1" aria-hidden="true"></i>
						</a>
						<a
							href={lp(lang, '/pelatihan')}
							class="inline-flex min-h-[52px] items-center justify-center gap-2 rounded-2xl border border-mist bg-white px-8 font-heading text-sm font-bold text-abyss transition-all duration-200 hover:-translate-y-0.5 hover:border-royal/50 hover:text-royal focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-royal"
						>
							{t(lang, 'about.unggulCtaCatalog')}
						</a>
					</div>
				</div>
				<div class="relative hidden items-center justify-center overflow-hidden bg-gradient-to-br from-abyss via-royal to-teal p-10 lg:flex" aria-hidden="true">
					<i class="fa-solid fa-graduation-cap text-[9rem] text-white/15"></i>
					<div class="absolute inset-0 bg-[radial-gradient(rgba(255,255,255,0.12)_1.2px,transparent_1.2px)] bg-[size:20px_20px]"></div>
				</div>
			</div>
		</div>
	</section>

	<!-- Sub-halaman lain: indeks editorial -->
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
			<ol class="mt-6 divide-y divide-mist overflow-hidden rounded-3xl border border-mist">
				{#each siblings as sib, i (sib.id)}
					<li use:reveal={{ delay: i * 70 }}>
						<a
							href={lp(lang, sib.href)}
							class="group flex items-center gap-4 bg-white p-5 transition-colors duration-200 hover:bg-ice/60 focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-royal sm:gap-6 sm:p-6"
						>
							<span class="hidden font-heading text-sm font-extrabold text-slate-300 tabular-nums sm:block" aria-hidden="true">
								{String(i + 1).padStart(2, '0')}
							</span>
							<span class="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-ice text-royal transition-colors duration-200 group-hover:bg-royal group-hover:text-white" aria-hidden="true">
								<i class="fa-solid {sib.icon} text-lg"></i>
							</span>
							<span class="min-w-0 flex-1">
								<span class="block font-heading text-base font-bold text-abyss sm:text-lg">{sib.title}</span>
								<span class="mt-0.5 block truncate text-sm text-slate-500">{sib.desc}</span>
							</span>
							<span class="flex h-11 w-11 shrink-0 items-center justify-center rounded-full border border-mist text-slate-400 transition-all duration-200 group-hover:border-royal group-hover:bg-royal group-hover:text-white" aria-hidden="true">
								<i class="fa-solid fa-arrow-right text-sm"></i>
							</span>
						</a>
					</li>
				{/each}
			</ol>
		</div>
	</section>
</main>

<PublicFooter />
