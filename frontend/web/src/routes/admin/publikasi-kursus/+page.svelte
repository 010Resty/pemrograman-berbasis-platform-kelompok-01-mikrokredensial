<script lang="ts">
	import { onMount } from 'svelte';
	import PageHeader from '$lib/components/ui/PageHeader.svelte';
	import WarningModal from '$lib/components/WarningModal.svelte';
	import PublishCoursePreview from '$lib/components/admin/PublishCoursePreview.svelte';
	import {
		approvePublishRequest,
		fetchAdminPublishRequests,
		rejectPublishRequest,
		type PublishRequest
	} from '$lib/api/publish-requests';
	import { toast } from '$lib/stores/toast.svelte';

	/**
	 * Antrean pengajuan penerbitan kursus (admin-only).
	 * Instruktur meminta dari portalnya; setujui = kursus langsung terbit,
	 * tolak = wajib alasan, kursus tetap draft dan boleh diajukan ulang.
	 */

	type Filter = 'pending' | 'approved' | 'rejected' | 'all';

	let items = $state<PublishRequest[]>([]);
	let loading = $state(true);
	let loadError = $state('');
	let filter = $state<Filter>('pending');
	let pendingApprove = $state<number | null>(null);
	let approveOpen = $state(false);
	let approveBusy = $state(false);
	let pendingReject = $state<number | null>(null);
	let rejectOpen = $state(false);
	let rejectBusy = $state(false);
	let rejectNote = $state('');
	let rejectError = $state('');
	/** Pratinjau isi kursus yang sedang terbuka (id pengajuan; null = semua tertutup). */
	let expandedPreviewId = $state<number | null>(null);

	const filters: { value: Filter; label: string }[] = [
		{ value: 'pending', label: 'Menunggu' },
		{ value: 'approved', label: 'Disetujui' },
		{ value: 'rejected', label: 'Ditolak' },
		{ value: 'all', label: 'Semua' }
	];

	const pendingCount = $derived(items.filter((r) => r.status === 'pending').length);

	function statusBadge(status: PublishRequest['status']): string {
		if (status === 'approved') return 'bg-emerald-100 text-emerald-700';
		if (status === 'rejected') return 'bg-red-100 text-red-700';
		return 'bg-amber-100 text-amber-800';
	}

	function statusLabel(status: PublishRequest['status']): string {
		if (status === 'approved') return 'Disetujui — terbit';
		if (status === 'rejected') return 'Ditolak';
		return 'Menunggu keputusan';
	}

	function formatDate(raw: string | null): string {
		if (!raw) return '—';
		const t = Date.parse(raw);
		if (Number.isNaN(t)) return '—';
		return new Date(t).toLocaleDateString('id-ID', {
			day: 'numeric',
			month: 'short',
			year: 'numeric',
			hour: '2-digit',
			minute: '2-digit'
		});
	}

	async function load(): Promise<void> {
		loading = true;
		loadError = '';
		try {
			items = await fetchAdminPublishRequests(filter === 'all' ? undefined : filter);
		} catch (e) {
			items = [];
			loadError = e instanceof Error ? e.message : 'Gagal memuat pengajuan.';
		} finally {
			loading = false;
		}
	}

	onMount(load);

	function togglePreview(id: number): void {
		expandedPreviewId = expandedPreviewId === id ? null : id;
	}

	function askApprove(id: number): void {
		pendingApprove = id;
		approveOpen = true;
	}

	async function confirmApprove(): Promise<void> {
		if (pendingApprove === null || approveBusy) return;
		const id = pendingApprove;
		approveBusy = true;
		try {
			await approvePublishRequest(id);
			toast.success(`Pengajuan #${id} disetujui, kursus diterbitkan.`);
			pendingApprove = null;
			approveOpen = false;
			window.dispatchEvent(new CustomEvent('admin:notif-refresh'));
			await load();
		} catch (e) {
			pendingApprove = null;
			approveOpen = false;
			toast.error(e instanceof Error ? e.message : 'Gagal menyetujui pengajuan.');
		} finally {
			approveBusy = false;
		}
	}

	function askReject(id: number): void {
		pendingReject = id;
		rejectNote = '';
		rejectError = '';
		rejectOpen = true;
	}

	async function confirmReject(): Promise<void> {
		if (pendingReject === null || rejectBusy) return;
		if (rejectNote.trim().length < 3) {
			rejectError = 'Alasan penolakan wajib diisi (minimal 3 karakter) agar instruktur tahu yang harus diperbaiki.';
			return;
		}
		const id = pendingReject;
		rejectBusy = true;
		try {
			await rejectPublishRequest(id, rejectNote.trim());
			toast.success(`Pengajuan #${id} ditolak.`);
			pendingReject = null;
			rejectOpen = false;
			window.dispatchEvent(new CustomEvent('admin:notif-refresh'));
			await load();
		} catch (e) {
			pendingReject = null;
			rejectOpen = false;
			toast.error(e instanceof Error ? e.message : 'Gagal menolak pengajuan.');
		} finally {
			rejectBusy = false;
		}
	}
