<script lang="ts">
	import { onMount } from 'svelte';
	import { goto } from '$app/navigation';
	import Breadcrumb from '$lib/components/ui/Breadcrumb.svelte';
	import EmptyState from '$lib/components/ui/EmptyState.svelte';
	import PageHeader from '$lib/components/ui/PageHeader.svelte';
	import PathCatalogCard from '$lib/components/learning-path/PathCatalogCard.svelte';
	import { enrollPath, fetchPaths, type PathSummary } from '$lib/api/learning-paths';
	import { toast } from '$lib/stores/toast.svelte';

	let paths = $state<PathSummary[]>([]);
	let loading = $state(true);
	let loadError = $state('');
	let enrollingId = $state<number | null>(null);

	function formatIDR(n: number): string {
		if (!n) return 'GRATIS';
		return 'Rp' + n.toString().replace(/\B(?=(\d{3})+(?!\d))/g, '.');
	}

	async function load() {
		loading = true;
		loadError = '';
		try {
			const data = await fetchPaths();
			paths = data.paths.filter((p) => p.status === 'published');
		} catch (e) {
			loadError = e instanceof Error ? e.message : 'Gagal memuat katalog Path';
		} finally {
			loading = false;
		}
	}

	onMount(load);

	async function handleEnroll(id: number) {
		enrollingId = id;
		try {
			const out = await enrollPath(id);
			toast.success(out.already ? 'Kamu sudah terdaftar di Path ini.' : 'Berhasil mendaftar Path. Selamat belajar!');
			await goto(`/user/paths/${id}`);
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal mendaftar Path');
		} finally {
			enrollingId = null;
		}
	}
</script>

<div class="page-wrap page-stack">
	<Breadcrumb items={[{ label: 'Learning Path' }]} />
	<PageHeader
		title="Katalog Learning Path"
		description="Ikuti jalur belajar siap kerja: daftar ke Path, bukan beli Course satuan."
		eyebrow="Katalog"
	/>

	{#if loading}
		<div class="grid gap-4 md:grid-cols-2" aria-busy="true" aria-label="Memuat katalog">
			{#each [1, 2, 3, 4] as i (i)}
				<div class="animate-pulse overflow-hidden rounded-2xl border border-slate-200 bg-white">
					<div class="h-36 bg-slate-100"></div>
					<div class="space-y-2 p-4">
						<div class="h-4 w-2/3 rounded bg-slate-100"></div>
						<div class="h-3 w-1/3 rounded bg-slate-100"></div>
					</div>
				</div>
			{/each}
		</div>
	{:else if loadError}
		<div class="rounded-2xl border border-red-200 bg-red-50 p-6 text-center" role="alert">
			<p class="text-sm font-bold text-red-700">Gagal memuat katalog</p>
			<p class="mt-1 text-sm text-red-600">{loadError}</p>
			<button
				type="button"
				onclick={() => void load()}
				class="mt-3 inline-flex min-h-11 items-center gap-2 rounded-xl bg-red-600 px-4 py-2 text-sm font-bold text-white transition-colors hover:bg-red-700 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-red-600"
			>
				<i class="fa-solid fa-rotate-right" aria-hidden="true"></i> Coba lagi
			</button>
		</div>
	{:else if paths.length === 0}
		<div class="rounded-2xl border border-slate-200 bg-white">
			<EmptyState
				icon="fa-route"
				title="Belum ada Learning Path"
				description="Path yang sudah dipublish akan tampil di sini. Cek lagi nanti."
			/>
		</div>
	{:else}
		<div class="grid gap-4 md:grid-cols-2">
			{#each paths as p (p.id)}
				<PathCatalogCard
					title={p.title}
					description={p.description}
					priceLabel={p.priceLabel ?? formatIDR(p.priceNominal ?? 0)}
					isFree={(p.priceNominal ?? 0) <= 0}
					coverUrl={p.coverImage}
					detailHref={`/user/paths/${p.id}`}
					showBuy={(p.priceNominal ?? 0) > 0}
					buyHref={`/user/pembayaran/path/${p.id}`}
					enrolling={enrollingId === p.id}
					onenroll={() => void handleEnroll(p.id)}
				/>
			{/each}
		</div>
	{/if}
</div>
