<script lang="ts">
	import { onMount } from 'svelte';
	import PageHeader from '$lib/components/ui/PageHeader.svelte';
	import StatCard from '$lib/components/ui/StatCard.svelte';
	import EmptyState from '$lib/components/ui/EmptyState.svelte';
	import WarningModal from '$lib/components/WarningModal.svelte';
	import {
		archivePath,
		unarchivePath,
		deletePath,
		createPath,
		fetchPaths,
		publishPath,
		type PathSummary
	} from '$lib/api/learning-paths';
	import { toast } from '$lib/stores/toast.svelte';
	import { uploadFile } from '$lib/api/uploads';

	type StatusFilter = 'all' | 'draft' | 'published' | 'archived';

	let paths = $state<PathSummary[]>([]);
	let loading = $state(true);
	let loadError = $state('');
	let query = $state('');
	let statusFilter = $state<StatusFilter>('all');
	let showCreate = $state(false);
	let title = $state('');

	/** Berkas sampul baru (diunggah saat simpan, kind=cover). */
	let coverFile = $state<File | null>(null);
	/** Pratinjau dataURL sampul baru; kosong = belum pilih. */
	let coverPreview = $state('');
	let description = $state('');
	let price = $state('0');
	/** Model struktur tunggal: Graf (legacy) — pilihan Tahap dihapus. */
	const builderMode = 'legacy' as const;
	let fieldErrors = $state<{ title?: string; price?: string }>({});
	let creating = $state(false);
	let actingId = $state<number | null>(null);
	let archiveTarget = $state<PathSummary | null>(null);
	let showArchive = $state(false);
	let archiving = $state(false);
	let unarchiveTarget = $state<PathSummary | null>(null);
	let showUnarchive = $state(false);
	let unarchiving = $state(false);
	let deleteTarget = $state<PathSummary | null>(null);
	let showDelete = $state(false);
	let deleting = $state(false);

	const counts = $derived({
		total: paths.length,
		draft: paths.filter((p) => p.status === 'draft').length,
		published: paths.filter((p) => p.status === 'published').length,
		archived: paths.filter((p) => p.status === 'archived').length
	});

	const filtered = $derived(
		paths.filter((p) => {
			if (statusFilter !== 'all' && p.status !== statusFilter) return false;
			const q = query.trim().toLowerCase();
			if (!q) return true;
			return p.title.toLowerCase().includes(q) || p.slug.toLowerCase().includes(q);
		})
	);

	function statusMeta(status: string): { label: string; classes: string } {
		if (status === 'published')
			return { label: 'Published', classes: 'border-emerald-200 bg-emerald-50 text-emerald-700' };
		if (status === 'archived')
			return { label: 'Arsip', classes: 'border-slate-200 bg-slate-100 text-slate-600' };
		return { label: 'Draft', classes: 'border-amber-200 bg-amber-50 text-amber-700' };
	}

	async function load() {
		loading = true;
		loadError = '';
		try {
			const data = await fetchPaths();
			paths = data.paths;
		} catch (e) {
			loadError = e instanceof Error ? e.message : 'Gagal memuat Learning Path';
		} finally {
			loading = false;
		}
	}

	onMount(load);

	function openCreateModal() {
		title = '';
		coverFile = null;
		coverPreview = '';
		description = '';
		price = '0';
		fieldErrors = {};
		showCreate = true;
	}

	function handleCoverFile(e: Event) {
		const input = e.currentTarget as HTMLInputElement;
		const file = input.files?.[0] ?? null;
		coverFile = null;
		coverPreview = '';
		if (!file) return;
		if (!file.type.startsWith('image/')) {
			toast.error('Sampul harus berupa gambar (JPG/PNG/WebP).');
			input.value = '';
			return;
		}
		if (file.size > 4 * 1024 * 1024) {
			toast.error('Ukuran gambar maksimal 4 MB.');
			input.value = '';
			return;
		}
		coverFile = file;
		const reader = new FileReader();
		reader.onload = () => {
			coverPreview = String(reader.result ?? '');
		};
		reader.readAsDataURL(file);
	}

	/** Slug dibuat otomatis dari judul (huruf kecil, spasi/simbol jadi strip). */
	function slugifyTitle(v: string): string {
		const base =
			v
				.trim()
				.toLowerCase()
				.replace(/[^a-z0-9]+/g, '-')
				.replace(/^-+|-+$/g, '')
				.slice(0, 60) || 'path';
		const taken = new Set(paths.map((p) => p.slug));
		if (!taken.has(base) && base.length >= 3) return base;
		let slug = `${base}-${Date.now().toString(36).slice(-4)}`;
		let n = 2;
		while (taken.has(slug)) slug = `${base}-${Date.now().toString(36).slice(-4)}-${n++}`;
		return slug;
	}

	function validateCreate(): boolean {
		const errors: { title?: string; price?: string } = {};
		if (title.trim().length < 10)
			errors.title = 'Judul minimal 10 karakter agar deskriptif di katalog.';
		const priceNum = price.trim() === '' ? 0 : Number(price);
		if (!Number.isInteger(priceNum) || priceNum < 0 || priceNum > 100000000)
			errors.price = 'Harga paket harus bilangan bulat ≥ 0 (0 = gratis).';
		fieldErrors = errors;
		return Object.keys(errors).length === 0;
	}

	async function handleCreate() {
		if (!validateCreate()) return;
		creating = true;
		try {
			let coverUrl = '';
			if (coverFile) {
				const uploaded = await uploadFile(coverFile, 'cover');
				coverUrl = uploaded.url;
			}
			const priceNum = price.trim() === '' ? 0 : Number(price);
			await createPath({
				slug: slugifyTitle(title),
				title: title.trim(),
				description: description.trim() || undefined,
				coverImage: coverUrl || undefined,
				priceNominal: priceNum,
				builderMode
			});
			toast.success('Learning Path draft dibuat. Tambahkan Course di halaman detail.');
			title = '';
			coverFile = null;
			coverPreview = '';
			price = '0';
			description = '';
			fieldErrors = {};
			showCreate = false;
			await load();
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal membuat Path');
		} finally {
			creating = false;
		}
	}

	async function handlePublish(p: PathSummary) {
		actingId = p.id;
		try {
			await publishPath(p.id);
			toast.success(`Path "${p.title}" dipublikasikan. Peserta kini bisa mendaftar.`);
			await load();
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal publish. Periksa kelengkapan graph.');
		} finally {
			actingId = null;
		}
	}

	async function confirmUnarchive() {
		if (!unarchiveTarget) return;
		unarchiving = true;
		try {
			await unarchivePath(unarchiveTarget.id);
			toast.success(`Path "${unarchiveTarget.title}" dipulihkan ke draft. Publish ulang agar tampil di katalog.`);
			unarchiveTarget = null;
			showUnarchive = false;
			await load();
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal memulihkan Path');
		} finally {
			unarchiving = false;
		}
	}

	async function confirmDelete() {
		if (!deleteTarget) return;
		deleting = true;
		try {
			await deletePath(deleteTarget.id);
			toast.success(`Path "${deleteTarget.title}" dihapus permanen.`);
			deleteTarget = null;
			showDelete = false;
			await load();
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal menghapus Path');
		} finally {
			deleting = false;
		}
	}

	async function confirmArchive() {
		if (!archiveTarget) return;
		archiving = true;
		try {
			await archivePath(archiveTarget.id);
			toast.success(`Path "${archiveTarget.title}" diarsipkan.`);
			archiveTarget = null;
			showArchive = false;
			await load();
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal mengarsipkan');
		} finally {
			archiving = false;
		}
	}

	const filterChips: Array<{ value: StatusFilter; label: string }> = [
		{ value: 'all', label: 'Semua' },
		{ value: 'draft', label: 'Draft' },
		{ value: 'published', label: 'Published' },
		{ value: 'archived', label: 'Arsip' }
	];
