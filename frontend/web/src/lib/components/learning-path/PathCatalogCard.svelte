<!-- Kartu satu Learning Path di katalog peserta. -->
<script lang="ts">
	import { buildSrcSet } from '$lib/api/responsive';

	interface Props {
		title: string;
		description: string | null;
		priceLabel: string;
		isFree: boolean;
		coverUrl: string | null;
		detailHref: string;
		showBuy: boolean;
		buyHref: string;
		enrolling: boolean;
		onenroll: () => void;
	}

	let {
		title,
		description,
		priceLabel,
		isFree,
		coverUrl,
		detailHref,
		showBuy,
		buyHref,
		enrolling,
		onenroll
	}: Props = $props();
</script>

<article
	class="flex flex-col overflow-hidden rounded-2xl border border-slate-200 bg-white transition-shadow hover:shadow-md"
	aria-label={title}
>
	{#if coverUrl}
		<img
			src={coverUrl}
			srcset={buildSrcSet(coverUrl) ?? undefined}
			sizes="(min-width:1280px) 33vw, (min-width:768px) 50vw, 100vw"
			alt=""
			loading="lazy"
			decoding="async"
			class="h-36 w-full object-cover"
		/>
	{:else}
		<div
			class="flex h-36 w-full items-center justify-center bg-gradient-to-br from-blue-600 via-blue-700 to-slate-900"
			aria-hidden="true"
		>
			<i class="fa-solid fa-route text-3xl text-white/90"></i>
		</div>
	{/if}
	<div class="flex flex-1 flex-col p-4">
		<div class="flex items-start justify-between gap-2">
			<h2 class="min-w-0 flex-1 truncate text-sm font-bold text-slate-900">{title}</h2>
			<span
				class={`shrink-0 rounded-full px-2 py-0.5 text-xs font-bold ${isFree ? 'bg-emerald-50 text-emerald-700' : 'bg-amber-50 text-amber-700'}`}
			>
				{priceLabel}
			</span>
		</div>
		{#if description}
			<p class="mt-1 line-clamp-2 text-xs text-slate-500">{description}</p>
		{/if}
		<div class="mt-3 flex flex-wrap gap-2 pt-1">
			<a
				href={detailHref}
				class="inline-flex min-h-11 items-center gap-1.5 rounded-xl border border-slate-200 px-3.5 py-2 text-xs font-bold text-slate-700 transition-colors hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-blue-600"
			>
				<i class="fa-solid fa-eye" aria-hidden="true"></i> Lihat alur
			</a>
			<button
				type="button"
				disabled={enrolling}
				onclick={onenroll}
				class="inline-flex min-h-11 items-center gap-1.5 rounded-xl bg-slate-900 px-3.5 py-2 text-xs font-bold text-white transition-colors hover:bg-slate-700 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-900"
			>
				{#if enrolling}
					<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Mendaftar…
				{:else}
					<i class="fa-solid fa-user-plus" aria-hidden="true"></i> Daftar Path
				{/if}
			</button>
			{#if showBuy}
				<a
					href={buyHref}
					class="inline-flex min-h-11 items-center gap-1.5 rounded-xl border border-emerald-600 px-3.5 py-2 text-xs font-bold text-emerald-700 transition-colors hover:bg-emerald-50 focus-visible:outline-2 focus-visible:outline-emerald-600"
				>
					<i class="fa-solid fa-tag" aria-hidden="true"></i> Beli paket
				</a>
			{/if}
		</div>
	</div>
</article>
