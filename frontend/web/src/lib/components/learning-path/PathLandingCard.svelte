<!-- Kartu Learning Path di landing publik: cover, harga, daftar cabang + kursusnya. -->
<script module lang="ts">
	export interface LandingCardGroup {
		title: string;
		courses: string[];
	}
</script>

<script lang="ts">
	interface Props {
		title: string;
		description: string | null;
		coverImage: string | null;
		coverFallback: string;
		priceLabel: string;
		isFree: boolean;
		freeBadge: string;
		groups: LandingCardGroup[];
		flatCourses: string[];
		metaText: string;
		moreText: string;
		ctaText: string;
		detailHref: string;
		maxCourses?: number;
	}

	let {
		title,
		description,
		coverImage,
		coverFallback,
		priceLabel,
		isFree,
		freeBadge,
		groups,
		flatCourses,
		metaText,
		moreText,
		ctaText,
		detailHref,
		maxCourses = 4
	}: Props = $props();
</script>

<article
	class="group relative flex flex-col overflow-hidden rounded-2xl border border-mist bg-white transition-all duration-200 hover:-translate-y-1 hover:border-violet-300 hover:shadow-xl hover:shadow-violet-900/10"
>
	<div class="h-1.5 bg-gradient-to-r from-violet-600 via-teal-500 to-blue-600" aria-hidden="true"></div>
	<div class="relative overflow-hidden" aria-hidden="true">
		<img
			src={coverImage || coverFallback}
			alt=""
			class="h-44 w-full object-cover transition duration-500 group-hover:scale-[1.03]"
			loading="lazy"
			decoding="async"
		/>
		<span
			class={`absolute top-3 left-3 rounded-md px-3 py-1 font-heading text-xs font-bold text-white uppercase ${isFree ? 'bg-teal-600' : 'bg-abyss'}`}
		>
			{isFree ? freeBadge : priceLabel}
		</span>
	</div>
	<div class="flex flex-1 flex-col p-5">
		<h3 class="font-heading text-base leading-snug font-bold text-abyss">
			<a
				href={detailHref}
				class="rounded transition-colors duration-200 group-hover:text-royal focus-visible:outline-2 focus-visible:outline-royal after:absolute after:inset-0"
			>
				{title}
			</a>
		</h3>
		{#if description}
			<p class="mt-1 line-clamp-2 text-xs leading-relaxed text-slate-600">{description}</p>
		{/if}
		<p class="mt-2 text-[11px] font-bold tracking-wide text-slate-500 uppercase">{metaText}</p>

		{#if groups.length > 0}
			<ul class="mt-3 space-y-2">
				{#each groups as g (g.title)}
					<li class="rounded-xl border border-violet-200 bg-violet-50/70 p-2.5">
						<p class="flex items-center gap-1.5 text-xs font-bold text-slate-800">
							<i class="fa-solid fa-code-branch text-[11px] text-violet-500" aria-hidden="true"></i>
							<span class="truncate">{g.title}</span>
						</p>
						{#if g.courses.length > 0}
							<ul class="mt-1.5 space-y-1">
								{#each g.courses.slice(0, maxCourses) as c (c)}
									<li class="flex items-center gap-1.5 truncate text-xs text-slate-600">
										<i class="fa-solid fa-circle text-[6px] text-violet-300" aria-hidden="true"></i>
										<span class="truncate">{c}</span>
									</li>
								{/each}
							</ul>
							{#if g.courses.length > maxCourses}
								<p class="mt-1 text-[11px] font-semibold text-violet-600">
									+{g.courses.length - maxCourses} {moreText}
								</p>
							{/if}
						{/if}
					</li>
				{/each}
			</ul>
		{:else if flatCourses.length > 0}
			<ul class="mt-3 space-y-1">
				{#each flatCourses.slice(0, maxCourses) as c (c)}
					<li class="flex items-center gap-1.5 truncate text-xs text-slate-600">
						<i class="fa-solid fa-circle text-[6px] text-teal" aria-hidden="true"></i>
						<span class="truncate">{c}</span>
					</li>
				{/each}
			</ul>
			{#if flatCourses.length > maxCourses}
				<p class="mt-1 text-[11px] font-semibold text-slate-500">
					+{flatCourses.length - maxCourses} {moreText}
				</p>
			{/if}
		{/if}

		<div class="mt-4 flex items-center justify-between border-t border-mist pt-4">
			<span class="font-heading text-sm font-extrabold text-teal">{priceLabel}</span>
			<span class="inline-flex items-center gap-1.5 text-xs font-bold text-royal">
				{ctaText} <i class="fa-solid fa-arrow-right text-[11px]" aria-hidden="true"></i>
			</span>
		</div>
	</div>
</article>