</script>

<div class="page-wrap page-stack">
	<PageHeader
		eyebrow="Katalog · Publikasi Kursus"
		title="Pengajuan Penerbitan"
		description="Instruktur meminta kursus draft-nya diterbitkan. Buka pratinjau untuk memeriksa modul sampai materi tanpa kunci, lalu setujui agar kursus langsung terbit atau tolak beserta alasan."
	/>

	<div class="flex flex-wrap items-center gap-2" role="group" aria-label="Filter status pengajuan">
		{#each filters as f (f.value)}
			<button
				type="button"
				onclick={() => {
					filter = f.value;
					void load();
				}}
				aria-pressed={filter === f.value}
				class={`inline-flex items-center min-h-11 rounded-xl px-4 py-2 text-xs font-bold transition-colors focus-visible:outline-2 focus-visible:outline-blue-600 ${
					filter === f.value
						? 'bg-slate-900 text-white'
						: 'border border-slate-200 bg-white text-slate-600 hover:bg-slate-50'
				}`}
			>
				{f.label}
				{#if f.value === 'pending' && pendingCount > 0}
					<span class="ml-1 rounded-full bg-amber-400 px-1.5 text-[10px] font-extrabold text-slate-900">{pendingCount}</span>
				{/if}
			</button>
		{/each}
	</div>

	{#if loading}
		<div class="rounded-2xl border border-slate-200 bg-white p-8 text-center" role="status" aria-label="Memuat pengajuan">
			<i class="fa-solid fa-circle-notch fa-spin text-slate-400" aria-hidden="true"></i>
			<p class="mt-2 text-xs text-slate-500">Memuat pengajuan…</p>
		</div>
	{:else if loadError}
		<div class="rounded-2xl border border-red-200 bg-red-50 p-6 text-center" role="alert">
			<p class="text-sm font-bold text-red-700">Gagal memuat pengajuan</p>
			<p class="mt-1 text-xs text-red-600">{loadError}</p>
			<button
				type="button"
				onclick={() => void load()}
				class="mt-3 inline-flex min-h-11 items-center gap-2 rounded-xl bg-red-600 px-4 py-2 text-sm font-bold text-white hover:bg-red-700 focus-visible:outline-2 focus-visible:outline-red-600"
			>
				<i class="fa-solid fa-rotate-right" aria-hidden="true"></i> Coba lagi
			</button>
		</div>
	{:else if items.length === 0}
		<div class="rounded-2xl border border-dashed border-slate-300 bg-white p-8 text-center">
			<i class="fa-solid fa-inbox mb-2 text-2xl text-slate-300" aria-hidden="true"></i>
			<p class="text-sm font-bold text-slate-700">Tidak ada pengajuan pada filter ini.</p>
			<p class="mt-1 text-xs text-slate-500">Pengajuan baru dari instruktur akan muncul di sini.</p>
		</div>
	{:else}
		<ul class="space-y-3">
			{#each items as r (r.id)}
				<li class="rounded-2xl border border-slate-200 bg-white p-4 sm:p-5">
					<div class="flex flex-wrap items-start justify-between gap-2">
						<div class="min-w-0 flex-1">
							<p class="truncate text-sm font-extrabold text-slate-900">
								{r.courseTitle}
								<span class="ml-1 font-normal text-slate-400">#{r.courseId}</span>
							</p>
							<p class="mt-0.5 text-xs text-slate-500">
								Diajukan oleh {r.requesterName ?? `pengguna #${r.requestedBy ?? '—'}`} · {formatDate(r.createdAt)}
							</p>
							{#if r.note}
								<p class="mt-1 text-xs text-slate-600">Catatan instruktur: “{r.note}”</p>
							{/if}
							{#if r.status !== 'pending'}
								<p class="mt-1 text-xs text-slate-600">
									Diputus {formatDate(r.decidedAt)}{#if r.decidedNote} — alasan: “{r.decidedNote}”{/if}
								</p>
							{/if}
						</div>
						<span class={`inline-flex shrink-0 items-center gap-1.5 rounded-full px-3 py-1 text-[11px] font-bold ${statusBadge(r.status)}`}>
							{statusLabel(r.status)}
						</span>
					</div>
					<div class="mt-3 flex flex-wrap gap-2">
						<button
							type="button"
							onclick={() => togglePreview(r.id)}
							aria-expanded={expandedPreviewId === r.id}
							aria-controls={`publish-preview-${r.id}`}
							class="inline-flex min-h-11 items-center gap-1.5 rounded-xl border border-slate-300 bg-white px-4 py-2 text-xs font-bold text-slate-700 transition-colors hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-blue-600"
						>
							<i class="fa-solid {expandedPreviewId === r.id ? 'fa-eye-slash' : 'fa-eye'}" aria-hidden="true"></i>
							{expandedPreviewId === r.id ? 'Tutup pratinjau' : 'Lihat isi kursus'}
						</button>
						{#if r.status === 'pending'}
							<button
								type="button"
								onclick={() => askApprove(r.id)}
								class="inline-flex min-h-11 items-center gap-1.5 rounded-xl bg-emerald-600 px-4 py-2 text-xs font-bold text-white transition-colors hover:bg-emerald-700 focus-visible:outline-2 focus-visible:outline-emerald-600"
							>
								<i class="fa-solid fa-check" aria-hidden="true"></i> Setujui & terbitkan
							</button>
							<button
								type="button"
								onclick={() => askReject(r.id)}
								class="inline-flex min-h-11 items-center gap-1.5 rounded-xl border border-red-200 bg-white px-4 py-2 text-xs font-bold text-red-600 transition-colors hover:bg-red-50 focus-visible:outline-2 focus-visible:outline-red-600"
							>
								<i class="fa-solid fa-xmark" aria-hidden="true"></i> Tolak
							</button>
						{/if}
					</div>

					{#if expandedPreviewId === r.id}
						<div id={`publish-preview-${r.id}`} class="mt-4 border-t border-slate-100 pt-4">
							<PublishCoursePreview courseId={r.courseId} />
						</div>
					{/if}
				</li>
			{/each}
		</ul>
	{/if}
</div>

<WarningModal
	bind:open={approveOpen}
	title="Setujui penerbitan?"
	message="Kursus akan langsung berstatus terbit dan tampil di katalog. Pastikan materi sudah layak."
	confirmText="Ya, terbitkan"
	loading={approveBusy}
	onconfirm={() => void confirmApprove()}
	oncancel={() => {
		pendingApprove = null;
		approveOpen = false;
	}}
/>

{#if rejectOpen}
	<div class="fixed inset-0 z-50 flex items-center justify-center overflow-y-auto bg-slate-900/50 p-4" role="dialog" aria-modal="true" aria-labelledby="reject-publish-title">
		<div class="my-auto w-full max-w-md overflow-y-auto rounded-2xl bg-white p-5 shadow-2xl sm:p-6">
			<h2 id="reject-publish-title" class="text-base font-bold text-slate-900">Tolak pengajuan?</h2>
			<p class="mt-0.5 text-xs text-slate-500">
				Tulis alasan yang jelas — instruktur akan membacanya dan boleh mengajukan ulang setelah
				memperbaiki.
			</p>
			<label for="reject-note" class="mb-1 mt-4 block text-xs font-bold text-slate-700">
				Alasan penolakan <span class="text-red-500" aria-hidden="true">*</span>
			</label>
			<textarea
				id="reject-note"
				rows="3"
				bind:value={rejectNote}
				placeholder="cth. Modul 3 belum ada kuis penutup, lengkapi dulu."
				class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-red-400 focus:outline-2 focus:outline-red-500"
			></textarea>
			{#if rejectError}
				<p class="mt-1 text-xs font-medium text-red-600" role="alert">{rejectError}</p>
			{/if}
			<div class="mt-4 flex gap-2">
				<button
					type="button"
					onclick={() => {
						pendingReject = null;
						rejectOpen = false;
					}}
					class="min-h-11 flex-1 rounded-xl border border-slate-200 px-4 py-2.5 text-xs font-bold text-slate-600 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-slate-500"
				>
					Batal
				</button>
				<button
					type="button"
					disabled={rejectBusy}
					onclick={() => void confirmReject()}
					class="min-h-11 flex-1 rounded-xl bg-red-600 px-4 py-2.5 text-xs font-bold text-white transition-colors hover:bg-red-700 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-red-600"
				>
					{#if rejectBusy}<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Menolak…{:else}Tolak pengajuan{/if}
				</button>
			</div>
		</div>
	</div>
{/if}
