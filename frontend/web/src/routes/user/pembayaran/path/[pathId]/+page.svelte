<script lang="ts">
	import { browser } from '$app/environment';
	import { page } from '$app/state';
	import { goto } from '$app/navigation';
	import PageHeader from '$lib/components/ui/PageHeader.svelte';
	import Breadcrumb from '$lib/components/ui/Breadcrumb.svelte';
	import { fetchPathDetail } from '$lib/api/learning-paths';
	import {
		attachPaymentProof,
		cancelPayment,
		createPathPayment,
		fetchMyPathPayment,
		fetchPaymentQr,
		refreshDokuQr,
		type MyPayment,
		type PaymentGateway
	} from '$lib/api/payments';
	import { uploadFile } from '$lib/api/uploads';
	import { toast } from '$lib/stores/toast.svelte';

	const pathId = $derived(Number(page.params.pathId));

	let pathTitle = $state('');
	let priceNominal = $state(0);
	let priceLabel = $state('GRATIS');
	let loading = $state(true);
	let loadError = $state('');
	let gateway = $state<PaymentGateway>('doku');
	let creating = $state(false);
	let formError = $state('');
	let payment = $state<MyPayment | null>(null);
	let qrUrl = $state<string | null>(null);
	let qrLoading = $state(false);
	let pollTimer: ReturnType<typeof setInterval> | null = null;
	let proofUploading = $state(false);
	let proofError = $state('');
	let proofFile: File | null = $state(null);
	let proofPreviewUrl: string | null = $state(null);

	function revokeProofPreview() {
		if (proofPreviewUrl) URL.revokeObjectURL(proofPreviewUrl);
		proofPreviewUrl = null;
	}

	function formatIDR(n: number): string {
		if (!n) return 'GRATIS';
		return 'Rp' + n.toString().replace(/\B(?=(\d{3})+(?!\d))/g, '.');
	}

	function stopPolling() {
		if (pollTimer !== null) {
			clearInterval(pollTimer);
			pollTimer = null;
		}
	}

	function revokeQr() {
		if (qrUrl) URL.revokeObjectURL(qrUrl);
		qrUrl = null;
	}

	async function load() {
		loading = true;
		loadError = '';
		try {
			const d = await fetchPathDetail(pathId);
			pathTitle = d.path.title;
			priceNominal = d.path.priceNominal ?? 0;
			priceLabel = d.path.priceLabel ?? formatIDR(priceNominal);
			const existing = await fetchMyPathPayment(pathId).catch(() => null);
			if (existing) {
				payment = existing;
				if (existing.status === 'diverifikasi') {
					toast.success('Paket sudah aktif — langsung masuk Path.');
					await goto(`/user/paths/${pathId}`);
					return;
				}
				if (existing.gateway === 'doku' && existing.status === 'menunggu') void loadQr();
				startPolling();
			}
		} catch (e) {
			loadError = e instanceof Error ? e.message : 'Gagal memuat paket.';
		} finally {
			loading = false;
		}
	}

	function startPolling() {
		stopPolling();
		if (!browser) return;
		pollTimer = setInterval(() => {
			if (document.hidden) return;
			void checkStatus();
		}, 5000);
	}

	async function checkStatus() {
		if (!payment) return;
		try {
			const latest = await fetchMyPathPayment(pathId);
			if (!latest || latest.id !== payment.id) return;
			payment = latest;
			if (latest.status === 'diverifikasi') {
				stopPolling();
				revokeQr();
				toast.success('Pembayaran paket diverifikasi — seluruh Course terbuka sesuai prereq.');
				await goto(`/user/paths/${pathId}`);
			} else if (latest.status === 'ditolak') {
				stopPolling();
				revokeQr();
				formError = latest.rejectReason ?? 'Pembayaran paket ditolak.';
			}
		} catch {
			/* polling best-effort */
		}
	}

	async function loadQr() {
		if (!payment || payment.gateway !== 'doku') return;
		qrLoading = true;
		try {
			const blob = await fetchPaymentQr(payment.id);
			revokeQr();
			qrUrl = URL.createObjectURL(blob);
		} catch (e) {
			formError = e instanceof Error ? e.message : 'Gagal memuat QR.';
		} finally {
			qrLoading = false;
		}
	}

	async function handleCreate() {
		if (creating) return;
		formError = '';
		creating = true;
		try {
			payment = await createPathPayment(pathId, { gateway });
			if (payment.gateway === 'doku') await loadQr();
			startPolling();
			toast.success('Antrean pembelian paket dibuat.');
		} catch (e) {
			formError = e instanceof Error ? e.message : 'Gagal membuat pembayaran paket.';
		} finally {
			creating = false;
		}
	}

	async function handleCancel() {
		if (!payment) return;
		try {
			await cancelPayment(payment.id);
			payment = null;
			proofFile = null;
			revokeProofPreview();
			revokeQr();
			stopPolling();
			toast.success('Antrean paket dibatalkan.');
		} catch (e) {
			formError = e instanceof Error ? e.message : 'Gagal membatalkan.';
		}
	}

	function handleProofPick(file: File | undefined | null) {
		proofError = '';
		if (!file) return;
		if (!/^image\/(jpeg|png|webp)$/i.test(file.type)) {
			proofError = 'Bukti harus gambar JPG/PNG/WebP (maks 5MB).';
			return;
		}
		if (file.size <= 0 || file.size > 5 * 1024 * 1024) {
			proofError = 'Ukuran bukti maksimal 5MB.';
			return;
		}
		revokeProofPreview();
		proofFile = file;
		proofPreviewUrl = URL.createObjectURL(file);
	}

	async function handleProofUpload() {
		if (!payment || !proofFile || proofUploading) return;
		proofError = '';
		proofUploading = true;
		try {
			const up = await uploadFile(proofFile, 'payment_proof', proofFile.type);
			const updated = await attachPaymentProof(payment.id, up.id);
			if (!updated || updated.id !== payment.id) throw new Error('Respons server tidak valid.');
			payment = updated;
			proofFile = null;
			revokeProofPreview();
			toast.success('Bukti pembayaran terunggah — menunggu verifikasi admin.');
		} catch (e) {
			proofError = e instanceof Error ? e.message : 'Gagal mengunggah bukti.';
		} finally {
			proofUploading = false;
		}
	}

	$effect(() => {
		if (!browser) return;
		void load();
		return () => {
			stopPolling();
			revokeQr();
			revokeProofPreview();
		};
	});
