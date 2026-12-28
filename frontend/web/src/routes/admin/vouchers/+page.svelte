<script lang="ts">
	import { focusTrap } from '$lib/actions/focusTrap';
	import PageHeader from '$lib/components/ui/PageHeader.svelte';
	import Pagination from '$lib/components/Pagination.svelte';
	import WarningModal from '$lib/components/WarningModal.svelte';
	import {
		createBackendVoucher,
		disableVoucher,
		enableVoucher,
		fetchVoucherCounts,
		fetchVoucherDetail,
		fetchVouchers,
		type BackendVoucher,
		type BackendVoucherKind,
		type VoucherDetail
	} from '$lib/api/vouchers';
	import { fetchAdminCourses } from '$lib/api/admin';
	import type { BackendCourse } from '$lib/api/courses';
	import { toast } from '$lib/stores/toast.svelte';

	/**
	 * Manajemen voucher — data backend asli (K-03: resmi, admin-only,
	 * 1 voucher = 1 kursus, personal 1 akun 1x pakai, anti-race server).
	 * Status tampil: Aktif = available/assigned; Habis digunakan = redeemed;
	 * Kedaluarsa = expired (atau lewat tanggal); Dibatalkan = revoked.
	 */

	type KindFilter = 'all' | 'Personal' | 'Umum' | 'Diskon';
	type StatusFilter = 'all' | 'Aktif' | 'Habis digunakan' | 'Kedaluarsa' | 'Dibatalkan';

	let query = $state('');
	let debouncedQuery = $state('');
	let kindFilter = $state<KindFilter>('all');
	let courseFilter = $state('all');
	let statusFilter = $state<StatusFilter>('all');
	let page = $state(1);
	let perPage = $state(5);

	let items = $state<BackendVoucher[]>([]);
	let serverTotal = $state(0);
	let stats = $state({ total: 0, aktif: 0, habis: 0, kedaluarsa: 0, batal: 0 });
	let courses = $state<BackendCourse[]>([]);
	let isLoading = $state(true);
	let loadError = $state('');
	let notice = $state('');

	/* --- Formulir tambah --- */
	let showAdd = $state(false);
	let formKind = $state<'Personal' | 'Umum' | 'Diskon'>('Personal');
	let formCourseId = $state('');
	let formAssignee = $state('');
	let formCode = $state('');
	let formMaxUses = $state('10');
	let formDiscountType = $state<'percent' | 'nominal'>('percent');
	let formDiscountValue = $state('');
	let useExpiry = $state(false);
	let formExpiry = $state('');
	let formError = $state('');
	let isSubmitting = $state(false);
	let addBtn: HTMLButtonElement | null = $state(null);
	let firstField: HTMLInputElement | null = $state(null);
	let modalOpened = false;

	/* --- Detail & aksi --- */
	let detail = $state<VoucherDetail | null>(null);
	let detailLoading = $state(false);
	let showDetail = $state(false);
	let pendingCancel = $state<BackendVoucher | null>(null);
	let showCancel = $state(false);
	let actionBusy = $state<string | null>(null);
	let copiedId = $state<string | null>(null);

	function uiStatus(v: BackendVoucher): StatusFilter {
		if (v.status === 'revoked') return 'Dibatalkan';
		if (v.status === 'redeemed') return 'Habis digunakan';
		if (v.status === 'expired') return 'Kedaluarsa';
		try {
			if (v.expiresAt && new Date(v.expiresAt).getTime() <= Date.now()) return 'Kedaluarsa';
		} catch {
			/* abaikan tanggal rusak */
		}
		return 'Aktif';
	}

	function kindLabel(v: BackendVoucher): 'Personal' | 'Umum' | 'Diskon' {
		if (v.kind === 'personal') return 'Personal';
		if (v.kind === 'diskon') return 'Diskon';
		return 'Umum';
	}

	function serverStatusFilter(s: StatusFilter): 'active' | 'redeemed' | 'expired' | 'revoked' | undefined {
		if (s === 'Aktif') return 'active';
		if (s === 'Habis digunakan') return 'redeemed';
		if (s === 'Kedaluarsa') return 'expired';
		if (s === 'Dibatalkan') return 'revoked';
		return undefined;
	}

	// Statistik dari server (skala penuh, bukan halaman): 5 hitungan paralel.
	async function loadStats(base: {
		kind?: 'personal' | 'umum' | 'diskon';
		courseId?: number;
		q?: string;
	}): Promise<void> {
		try {
			stats = await fetchVoucherCounts(base);
		} catch {
			stats = { total: serverTotal, aktif: 0, habis: 0, kedaluarsa: 0, batal: 0 };
		}
	}

	/* Halaman server = items apa adanya (filter + paginasi di backend). */
	const paged = $derived(items);

	function statusClass(s: StatusFilter): string {
		if (s === 'Aktif') return 'border-emerald-200 bg-emerald-50 text-emerald-700';
		if (s === 'Habis digunakan') return 'border-slate-200 bg-slate-100 text-slate-600';
		if (s === 'Kedaluarsa') return 'border-amber-200 bg-amber-50 text-amber-700';
		return 'border-red-200 bg-red-50 text-red-700';
	}

	function formatDate(iso: string | null): string {
		if (!iso) return '-';
		try {
			return new Date(iso).toLocaleDateString('id-ID', {
				day: 'numeric',
				month: 'short',
				year: 'numeric'
			});
		} catch {
			return '-';
		}
	}

	function formatDateTime(iso: string): string {
		try {
			return new Date(iso).toLocaleString('id-ID', {
				day: 'numeric',
				month: 'short',
				year: 'numeric',
				hour: '2-digit',
				minute: '2-digit'
			});
		} catch {
			return '-';
		}
	}

	/** Tanggal lokal hari ini (YYYY-MM-DD) sebagai batas bawah kedaluwarsa. */
	function todayLocal(): string {
		const d = new Date();
		const m = String(d.getMonth() + 1).padStart(2, '0');
		const day = String(d.getDate()).padStart(2, '0');
		return `${d.getFullYear()}-${m}-${day}`;
	}

	function messageOf(e: unknown, fallback: string): string {
		return e instanceof Error && e.message ? e.message : fallback;
	}

	async function load(): Promise<void> {
		isLoading = true;
		loadError = '';
		try {
			const base = {
				kind: kindFilter === 'all' ? undefined : (kindFilter.toLowerCase() as BackendVoucherKind),
				courseId: courseFilter === 'all' ? undefined : Number(courseFilter),
				q: debouncedQuery.trim() || undefined
			};
			const [vouchers, courseList] = await Promise.all([
				fetchVouchers({
					...base,
					status: serverStatusFilter(statusFilter),
					limit: perPage,
					page
				}),
				courses.length === 0 ? fetchAdminCourses(100) : Promise.resolve(courses),
				loadStats(base)
			]);
			items = vouchers.items;
			serverTotal = vouchers.total;
			courses = courseList;
		} catch (e) {
			loadError = e instanceof Error ? e.message : 'Gagal memuat voucher dari backend.';
			toast.error(loadError);
		} finally {
			isLoading = false;
		}
	}

	/* Muat ulang tiap filter server berubah (termasuk halaman). */
	$effect(() => {
		void debouncedQuery;
		void kindFilter;
		void courseFilter;
		void statusFilter;
		void perPage;
		void page;
		void load();
	});

	/* Kembali ke halaman 1 setiap filter berubah (bukan saat pindah halaman). */
	let lastFilterKey = '';
	$effect(() => {
		const key = JSON.stringify([debouncedQuery, kindFilter, courseFilter, statusFilter, perPage]);
		if (lastFilterKey !== '' && key !== lastFilterKey) page = 1;
		lastFilterKey = key;
	});

	// Debounce pencarian 400 ms agar tidak membanjiri server.
	let searchTimer: ReturnType<typeof setTimeout> | null = null;
	$effect(() => {
		const q = query;
		if (searchTimer) clearTimeout(searchTimer);
		searchTimer = setTimeout(() => {
			if (debouncedQuery !== q) debouncedQuery = q;
		}, 400);
		return () => {
			if (searchTimer) clearTimeout(searchTimer);
		};
	});

	function openAdd() {
		formKind = 'Personal';
		formCourseId = '';
		formAssignee = '';
		formCode = '';
		formMaxUses = '10';
		formDiscountType = 'percent';
		formDiscountValue = '';
		useExpiry = false;
		formExpiry = '';
		formError = '';
		isSubmitting = false;
		notice = '';
		showAdd = true;
	}

	function closeAdd() {
		showAdd = false;
		formError = '';
		isSubmitting = false;
	}

	$effect(() => {
		if (showAdd) {
			modalOpened = true;
			firstField?.focus();
		} else if (modalOpened) {
			addBtn?.focus();
		}
	});

	async function submitAdd(event: Event) {
		event.preventDefault();
		if (isSubmitting) return;
		formError = '';

		const courseId = Number(formCourseId);
		if (!Number.isInteger(courseId) || courseId <= 0) {
			formError = 'Pilih kursus tujuan. Satu voucher hanya berlaku untuk satu kursus.';
			toast.error(formError);
			return;
		}

		const kind: BackendVoucherKind = formKind === 'Personal' ? 'personal' : formKind === 'Diskon' ? 'diskon' : 'umum';
		let assignedEmail: string | undefined;
		if (kind === 'personal') {
			assignedEmail = formAssignee.trim().toLowerCase();
			if (!assignedEmail) {
				formError = 'Voucher Personal wajib menentukan email penerima terdaftar.';
				toast.error(formError);
				return;
			}
			if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(assignedEmail)) {
				formError = 'Format email penerima tidak valid.';
				toast.error(formError);
				return;
			}
		} else if (kind === 'diskon' && formAssignee.trim()) {
			assignedEmail = formAssignee.trim().toLowerCase();
			if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(assignedEmail)) {
				formError = 'Format email penerima tidak valid.';
				toast.error(formError);
				return;
			}
		}

		let maxUses = 1;
		if (kind === 'umum' || kind === 'diskon') {
			const raw = String(formMaxUses ?? '').trim();
			if (!/^\d+$/.test(raw)) {
				formError = 'Batas penggunaan harus bilangan bulat positif tanpa desimal (contoh: 20).';
				toast.error(formError);
				return;
			}
			maxUses = parseInt(raw, 10);
			if (maxUses < 1) {
				formError = 'Batas penggunaan minimal 1.';
				toast.error(formError);
				return;
			}
		}

		let discountType: 'percent' | 'nominal' | undefined;
		let discountValue: number | undefined;
		if (kind === 'diskon') {
			discountType = formDiscountType;
			const rawVal = formDiscountValue.trim();
			if (!/^\d+$/.test(rawVal)) {
				formError = 'Nilai diskon harus bilangan bulat (contoh: 20 untuk 20% atau 25000 untuk Rp25.000).';
				toast.error(formError);
				return;
			}
			discountValue = parseInt(rawVal, 10);
			if (discountType === 'percent' && (discountValue < 1 || discountValue > 100)) {
				formError = 'Diskon persen 1–100.';
				toast.error(formError);
				return;
			}
			if (discountType === 'nominal' && discountValue < 1) {
				formError = 'Nominal diskon minimal Rp1.';
				toast.error(formError);
				return;
			}
		}

		let expiresAt: string | undefined;
		if (useExpiry) {
			if (!formExpiry) {
				formError = 'Tanggal kedaluwarsa wajib diisi karena masa berlaku diaktifkan.';
				toast.error(formError);
				return;
			}
			if (!/^\d{4}-\d{2}-\d{2}$/.test(formExpiry)) {
				formError = 'Format tanggal kedaluwarsa tidak valid.';
				toast.error(formError);
				return;
			}
			const picked = new Date(`${formExpiry}T00:00:00`);
			if (Number.isNaN(picked.getTime())) {
				formError = 'Tanggal kedaluwarsa tidak valid.';
				toast.error(formError);
				return;
			}
			if (formExpiry < todayLocal()) {
				formError = 'Tanggal kedaluwarsa tidak boleh sebelum hari ini.';
				toast.error(formError);
				return;
			}
			expiresAt = new Date(`${formExpiry}T23:59:59`).toISOString();
		}

		let code: string | undefined;
		if (formCode.trim()) {
			code = formCode.trim().toUpperCase().replace(/\s+/g, '');
			if (!/^[A-Z0-9-]{4,32}$/.test(code)) {
				formError = 'Kode khusus 4–32 karakter (huruf, angka, tanda -). Kosongkan untuk otomatis.';
				toast.error(formError);
				return;
			}
		}

		isSubmitting = true;
		try {
			const created = await createBackendVoucher({
				code,
				courseId,
				kind,
				maxUses,
				assignedEmail,
				expiresAt,
				...(kind === 'diskon' ? { discountType, discountValue } : {})
			});
			closeAdd();
			notice = `Voucher ${created.code} dibuat (status ${created.status}). Keunikan global dan anti-race dijamin backend.`;
			await load();
		} catch (e) {
			formError = messageOf(e, 'Gagal membuat voucher. Coba lagi nanti.');
			toast.error(formError);
		} finally {
			isSubmitting = false;
		}
	}

	async function openDetail(v: BackendVoucher) {
		showDetail = true;
		detailLoading = true;
		detail = null;
		try {
			detail = await fetchVoucherDetail(v.code);
		} catch (e) {
			notice = messageOf(e, 'Gagal memuat detail voucher.');
			toast.error(notice);
			showDetail = false;
		} finally {
			detailLoading = false;
		}
	}

	function closeDetail() {
		showDetail = false;
		detail = null;
	}

	async function copyText(text: string, id: string) {
		copiedId = null;
		try {
			await navigator.clipboard.writeText(text);
			copiedId = id;
			setTimeout(() => {
				copiedId = null;
			}, 2000);
		} catch {
			notice = 'Gagal menyalin otomatis. Salin manual dari kolom kode bila diperlukan.';
			toast.error(notice);
		}
	}

	function copyCode(code: string) {
		void copyText(code, code);
	}

	function copyInfo(v: BackendVoucher) {
		const lines = [
			`Kode voucher: ${v.code}`,
			`Jenis: ${kindLabel(v)}`,
			`Kursus: ${v.courseTitle ?? '-'}`,
			`Berlaku sampai: ${v.expiresAt ? formatDate(v.expiresAt) : 'Tanpa batas waktu'}`,
			`Penggunaan: ${v.usedCount}/${v.maxUses}`,
			`Status: ${uiStatus(v)}`
		].join('\n');
		void copyText(lines, `info-${v.code}`);
	}

	function askCancel(v: BackendVoucher) {
		pendingCancel = v;
		showCancel = true;
	}

	async function confirmCancel() {
		if (!pendingCancel || actionBusy) {
			pendingCancel = null;
			showCancel = false;
			return;
		}
		const target = pendingCancel;
		pendingCancel = null;
		showCancel = false;
		actionBusy = target.code;
		try {
			await disableVoucher(target.code);
			notice = `Voucher ${target.code} dinonaktifkan. Riwayat penukaran tetap tersimpan di detail.`;
			if (detail?.code === target.code) await openDetail(target);
			await load();
		} catch (e) {
			notice = messageOf(e, 'Gagal menonaktifkan voucher.');
			toast.error(notice);
		} finally {
			actionBusy = null;
		}
	}

	async function handleEnable(v: BackendVoucher) {
		if (actionBusy) return;
		actionBusy = v.code;
		try {
			await enableVoucher(v.code);
			notice = `Voucher ${v.code} diaktifkan kembali.`;
			if (detail?.code === v.code) await openDetail(v);
			await load();
		} catch (e) {
			notice = messageOf(e, 'Gagal mengaktifkan voucher.');
			toast.error(notice);
		} finally {
			actionBusy = null;
		}
	}