</script>

<div class="page-wrap page-stack">
<PageHeader
	title="Learning Path"
	description="Jalur belajar bercabang (DAG). Course dipakai ulang sebagai referensi; publish langsung tanpa approval."
	eyebrow="Katalog"
>
	{#snippet actions()}
		<button
			type="button"
			onclick={openCreateModal}
			class="inline-flex min-h-11 items-center gap-2 rounded-xl bg-blue-600 px-4 py-2 text-sm font-bold text-white transition-colors hover:bg-blue-700 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
		>
			<i class="fa-solid fa-plus" aria-hidden="true"></i>
			Buat Path
		</button>
	{/snippet}
</PageHeader>

{#if loading}
	<div class="grid gap-3 sm:grid-cols-2 lg:grid-cols-4" aria-busy="true" aria-label="Memuat Learning Path">
		{#each [1, 2, 3, 4] as i (i)}
			<div class="animate-pulse rounded-2xl border border-slate-200 bg-white p-4">
				<div class="h-4 w-24 rounded bg-slate-100"></div>
				<div class="mt-2 h-6 w-16 rounded bg-slate-100"></div>
			</div>
		{/each}
	</div>
	<div class="mt-4 animate-pulse rounded-2xl border border-slate-200 bg-white p-6" aria-hidden="true">
		<div class="h-5 w-48 rounded bg-slate-100"></div>
		<div class="mt-3 space-y-2">
			<div class="h-4 rounded bg-slate-100"></div>
			<div class="h-4 rounded bg-slate-100"></div>
		</div>
	</div>
{:else if loadError}
	<div class="rounded-2xl border border-red-200 bg-red-50 p-6 text-center" role="alert">
		<p class="text-sm font-bold text-red-700">
			<i class="fa-solid fa-circle-exclamation mr-1" aria-hidden="true"></i> Gagal memuat data
		</p>
		<p class="mt-1 text-sm text-red-600">{loadError}</p>
		<button
			type="button"
			onclick={load}
			class="mt-3 inline-flex min-h-11 items-center gap-2 rounded-xl bg-red-600 px-4 py-2 text-sm font-bold text-white hover:bg-red-700 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-red-600"
		>
			<i class="fa-solid fa-rotate-right" aria-hidden="true"></i> Coba lagi
		</button>
	</div>
{:else}
	<div class="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
		<StatCard label="Total Path" value={String(counts.total)} sub="Draft + published + arsip" icon="fa-route" tone="blue" />
		<StatCard label="Published" value={String(counts.published)} sub="Tampil di katalog peserta" icon="fa-paper-plane" tone="emerald" />
		<StatCard label="Draft" value={String(counts.draft)} sub="Belum bisa didaftar" icon="fa-pen-to-square" tone="amber" />
		<StatCard label="Arsip" value={String(counts.archived)} sub="Tidak tampil, riwayat utuh" icon="fa-box-archive" tone="violet" />
	</div>

	<div class="flex flex-col gap-2 sm:flex-row sm:items-center">
		<div class="relative flex-1">
			<i class="fa-solid fa-magnifying-glass pointer-events-none absolute top-1/2 left-3 -translate-y-1/2 text-xs text-slate-400" aria-hidden="true"></i>
			<label for="lp-search" class="sr-only">Cari Learning Path</label>
			<input
				id="lp-search"
				type="search"
				class="w-full rounded-xl border border-slate-200 bg-white py-2.5 pr-3 pl-9 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600"
				placeholder="Cari judul atau slug…"
				bind:value={query}
			/>
		</div>
		<div class="flex flex-wrap gap-1.5" role="group" aria-label="Filter status">
			{#each filterChips as c (c.value)}
				<button
					type="button"
					onclick={() => (statusFilter = c.value)}
					aria-pressed={statusFilter === c.value}
					class={`min-h-11 rounded-full border px-3.5 text-xs font-bold transition-colors focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600 ${
						statusFilter === c.value
							? 'border-blue-600 bg-blue-600 text-white'
							: 'border-slate-200 bg-white text-slate-600 hover:border-slate-300'
					}`}
				>
					{c.label}
				</button>
			{/each}
		</div>
	</div>

	{#if filtered.length === 0}
		<div class="rounded-2xl border border-slate-200 bg-white">
			<EmptyState
				icon="fa-route"
				title={paths.length === 0 ? 'Belum ada Learning Path' : 'Tidak ada hasil'}
				description={paths.length === 0
					? 'Buat draft pertama lewat tombol "Buat Path", lalu susun Course dan cabangnya.'
					: 'Ubah kata kunci atau filter status.'}
			/>
		</div>
	{:else}
		<div>
		<div class="overflow-x-auto rounded-2xl border border-slate-200 bg-white">
			<table class="w-full min-w-[640px] text-left text-sm">
				<thead>
					<tr class="border-b border-slate-200 bg-slate-50 text-xs text-slate-500">
						<th scope="col" class="px-4 py-3 font-bold">Path</th>
						<th scope="col" class="px-4 py-3 font-bold">Status</th>
						<th scope="col" class="px-4 py-3 font-bold">Dipublish</th>
						<th scope="col" class="px-4 py-3 text-right font-bold">Aksi</th>
					</tr>
				</thead>
				<tbody>
					{#each filtered as p (p.id)}
						{@const meta = statusMeta(p.status)}
						<tr class="border-t border-slate-100 transition-colors first:border-t-0 hover:bg-slate-50/60">
							<td class="px-4 py-3">
								<a
									href={`/admin/learning-paths/${p.id}`}
									class="font-bold text-blue-700 hover:text-blue-800 focus-visible:outline-2 focus-visible:outline-blue-600"
								>
									{p.title}
								</a>
								<p class="mt-0.5 font-mono text-xs text-slate-400">/{p.slug} · v{p.version}</p>
							</td>
							<td class="px-4 py-3">
								<span
									class={`inline-flex items-center gap-1 rounded-full border px-2.5 py-0.5 text-xs font-semibold ${meta.classes}`}
								>
									{meta.label}
								</span>
							</td>
							<td class="px-4 py-3 text-xs whitespace-nowrap text-slate-500">
								{p.publishedAt
									? new Date(p.publishedAt).toLocaleDateString('id-ID', {
											day: 'numeric',
											month: 'short',
											year: 'numeric'
										})
									: '—'}
							</td>
							<td class="px-4 py-3">
								<div class="flex justify-end gap-1.5">
									<a
										href={`/admin/learning-paths/${p.id}`}
										class="inline-flex min-h-11 items-center gap-1.5 rounded-xl border border-slate-200 px-3 text-xs font-bold text-slate-700 transition-colors hover:border-slate-300 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
									>
										<i class="fa-solid fa-pen-to-square" aria-hidden="true"></i> Kelola
									</a>
									{#if p.status === 'draft'}
										<button
											type="button"
											disabled={actingId === p.id}
											onclick={() => void handlePublish(p)}
											class="inline-flex min-h-11 items-center gap-1.5 rounded-xl bg-emerald-600 px-3 text-xs font-bold text-white transition-colors hover:bg-emerald-700 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-emerald-600"
										>
											{#if actingId === p.id}
												<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i>
											{:else}
												<i class="fa-solid fa-paper-plane" aria-hidden="true"></i>
											{/if}
											Publish
										</button>
									{:else if p.status === 'published'}
										<button
											type="button"
											onclick={() => {
												archiveTarget = p;
												showArchive = true;
											}}
											class="inline-flex min-h-11 items-center gap-1.5 rounded-xl border border-slate-200 px-3 text-xs font-bold text-slate-600 transition-colors hover:border-slate-300 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
										>
											<i class="fa-solid fa-box-archive" aria-hidden="true"></i> Arsipkan
										</button>
									{:else if p.status === 'archived'}
										<button
											type="button"
											onclick={() => {
												unarchiveTarget = p;
												showUnarchive = true;
											}}
											title="Kembalikan ke draft, lalu publish ulang setelah validasi lolos"
											class="inline-flex min-h-11 items-center gap-1.5 rounded-xl border border-slate-200 px-3 text-xs font-bold text-slate-600 transition-colors hover:border-slate-300 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
										>
											<i class="fa-solid fa-box-open" aria-hidden="true"></i> Pulihkan
										</button>
									{/if}
									{#if p.status !== 'published'}
										<button
											type="button"
											disabled={deleting}
											onclick={() => { deleteTarget = p; showDelete = true; }}
											title="Hapus permanen (draft/arsip tanpa peserta terdaftar)"
											class="inline-flex min-h-11 items-center gap-1.5 rounded-xl border border-red-200 px-3 text-xs font-bold text-red-600 transition-colors hover:border-red-300 hover:bg-red-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-red-600 disabled:opacity-50"
										>
											<i class="fa-solid fa-trash-can" aria-hidden="true"></i> Hapus
										</button>
									{/if}
								</div>
							</td>
						</tr>
					{/each}
				</tbody>
			</table>
		</div>
		<p class="mt-2 text-xs text-slate-400">
			Menampilkan {filtered.length} dari {paths.length} Path. Publish memvalidasi graph di server (cycle,
			node awal, Course published).
		</p>
		</div>
	{/if}
{/if}

</div>

{#if showCreate}
	<div class="fixed inset-0 z-50 flex items-center justify-center overflow-y-auto bg-slate-900/50 p-4" role="dialog" aria-modal="true" aria-labelledby="create-path-title">
		<div class="my-auto max-h-[90vh] w-full max-w-lg overflow-y-auto rounded-2xl bg-white p-5 shadow-2xl sm:p-6">
			<div class="flex items-start justify-between gap-2">
				<div>
					<h2 id="create-path-title" class="text-base font-bold text-slate-900">Buat Path draft baru</h2>
					<p class="mt-0.5 text-xs text-slate-500">
						Course, cabang, dan titik gabung diatur setelah draft dibuat, di halaman detail.
					</p>
				</div>
				<button
					type="button"
					onclick={() => (showCreate = false)}
					aria-label="Tutup dialog buat Path"
					class="flex min-h-11 min-w-11 shrink-0 items-center justify-center rounded-xl p-2 text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700 focus-visible:outline-2 focus-visible:outline-blue-600"
				>
					<i class="fa-solid fa-xmark text-lg" aria-hidden="true"></i>
				</button>
			</div>
			<form
				class="mt-4 space-y-3"
				onsubmit={(e) => {
					e.preventDefault();
					void handleCreate();
				}}
				aria-label="Form buat Learning Path"
			>
				<div>
					<label for="lp-title" class="mb-1 block text-xs font-bold text-slate-700">Judul</label>
					<input
						id="lp-title"
						class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600"
						placeholder="Minimal 10 karakter"
						bind:value={title}
						aria-invalid={fieldErrors.title ? 'true' : undefined}
						aria-describedby={fieldErrors.title ? 'lp-title-err' : undefined}
					/>
					{#if fieldErrors.title}
						<p id="lp-title-err" class="mt-1 text-xs font-medium text-red-600" role="alert">{fieldErrors.title}</p>
					{/if}
				</div>
				<div>
					<span id="lp-cover-label" class="mb-1 block text-xs font-bold text-slate-700">
						Sampul <span class="font-normal text-slate-400">(opsional)</span>
					</span>
					{#if coverPreview}
						<img
							src={coverPreview}
							alt="Pratinjau sampul"
							class="mb-2 h-24 w-full rounded-xl border border-slate-200 object-cover"
						/>
					{/if}
					<input
						id="lp-cover-file"
						type="file"
						accept="image/*"
						onchange={handleCoverFile}
						aria-labelledby="lp-cover-label"
						class="w-full cursor-pointer rounded-xl border border-dashed border-slate-300 bg-slate-50 px-3 py-2.5 text-xs text-slate-600 file:mr-3 file:rounded-lg file:border-0 file:bg-blue-600 file:px-3 file:py-1.5 file:text-xs file:font-bold file:text-white hover:file:bg-blue-700 focus-visible:outline-2 focus-visible:outline-blue-600"
					/>
					<p class="mt-1 text-[11px] text-slate-400">
						Kirim foto langsung (JPG/PNG/WebP, maks 4 MB).
					</p>
				</div>
				<div>
					<label for="lp-desc" class="mb-1 block text-xs font-bold text-slate-700">
						Deskripsi <span class="font-normal text-slate-400">(opsional)</span>
					</label>
					<textarea
						id="lp-desc"
						rows="5"
						class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600"
						placeholder="Ceritakan isi dan tujuan Path ini dalam beberapa kalimat — tampil di katalog."
						bind:value={description}
					></textarea>
					<p class="mt-1 text-[11px] text-slate-400">{description.trim().length} karakter — boleh panjang, tampil di katalog.</p>
				</div>
				<div>
					<label for="lp-price" class="mb-1 block text-xs font-bold text-slate-700">Harga paket (Rp)</label>
					<input
						id="lp-price"
						type="number"
						min="0"
						max="100000000"
						step="1"
						class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600"
						placeholder="cth. 0"
						bind:value={price}
						aria-invalid={fieldErrors.price ? 'true' : undefined}
						aria-describedby={fieldErrors.price ? 'lp-price-err' : undefined}
					/>
					{#if fieldErrors.price}
						<p id="lp-price-err" class="mt-1 text-xs font-medium text-red-600" role="alert">{fieldErrors.price}</p>
					{:else}
						<p class="mt-1 text-[11px] text-slate-400">0 = gratis, peserta cukup mendaftar.</p>
					{/if}
				</div>
				<div>
					<span class="mb-1 block text-xs font-bold text-slate-700">Model struktur</span>
					<p class="rounded-xl bg-slate-50 border border-slate-200 px-3.5 py-2.5 text-sm font-semibold text-slate-700">Graf (node + relasi)</p>
					<p class="mt-1 text-[11px] text-slate-400">Satu-satunya model aktif — bisa langsung publish setelah struktur lengkap.</p>
				</div>
				<div class="flex gap-2">
					<button
						type="button"
						onclick={() => (showCreate = false)}
						class="min-h-11 flex-1 rounded-xl border border-slate-200 px-4 py-2.5 text-xs font-bold text-slate-600 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-slate-500"
					>
						Batal
					</button>
					<button
						type="submit"
						disabled={creating}
						class="min-h-11 flex-1 rounded-xl bg-slate-900 px-4 py-2.5 text-xs font-bold text-white transition-colors hover:bg-slate-700 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-blue-600"
					>
						{#if creating}
							<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Menyimpan…
						{:else}
							<i class="fa-solid fa-plus" aria-hidden="true"></i> Buat draft
						{/if}
					</button>
				</div>
			</form>
		</div>
	</div>
{/if}

<WarningModal
	bind:open={showArchive}
	type="warning"
	title="Arsipkan Path?"
	message={archiveTarget
		? `"${archiveTarget.title}" tidak tampil di katalog, tapi progres dan sertifikat peserta tetap utuh.`
		: ''}
	confirmText="Ya, arsipkan"
	loading={archiving}
	onconfirm={() => void confirmArchive()}
	oncancel={() => {
		archiveTarget = null;
		showArchive = false;
	}}
/>

<WarningModal
	bind:open={showUnarchive}
	type="warning"
	title="Pulihkan Path dari Arsip?"
	message={unarchiveTarget
		? `"${unarchiveTarget.title}" kembali menjadi draft dan tidak tampil di katalog peserta sampai diterbitkan ulang. Perubahan struktur setelah ini berlaku juga untuk peserta yang sudah terdaftar.`
		: ''}
	confirmText="Ya, pulihkan ke draft"
	loading={unarchiving}
	onconfirm={() => void confirmUnarchive()}
	oncancel={() => {
		unarchiveTarget = null;
		showUnarchive = false;
	}}
/>

<WarningModal
	bind:open={showDelete}
	type="danger"
	title="Hapus Path permanen?"
	message={deleteTarget
		? `Path "${deleteTarget.title}" beserta struktur node dan grupnya dihapus permanen dan tidak bisa dikembalikan. Path yang masih punya peserta terdaftar akan ditolak server.`
		: ''}
	confirmText="Ya, hapus permanen"
	loading={deleting}
	onconfirm={() => void confirmDelete()}
	oncancel={() => {
		deleteTarget = null;
		showDelete = false;
	}}
/>