</script>

<Breadcrumb items={[{ label: 'Learning Path', href: '/user/paths' }, { label: pathTitle || `Paket #${pathId}` }]} />

{#if loading}
	<p>Memuat paket…</p>
{:else if loadError}
	<p role="alert" class="rounded border border-red-200 bg-red-50 p-4 text-sm text-red-700">{loadError}</p>
{:else}
	<PageHeader title={`Beli paket: ${pathTitle}`} description={`Satu transaksi untuk seluruh Course termasuk semua cabang. Harga paket ${priceLabel}. Entitlement ≠ kelayakan belajar — prereq tetap berlaku.`} />

	{#if !payment}
		<div class="mt-4 max-w-lg rounded-2xl border bg-white p-5">
			<p class="text-sm">Total bayar: <strong>{priceLabel}</strong></p>
			{#if priceNominal <= 0}
				<p class="mt-2 text-sm text-slate-600">Paket ini gratis — cukup lakukan enrollment di halaman Path.</p>
				<a class="mt-3 inline-flex min-h-11 items-center rounded-xl bg-slate-900 px-4 py-2 text-sm font-bold text-white" href={`/user/paths/${pathId}`}>Kembali ke Path</a>
			{:else}
				<fieldset class="mt-3">
					<legend class="text-xs font-bold">Gateway</legend>
					<label class="mr-4 text-sm"><input type="radio" name="gw" value="doku" checked={gateway === 'doku'} onchange={() => (gateway = 'doku')} /> DOKU QRIS dinamis</label>
					<label class="text-sm"><input type="radio" name="gw" value="manual" checked={gateway === 'manual'} onchange={() => (gateway = 'manual')} /> Manual (verifikasi admin)</label>
				</fieldset>
				{#if formError}<p role="alert" class="mt-2 text-sm text-red-600">{formError}</p>{/if}
				<button class="min-h-11 mt-3 rounded-xl bg-emerald-600 px-4 py-2 text-sm font-bold text-white disabled:opacity-60" disabled={creating} onclick={handleCreate}>
					{creating ? 'Membuat…' : `Bayar ${priceLabel}`}
				</button>
				<p class="mt-2 text-xs text-slate-500">Beli paket setelah punya sebagian Course individual: sisanya ikut ter-grant, tanpa refund otomatis (kebijakan menyusul).</p>
			{/if}
		</div>
	{:else if payment.status === 'menunggu'}
		<div class="mt-4 max-w-lg rounded-2xl border bg-white p-5">
			<p class="text-sm">Invoice <strong class="font-mono">{payment.invoice}</strong> · {formatIDR(payment.amountExpected)} · {payment.status}</p>
			{#if payment.gateway === 'doku'}
				{#if qrLoading}<p class="mt-2 text-sm">Memuat QR…</p>
				{:else if qrUrl}<img src={qrUrl} alt="QRIS paket" class="mt-2 h-56 w-56 border" />{/if}
				<button class="min-h-11 mt-2 rounded-xl border px-3 py-1 text-sm" onclick={() => payment && refreshDokuQr(payment.id).then((p) => (payment = p)).then(loadQr)}>Refresh QR</button>
			{:else}
				<p class="mt-2 text-sm text-slate-600">
					Antrean manual dibuat. Unggah bukti transfer di bawah, lalu tunggu verifikasi admin
					(atau biarkan tanpa bukti — admin tetap bisa memverifikasi berdasarkan nominal).
				</p>
				<div class="mt-3 rounded-xl border border-slate-200 bg-slate-50 p-3">
					<p class="text-xs font-bold text-slate-700">
						Bukti pembayaran: {payment.proofFileId ? `terunggah (file #${payment.proofFileId}) — menunggu verifikasi admin` : 'belum ada — unggah JPG/PNG/WebP maks 5MB'}
					</p>
					{#if proofPreviewUrl && proofFile}
						<div class="mt-2 overflow-hidden rounded-xl border border-slate-200 bg-white">
							<img src={proofPreviewUrl} alt={`Pratinjau bukti ${proofFile.name}`} class="max-h-56 w-full object-contain" />
							<p class="border-t border-slate-100 px-3 py-1.5 text-[11px] text-slate-500">{proofFile.name} · {(proofFile.size / 1024).toFixed(1)} KB — belum terkirim, tekan “Unggah bukti”.</p>
						</div>
					{/if}
					<label class="mt-2 block text-xs font-bold text-slate-700" for="path-proof">Pilih gambar bukti{payment.proofFileId ? ' (unggah ulang dimungkinkan selama menunggu)' : ''}</label>
					<input
						id="path-proof"
						type="file"
						accept="image/jpeg,image/png,image/webp"
						class="mt-1 block w-full text-xs"
						onchange={(e) => handleProofPick(e.currentTarget.files?.[0])}
					/>
					{#if proofError}<p role="alert" class="mt-1 text-xs font-semibold text-red-600">{proofError}</p>{/if}
					<button
						class="min-h-11 mt-2 rounded-xl bg-blue-600 px-3 py-1.5 text-xs font-bold text-white disabled:opacity-60"
						disabled={!proofFile || proofUploading}
						onclick={handleProofUpload}
					>
						{proofUploading ? 'Mengunggah…' : 'Unggah bukti'}
					</button>
				</div>
			{/if}
			{#if formError}<p role="alert" class="mt-2 text-sm text-red-600">{formError}</p>{/if}
			<div class="mt-3 flex gap-2">
				<button class="min-h-11 rounded-xl border px-3 py-1 text-sm" onclick={checkStatus}>Cek status</button>
				<button class="min-h-11 rounded-xl border border-red-300 px-3 py-1 text-sm text-red-600" onclick={handleCancel}>Batalkan antrean</button>
			</div>
		</div>
	{:else}
		<p class="mt-4 text-sm">Status: {payment.status}. <a class="underline" href={`/user/paths/${pathId}`}>Kembali ke Path</a></p>
	{/if}
{/if}