</script>

<svelte:head>
	<title>Manajemen Voucher — Admin Aristoteles</title>
	<meta
		name="description"
		content="Buat dan kelola voucher kursus resmi Aristoteles (K-03, tersimpan di backend)."
	/>
</svelte:head>

<div class="page-wrap page-stack">
	<PageHeader
		eyebrow="Admin · Voucher"
		title="Manajemen Voucher"
		description={`Menampilkan ${items.length} dari total ${serverTotal} voucher resmi di backend (K-03: 1 voucher = 1 kursus, anti-race server).`}
	>
		{#snippet actions()}
			<button
				type="button"
				bind:this={addBtn}
				onclick={openAdd}
				class="min-h-11 inline-flex items-center justify-center gap-2 rounded-xl bg-orange-600 px-5 py-2.5 text-xs font-bold text-white shadow-lg shadow-orange-600/25 transition-colors hover:bg-orange-700 focus-visible:outline-2 focus-visible:outline-orange-600"
			>
				<i class="fa-solid fa-ticket" aria-hidden="true"></i> Tambah Voucher
			</button>
		{/snippet}
	</PageHeader>

	<div
		class="mb-6 flex items-start gap-3 rounded-2xl border border-blue-200 bg-blue-50 px-4 py-3 text-xs leading-relaxed text-blue-900"
		role="note"
	>
		<i class="fa-solid fa-circle-info mt-0.5 shrink-0" aria-hidden="true"></i>
		<p>
			<strong>Voucher resmi:</strong> tersimpan di backend dengan keunikan kode global,
			validasi peserta, dan batas atomik anti-race. Voucher Personal terikat satu akun
			terdaftar dan hanya 1x pakai.
		</p>
	</div>

	{#if notice}
		<p
			role="status"
			class="mb-4 flex items-start gap-2 rounded-xl border border-blue-200 bg-blue-50 px-4 py-2.5 text-xs font-semibold text-blue-800"
		>
			<i class="fa-solid fa-circle-info mt-0.5 shrink-0" aria-hidden="true"></i>
			<span>{notice}</span>
		</p>
	{/if}

	<dl class="mb-6 grid grid-cols-2 gap-3 sm:grid-cols-3 xl:grid-cols-5" aria-label="Ringkasan voucher">
		<div class="rounded-2xl border border-slate-200/70 bg-white p-4 shadow-sm">
			<dt class="flex items-center gap-1.5 text-[11px] font-bold tracking-wider text-slate-500 uppercase">
				<i class="fa-solid fa-ticket text-slate-400" aria-hidden="true"></i> Total
			</dt>
			<dd class="mt-1 text-2xl font-extrabold text-slate-900 tabular-nums">{stats.total}</dd>
		</div>
		<div class="rounded-2xl border border-slate-200/70 bg-white p-4 shadow-sm">
			<dt class="flex items-center gap-1.5 text-[11px] font-bold tracking-wider text-slate-500 uppercase">
				<i class="fa-solid fa-circle-check text-emerald-500" aria-hidden="true"></i> Aktif
			</dt>
			<dd class="mt-1 text-2xl font-extrabold text-emerald-700 tabular-nums">{stats.aktif}</dd>
		</div>
		<div class="rounded-2xl border border-slate-200/70 bg-white p-4 shadow-sm">
			<dt class="flex items-center gap-1.5 text-[11px] font-bold tracking-wider text-slate-500 uppercase">
				<i class="fa-solid fa-circle-minus text-slate-400" aria-hidden="true"></i> Habis digunakan
			</dt>
			<dd class="mt-1 text-2xl font-extrabold text-slate-700 tabular-nums">{stats.habis}</dd>
		</div>
		<div class="rounded-2xl border border-slate-200/70 bg-white p-4 shadow-sm">
			<dt class="flex items-center gap-1.5 text-[11px] font-bold tracking-wider text-slate-500 uppercase">
				<i class="fa-solid fa-hourglass-end text-amber-500" aria-hidden="true"></i> Kedaluarsa
			</dt>
			<dd class="mt-1 text-2xl font-extrabold text-amber-700 tabular-nums">{stats.kedaluarsa}</dd>
		</div>
		<div class="rounded-2xl border border-slate-200/70 bg-white p-4 shadow-sm">
			<dt class="flex items-center gap-1.5 text-[11px] font-bold tracking-wider text-slate-500 uppercase">
				<i class="fa-solid fa-ban text-red-500" aria-hidden="true"></i> Dibatalkan
			</dt>
			<dd class="mt-1 text-2xl font-extrabold text-red-700 tabular-nums">{stats.batal}</dd>
		</div>
	</dl>

	<div class="mb-5 flex flex-col gap-3">
		<div class="flex flex-col gap-3 lg:flex-row">
			<div class="relative max-w-md flex-1">
				<div class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-slate-400">
					<i class="fa-solid fa-magnifying-glass text-sm" aria-hidden="true"></i>
				</div>
				<label for="voucher-search" class="sr-only">Cari kode voucher</label>
				<input
					id="voucher-search"
					type="search"
					bind:value={query}
					placeholder="Cari kode atau kursus..."
					class="w-full rounded-xl border border-slate-200 bg-white py-2.5 pr-4 pl-10 font-mono text-sm focus:border-orange-500 focus:ring-4 focus:ring-orange-500/10 focus:outline-none"
				/>
			</div>
			<div class="flex flex-wrap gap-2" role="group" aria-label="Filter jenis voucher">
				{#each (['all', 'Personal', 'Umum', 'Diskon'] as KindFilter[]) as k (k)}
					<button
						type="button"
						onclick={() => (kindFilter = k)}
						aria-pressed={kindFilter === k}
						class={`inline-flex items-center min-h-11 rounded-xl px-4 py-2 text-xs font-bold transition-colors focus-visible:outline-2 focus-visible:outline-orange-600 ${
							kindFilter === k
								? 'bg-orange-600 text-white shadow-lg shadow-orange-600/25'
								: 'border border-slate-200 bg-white text-slate-600 hover:bg-slate-50'
						}`}
					>
						{k === 'all' ? 'Semua jenis' : k}
					</button>
				{/each}
			</div>
		</div>
		<div class="flex flex-col gap-3 lg:flex-row lg:items-center">
			<div class="flex items-center gap-2">
				<label for="voucher-course" class="text-xs font-bold whitespace-nowrap text-slate-600">Kursus</label>
				<select
					id="voucher-course"
					bind:value={courseFilter}
					class="rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-bold text-slate-700 focus:border-orange-500 focus:outline-none"
				>
					<option value="all">Semua kursus</option>
					{#each courses as c (c.id)}
						<option value={String(c.id)}>{c.title}</option>
					{/each}
				</select>
			</div>
			<div class="flex flex-wrap gap-2" role="group" aria-label="Filter status voucher">
				{#each (['all', 'Aktif', 'Habis digunakan', 'Kedaluarsa', 'Dibatalkan'] as StatusFilter[]) as s (s)}
					<button
						type="button"
						onclick={() => (statusFilter = s)}
						aria-pressed={statusFilter === s}
						class={`inline-flex items-center min-h-11 rounded-xl px-4 py-2 text-xs font-bold transition-colors focus-visible:outline-2 focus-visible:outline-orange-600 ${
							statusFilter === s
								? 'bg-orange-600 text-white shadow-lg shadow-orange-600/25'
								: 'border border-slate-200 bg-white text-slate-600 hover:bg-slate-50'
						}`}
					>
						{s === 'all' ? 'Semua status' : s}
					</button>
				{/each}
			</div>
		</div>
	</div>

	<div class="overflow-hidden rounded-2xl border border-slate-200/70 bg-white shadow-sm">
		<div class="h-1 bg-gradient-to-r from-orange-600 via-amber-500 to-orange-600" aria-hidden="true"></div>
		{#if isLoading}
			<p role="status" class="p-8 text-center text-sm text-slate-500">
				<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i>
				Memuat voucher dari backend…
			</p>
		{:else if loadError}
			<div class="p-8 text-center">
				<p role="alert" class="text-sm font-semibold text-red-600">{loadError}</p>
				<button
					type="button"
					onclick={() => void load()}
					class="min-h-11 mt-3 rounded-xl bg-orange-600 px-5 py-2 text-xs font-bold text-white hover:bg-orange-700 focus-visible:outline-2 focus-visible:outline-orange-600"
				>
					Coba lagi
				</button>
			</div>
		{:else}
			<ol class="divide-y divide-slate-100 rounded-2xl border border-slate-200/70 bg-white md:hidden" aria-label="Daftar voucher">
				{#each paged as v (v.code)}
					{@const st = uiStatus(v)}
					<li class="px-4 py-3.5">
						<div class="flex items-start justify-between gap-3">
							<div class="min-w-0 flex-1">
								<p class="font-mono text-[13px] font-bold text-slate-900">{v.code}</p>
								<p class="mt-0.5 truncate text-xs text-slate-500">{v.courseTitle ?? '-'} · {kindLabel(v)}</p>
							</div>
							<span class={`inline-flex shrink-0 items-center gap-1.5 rounded-full border px-2.5 py-0.5 text-[11px] font-bold whitespace-nowrap ${statusClass(st)}`}>
								<span class="h-1.5 w-1.5 rounded-full bg-current" aria-hidden="true"></span>{st}
							</span>
						</div>
						<p class="mt-1.5 text-[11px] text-slate-500">Terpakai {v.usedCount}/{v.maxUses}{#if v.expiresAt} · s.d. {formatDate(v.expiresAt)}{:else} · tanpa batas{/if}</p>
						<div class="mt-2.5 flex gap-2">
							<button type="button" onclick={() => void openDetail(v)} class="inline-flex min-h-11 flex-1 items-center justify-center gap-1.5 rounded-xl border border-slate-200 px-3 py-2 text-xs font-bold text-slate-600 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-orange-600">
								<i class="fa-solid fa-eye" aria-hidden="true"></i> Detail
							</button>
							<button type="button" onclick={() => copyCode(v.code)} class="inline-flex min-h-11 flex-1 items-center justify-center gap-1.5 rounded-xl border border-slate-200 px-3 py-2 text-xs font-bold text-slate-600 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-blue-600">
								<i class={`fa-solid ${copiedId === v.code ? 'fa-check text-emerald-600' : 'fa-copy'}`} aria-hidden="true"></i> Salin
							</button>
							{#if st === 'Aktif'}
								<button type="button" onclick={() => askCancel(v)} disabled={actionBusy === v.code} class="inline-flex min-h-11 flex-1 items-center justify-center gap-1.5 rounded-xl border border-red-200 px-3 py-2 text-xs font-bold text-red-600 hover:bg-red-50 focus-visible:outline-2 focus-visible:outline-red-500 disabled:cursor-not-allowed disabled:opacity-60">
									<i class="fa-solid fa-ban" aria-hidden="true"></i> Nonaktif
								</button>
							{/if}
						</div>
					</li>
				{/each}
			</ol>
			<!-- svelte-ignore a11y_no_noninteractive_tabindex -- scroll region keyboard: tabel lebar perlu tabindex 0 -->
			<div class="table-scroll hidden md:block" tabindex="0" role="region" aria-label="Tabel voucher, geser horizontal">
				<table class="w-full min-w-[900px] text-sm">
					<caption class="sr-only">Daftar voucher kursus resmi</caption>
					<thead class="bg-orange-700 text-white">
						<tr class="[&_th]:py-3.5 [&_th]:align-middle">
							<th scope="col" class="px-6 text-left text-xs font-bold tracking-wider uppercase">Kode</th>
							<th scope="col" class="px-6 text-left text-xs font-bold tracking-wider uppercase">Jenis</th>
							<th scope="col" class="px-6 text-left text-xs font-bold tracking-wider uppercase">Kursus</th>
							<th scope="col" class="px-6 text-center text-xs font-bold tracking-wider uppercase">Penggunaan</th>
							<th scope="col" class="px-6 text-left text-xs font-bold tracking-wider uppercase">Penerima</th>
							<th scope="col" class="px-6 text-left text-xs font-bold tracking-wider uppercase">Berlaku s.d.</th>
							<th scope="col" class="px-6 text-center text-xs font-bold tracking-wider uppercase">Status</th>
							<th scope="col" class="px-6 text-right text-xs font-bold tracking-wider uppercase">Aksi</th>
						</tr>
					</thead>
					<tbody class="divide-y divide-slate-100">
						{#each paged as v (v.code)}
							{@const st = uiStatus(v)}
							<tr class="bg-white transition-colors hover:bg-orange-50/50">
								<td class="px-6 py-3.5">
									<span class="font-mono text-[13px] font-bold text-slate-900">{v.code}</span>
								</td>
								<td class="px-6 py-3.5">
									<span class={`inline-flex rounded-full px-2.5 py-0.5 text-[11px] font-bold ${kindLabel(v) === 'Personal' ? 'bg-orange-100 text-orange-700' : kindLabel(v) === 'Diskon' ? 'bg-emerald-100 text-emerald-700' : 'bg-sky-100 text-sky-700'}`}>
										{kindLabel(v)}
									</span>
								</td>
								<td class="px-6 py-3.5">
									<span class="block max-w-56 truncate font-semibold text-slate-900">{v.courseTitle ?? '-'}</span>
								</td>
								<td class="px-6 py-3.5">
									<div class="flex min-w-28 flex-col items-center gap-1">
										<span class="text-xs font-extrabold text-slate-800 tabular-nums">{v.usedCount}/{v.maxUses}</span>
										<div
											class="h-1.5 w-full overflow-hidden rounded-full bg-slate-100"
											role="progressbar"
											aria-valuenow={v.usedCount}
											aria-valuemin={0}
											aria-valuemax={v.maxUses}
											aria-label={`Penggunaan voucher ${v.code}`}
										>
											<div
												class={`h-full rounded-full ${v.usedCount >= v.maxUses ? 'bg-slate-400' : 'bg-orange-500'}`}
												style="width: {v.maxUses > 0 ? Math.min(100, Math.round((v.usedCount / v.maxUses) * 100)) : 0}%"
											></div>
										</div>
									</div>
								</td>
								<td class="px-6 py-3.5">
									<span class="block max-w-48 truncate text-xs text-slate-600">{v.assignedEmail ?? '—'}</span>
								</td>
								<td class="px-6 py-3.5 whitespace-nowrap text-slate-600">
									{#if v.expiresAt}
										{formatDate(v.expiresAt)}
									{:else}
										<span class="text-slate-400 italic">Tanpa batas</span>
									{/if}
								</td>
								<td class="px-6 py-3.5 text-center">
									<span class={`inline-flex items-center gap-1.5 rounded-full border px-2.5 py-0.5 text-[11px] font-bold whitespace-nowrap ${statusClass(st)}`}>
										<span class="h-1.5 w-1.5 rounded-full bg-current" aria-hidden="true"></span>{st}
									</span>
								</td>
								<td class="px-6 py-3.5">
									<div class="flex justify-end gap-2">
										<button
											type="button"
											onclick={() => void openDetail(v)}
											aria-label={`Lihat detail voucher ${v.code}`}
											title="Lihat detail + riwayat"
											class="flex min-h-11 min-w-11 items-center justify-center rounded-xl border border-slate-200 p-2 text-slate-500 transition-colors hover:bg-slate-50 hover:text-orange-600 focus-visible:outline-2 focus-visible:outline-orange-600"
										>
											<i class="fa-solid fa-eye text-sm" aria-hidden="true"></i>
										</button>
										<button
											type="button"
											onclick={() => copyCode(v.code)}
											aria-label={`Salin kode voucher ${v.code}`}
											title="Salin kode voucher"
											class="flex min-h-11 min-w-11 items-center justify-center rounded-xl border border-slate-200 p-2 text-slate-500 transition-colors hover:bg-slate-50 hover:text-blue-600 focus-visible:outline-2 focus-visible:outline-blue-600"
										>
											<i class={`fa-solid ${copiedId === v.code ? 'fa-check text-emerald-600' : 'fa-copy'} text-sm`} aria-hidden="true"></i>
										</button>
										{#if st === 'Aktif'}
											<button
												type="button"
												onclick={() => askCancel(v)}
												disabled={actionBusy === v.code}
												aria-label={`Nonaktifkan voucher ${v.code}`}
												title="Nonaktifkan voucher"
												class="flex min-h-11 min-w-11 items-center justify-center rounded-xl border border-slate-200 p-2 text-slate-500 transition-colors hover:bg-red-50 hover:text-red-600 focus-visible:outline-2 focus-visible:outline-red-500 disabled:cursor-not-allowed disabled:opacity-60"
											>
												<i class="fa-solid fa-ban text-sm" aria-hidden="true"></i>
											</button>
										{:else if st === 'Dibatalkan'}
											<button
												type="button"
												onclick={() => void handleEnable(v)}
												disabled={actionBusy === v.code}
												aria-label={`Aktifkan kembali voucher ${v.code}`}
												title="Aktifkan kembali"
												class="flex min-h-11 min-w-11 items-center justify-center rounded-xl border border-slate-200 p-2 text-slate-500 transition-colors hover:bg-emerald-50 hover:text-emerald-600 focus-visible:outline-2 focus-visible:outline-emerald-500 disabled:cursor-not-allowed disabled:opacity-60"
											>
												<i class="fa-solid fa-rotate-left text-sm" aria-hidden="true"></i>
											</button>
										{/if}
									</div>
								</td>
							</tr>
						{/each}
					</tbody>
				</table>
			</div>
		{/if}
		{#if !isLoading && !loadError && items.length === 0}
			<p class="border-t border-dashed border-slate-200 p-8 text-center text-sm text-slate-500">
				{serverTotal === 0
					? 'Belum ada voucher. Buat voucher pertama lewat tombol Tambah Voucher.'
					: 'Tidak ada voucher yang cocok dengan pencarian atau filter.'}
			</p>
		{/if}
		<div class="border-t border-slate-100 bg-slate-50/70">
			<Pagination bind:page bind:perPage totalItems={serverTotal} itemLabel="voucher" label="Navigasi halaman tabel voucher" id="voucher-pagination" activeClass="bg-orange-600 text-white shadow-lg shadow-orange-600/25" />
		</div>
	</div>

	{#if showAdd}
		<!-- svelte-ignore a11y_click_events_have_key_events : keyboard (Escape/Tab) ditangani use:focusTrap -->
		<div
			class="fixed inset-0 z-50 flex items-center justify-center overflow-y-auto bg-slate-900/50 p-4"
			role="dialog"
			aria-modal="true"
			aria-labelledby="add-voucher-title"
			tabindex="-1"
			use:focusTrap={{ onEscape: () => closeAdd() }}
			onclick={(e) => {
				if (e.target === e.currentTarget) closeAdd();
			}}
		>
			<form
				onsubmit={submitAdd}
				class="my-8 w-full max-w-lg rounded-2xl bg-white p-6 shadow-2xl"
			>
				<h2 id="add-voucher-title" class="text-lg font-bold text-slate-900">Tambah Voucher</h2>
				<p class="mt-0.5 text-xs text-slate-500">
					Satu voucher hanya untuk satu kursus. Personal terikat satu akun terdaftar (1x pakai).
				</p>
				{#if formError}
					<p role="alert" class="mt-3 rounded-xl border border-red-200 bg-red-50 px-3.5 py-2.5 text-xs font-semibold text-red-700">
						{formError}
					</p>
				{/if}

				<fieldset class="mt-4">
					<legend class="mb-1.5 block text-xs font-bold text-slate-700">Jenis voucher</legend>
					<div class="grid grid-cols-1 gap-2 sm:grid-cols-3">
						<label class={`cursor-pointer rounded-xl border-2 p-3 transition-colors focus-within:outline-2 focus-within:outline-orange-600 ${formKind === 'Personal' ? 'border-orange-500 bg-orange-50/60' : 'border-slate-200 hover:border-slate-300'}`}>
							<span class="flex items-center gap-2">
								<input
									type="radio"
									name="voucher-kind"
									value="Personal"
									bind:group={formKind}
									bind:this={firstField}
									class="h-4 w-4 accent-orange-600"
								/>
								<span class="text-sm font-bold text-slate-900">Personal</span>
							</span>
							<span class="mt-1 block pl-6 text-[11px] leading-relaxed text-slate-500">
								Satu kode untuk satu peserta terdaftar — 1x pakai.
							</span>
						</label>
						<label class={`cursor-pointer rounded-xl border-2 p-3 transition-colors focus-within:outline-2 focus-within:outline-orange-600 ${formKind === 'Umum' ? 'border-orange-500 bg-orange-50/60' : 'border-slate-200 hover:border-slate-300'}`}>
							<span class="flex items-center gap-2">
								<input
									type="radio"
									name="voucher-kind"
									value="Umum"
									bind:group={formKind}
									class="h-4 w-4 accent-orange-600"
								/>
								<span class="text-sm font-bold text-slate-900">Umum</span>
							</span>
							<span class="mt-1 block pl-6 text-[11px] leading-relaxed text-slate-500">
								Satu kode untuk banyak peserta — Admin menentukan batas penukaran.
							</span>
						</label>
						<label class={`cursor-pointer rounded-xl border-2 p-3 transition-colors focus-within:outline-2 focus-within:outline-orange-600 ${formKind === 'Diskon' ? 'border-orange-500 bg-orange-50/60' : 'border-slate-200 hover:border-slate-300'}`}>
							<span class="flex items-center gap-2">
								<input
									type="radio"
									name="voucher-kind"
									value="Diskon"
									bind:group={formKind}
									class="h-4 w-4 accent-orange-600"
								/>
								<span class="text-sm font-bold text-slate-900">Diskon</span>
							</span>
							<span class="mt-1 block pl-6 text-[11px] leading-relaxed text-slate-500">
								Potongan harga saat bayar — persen atau nominal rupiah.
							</span>
						</label>
					</div>
				</fieldset>

				<div class="mt-4 space-y-3">
					<div>
						<label for="voucher-course-add" class="mb-1 block text-xs font-bold text-slate-700">Kursus tujuan</label>
						<select
							id="voucher-course-add"
							bind:value={formCourseId}
							class="w-full rounded-xl border border-slate-200 bg-white px-3.5 py-2.5 text-sm focus:border-orange-500 focus:ring-4 focus:ring-orange-500/10 focus:outline-none"
						>
							<option value="">— Pilih kursus —</option>
							{#each courses as c (c.id)}
								<option value={String(c.id)}>{c.title}</option>
							{/each}
						</select>
					</div>
					{#if formKind === 'Personal'}
						<div>
							<label for="voucher-assignee" class="mb-1 block text-xs font-bold text-slate-700">
								Email penerima <span class="text-red-500">*</span>
							</label>
							<input
								id="voucher-assignee"
								type="email"
								bind:value={formAssignee}
								autocomplete="email"
								placeholder="peserta@anda.com (harus terdaftar)"
								class="w-full rounded-xl border border-slate-200 px-3.5 py-2.5 text-sm focus:border-orange-500 focus:ring-4 focus:ring-orange-500/10 focus:outline-none"
							/>
						</div>
					{:else}
						{#if formKind === 'Diskon'}
							<div>
								<label for="voucher-discount-type" class="mb-1 block text-xs font-bold text-slate-700">
									Jenis potongan <span class="text-red-500">*</span>
								</label>
								<select
									id="voucher-discount-type"
									bind:value={formDiscountType}
									class="w-full rounded-xl border border-slate-200 bg-white px-3.5 py-2.5 text-sm focus:border-orange-500 focus:outline-none"
								>
									<option value="percent">Persen (%) — maks 100</option>
									<option value="nominal">Nominal (Rp)</option>
								</select>
							</div>
							<div>
								<label for="voucher-discount-value" class="mb-1 block text-xs font-bold text-slate-700">
									Besar potongan <span class="text-red-500">*</span>
								</label>
								<input
									id="voucher-discount-value"
									type="number"
									min="1"
									step="1"
									inputmode="numeric"
									bind:value={formDiscountValue}
									placeholder={formDiscountType === 'percent' ? 'cth. 20 (= 20%)' : 'cth. 25000 (= Rp25.000)'}
									class="w-full rounded-xl border border-slate-200 px-3.5 py-2.5 text-sm tabular-nums focus:border-orange-500 focus:ring-4 focus:ring-orange-500/10 focus:outline-none"
								/>
							</div>
							<div>
								<label for="voucher-assignee-diskon" class="mb-1 block text-xs font-bold text-slate-700">
									Batasi ke email tertentu <span class="font-normal text-slate-400">(opsional)</span>
								</label>
								<input
									id="voucher-assignee-diskon"
									type="email"
									bind:value={formAssignee}
									autocomplete="email"
									placeholder="kosongkan = siapa saja boleh pakai"
									class="w-full rounded-xl border border-slate-200 px-3.5 py-2.5 text-sm focus:border-orange-500 focus:ring-4 focus:ring-orange-500/10 focus:outline-none"
								/>
							</div>
						{/if}
						<div>
							<label for="voucher-max" class="mb-1 block text-xs font-bold text-slate-700">
								Batas penggunaan
							</label>
							<input
								id="voucher-max"
								type="number"
								min="1"
								step="1"
								inputmode="numeric"
								bind:value={formMaxUses}
								placeholder="cth. 20"
								aria-describedby="voucher-max-note"
								class="w-full rounded-xl border border-slate-200 px-3.5 py-2.5 text-sm tabular-nums focus:border-orange-500 focus:ring-4 focus:ring-orange-500/10 focus:outline-none"
							/>
							<p id="voucher-max-note" class="mt-1 text-xs text-slate-500">
								Bilangan bulat minimal 1. Setelah batas tercapai voucher tidak dapat ditukarkan lagi.
							</p>
						</div>
					{/if}
					<div>
						<label for="voucher-code" class="mb-1 block text-xs font-bold text-slate-700">
							Kode khusus <span class="font-normal text-slate-400">(opsional — otomatis bila kosong)</span>
						</label>
						<input
							id="voucher-code"
							type="text"
							bind:value={formCode}
							placeholder="cth. HEMAT-2026"
							class="w-full rounded-xl border border-slate-200 px-3.5 py-2.5 font-mono text-sm font-bold focus:border-orange-500 focus:ring-4 focus:ring-orange-500/10 focus:outline-none"
						/>
					</div>
					<div class="rounded-xl border border-slate-200 p-3.5">
						<label class="flex cursor-pointer items-center gap-2.5">
							<input
								type="checkbox"
								bind:checked={useExpiry}
								class="h-4 w-4 rounded accent-orange-600"
							/>
							<span class="text-xs font-bold text-slate-700">Aktifkan tanggal kedaluwarsa</span>
						</label>
						{#if useExpiry}
							<div class="mt-2.5">
								<label for="voucher-expiry" class="mb-1 block text-xs font-bold text-slate-700">Berlaku sampai</label>
								<input
									id="voucher-expiry"
									type="date"
									bind:value={formExpiry}
									min={todayLocal()}
									class="w-full rounded-xl border border-slate-200 px-3.5 py-2.5 text-sm focus:border-orange-500 focus:ring-4 focus:ring-orange-500/10 focus:outline-none"
								/>
							</div>
						{:else}
							<p class="mt-2 text-xs leading-relaxed text-slate-500">
								Tanpa centang ini voucher tidak memiliki batas waktu.
							</p>
						{/if}
					</div>
				</div>

				<div class="mt-5 flex gap-2">
					<button
						type="button"
						onclick={closeAdd}
						class="min-h-11 flex-1 rounded-xl border border-slate-200 px-4 py-2.5 text-xs font-bold text-slate-600 hover:bg-slate-50"
					>
						Batal
					</button>
					<button
						type="submit"
						disabled={isSubmitting}
						class="min-h-11 flex-1 rounded-xl bg-orange-600 px-4 py-2.5 text-xs font-bold text-white hover:bg-orange-700 disabled:cursor-not-allowed disabled:opacity-60"
					>
						{isSubmitting ? 'Menyimpan…' : 'Buat Voucher'}
					</button>
				</div>
			</form>
		</div>
	{/if}

	{#if showDetail}
		<div
			class="fixed inset-0 z-50 flex items-center justify-center overflow-y-auto bg-slate-900/50 p-4"
			role="dialog"
			aria-modal="true"
			aria-labelledby="voucher-detail-title"
			tabindex="-1"
			onclick={(e) => {
				if (e.target === e.currentTarget) closeDetail();
			}}
			onkeydown={(e) => {
				if (e.key === 'Escape') closeDetail();
			}}
		>
			<div class="my-8 w-full max-w-lg overflow-hidden rounded-2xl bg-white shadow-2xl">
				<div class="h-1.5 bg-gradient-to-r from-orange-600 via-amber-500 to-orange-600" aria-hidden="true"></div>
				<div class="p-6">
					{#if detailLoading}
						<p role="status" class="p-4 text-center text-sm text-slate-500">
							<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i>
							Memuat detail…
						</p>
					{:else if detail}
						<div class="flex items-start justify-between gap-3">
							<div>
								<p class="text-[11px] font-bold tracking-widest text-orange-600 uppercase">Detail voucher</p>
								<h2 id="voucher-detail-title" class="mt-0.5 font-mono text-xl font-extrabold break-all text-slate-900">
									{detail.code}
								</h2>
							</div>
							<span class={`inline-flex shrink-0 items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11px] font-bold whitespace-nowrap ${statusClass(uiStatus(detail))}`}>
								<span class="h-1.5 w-1.5 rounded-full bg-current" aria-hidden="true"></span>{uiStatus(detail)}
							</span>
						</div>

						<dl class="mt-4 grid grid-cols-1 gap-2.5 rounded-2xl bg-slate-50 p-4 text-sm sm:grid-cols-2">
							<div>
								<dt class="text-[10px] font-bold tracking-widest text-slate-400 uppercase">Jenis</dt>
								<dd class="mt-0.5 font-bold text-slate-900">{kindLabel(detail)}{detail.discountType === 'percent' ? ` · ${detail.discountValue ?? 0}%` : detail.discountType === 'nominal' ? ` · Rp${Number(detail.discountValue ?? 0).toLocaleString('id-ID')}` : ''}</dd>
							</div>
							<div>
								<dt class="text-[10px] font-bold tracking-widest text-slate-400 uppercase">Kursus</dt>
								<dd class="mt-0.5 font-bold text-slate-900">{detail.courseTitle ?? '-'}</dd>
							</div>
							<div>
								<dt class="text-[10px] font-bold tracking-widest text-slate-400 uppercase">Penerima</dt>
								<dd class="mt-0.5 font-semibold break-all text-slate-700">{detail.assignedEmail ?? '—'}</dd>
							</div>
							<div>
								<dt class="text-[10px] font-bold tracking-widest text-slate-400 uppercase">Berlaku s.d.</dt>
								<dd class="mt-0.5 font-semibold text-slate-700">
									{detail.expiresAt ? formatDate(detail.expiresAt) : 'Tanpa batas waktu'}
								</dd>
							</div>
							<div>
								<dt class="text-[10px] font-bold tracking-widest text-slate-400 uppercase">Penggunaan</dt>
								<dd class="mt-0.5 font-extrabold text-slate-900 tabular-nums">
									{detail.usedCount}/{detail.maxUses}
								</dd>
							</div>
						</dl>

						<h3 class="mt-5 text-xs font-bold tracking-wider text-slate-500 uppercase">
							Riwayat penukaran ({detail.redemptionCount})
						</h3>
						{#if detail.redemptions.length === 0}
							<p class="mt-2 rounded-xl border border-dashed border-slate-300 p-4 text-center text-xs text-slate-500">
								Belum ada penukaran.
							</p>
						{:else}
							<ul class="mt-2 max-h-44 space-y-1.5 overflow-y-auto">
								{#each detail.redemptions as h (h.id)}
									<li class="flex items-center justify-between gap-3 rounded-xl bg-slate-50 px-3.5 py-2.5 text-xs">
										<span class="font-semibold text-slate-700">{h.userName} · {h.userEmail}</span>
										<time class="shrink-0 font-bold whitespace-nowrap text-slate-500 tabular-nums" datetime={h.redeemedAt}>
											{formatDateTime(h.redeemedAt)}
										</time>
									</li>
								{/each}
							</ul>
						{/if}

						<div class="mt-5 flex flex-col gap-2 sm:flex-row">
							<button
								type="button"
								onclick={() => detail && copyCode(detail.code)}
								class="min-h-11 inline-flex flex-1 items-center justify-center gap-2 rounded-xl border border-slate-200 px-4 py-2.5 text-xs font-bold text-slate-600 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-slate-500"
							>
								<i class={`fa-solid ${copiedId === detail.code ? 'fa-check text-emerald-600' : 'fa-copy'}`} aria-hidden="true"></i>
								{copiedId === detail.code ? 'Tersalin!' : 'Salin kode'}
							</button>
							<button
								type="button"
								onclick={() => detail && copyInfo(detail)}
								class="min-h-11 inline-flex flex-1 items-center justify-center gap-2 rounded-xl border border-slate-200 px-4 py-2.5 text-xs font-bold text-slate-600 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-slate-500"
							>
								<i class={`fa-solid ${copiedId === `info-${detail.code}` ? 'fa-check text-emerald-600' : 'fa-clipboard-list'}`} aria-hidden="true"></i>
								{copiedId === `info-${detail.code}` ? 'Tersalin!' : 'Salin info'}
							</button>
							<button
								type="button"
								onclick={closeDetail}
								class="min-h-11 inline-flex flex-1 items-center justify-center gap-2 rounded-xl bg-orange-600 px-4 py-2.5 text-xs font-bold text-white hover:bg-orange-700 focus-visible:outline-2 focus-visible:outline-orange-600"
							>
								Tutup
							</button>
						</div>
					{/if}
				</div>
			</div>
		</div>
	{/if}

	<WarningModal
		bind:open={showCancel}
		type="warning"
		title="Nonaktifkan voucher?"
		message={pendingCancel
			? `Voucher ${pendingCancel.code} tidak akan bisa ditukarkan lagi. Riwayat penukaran (${pendingCancel.usedCount}x) tetap tersimpan.`
			: 'Voucher ini tidak akan bisa ditukarkan lagi.'}
		confirmText="Ya, nonaktifkan"
		cancelText="Kembali"
		oncancel={() => {
			pendingCancel = null;
			showCancel = false;
		}}
		onconfirm={() => void confirmCancel()}
	/>
</div>
