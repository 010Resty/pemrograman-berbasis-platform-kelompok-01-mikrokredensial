<!-- Panel pengajuan penerbitan kursus (portal instruktur).
  Tampil hanya untuk kursus draft di mode server:
  - belum mengajukan → form minta diterbitkan (+ catatan opsional);
  - pending → status menunggu;
  - ditolak → alasan admin + ajukan ulang;
  - disetujui → kursus terbit (panel hilang, badge Terbit yang tampil).
  Keputusan yang baru dibaca otomatis ditandai dibaca agar bell bersih. -->
<script lang="ts">
	import {
		fetchMyPublishRequests,
		markPublishRequestsSeen,
		requestCoursePublish,
		type PublishRequest
	} from '$lib/api/publish-requests';
	import { toast } from '$lib/stores/toast.svelte';

	interface Props {
		courseId: number;
		courseStatus: string | undefined;
	}

	let { courseId, courseStatus }: Props = $props();

	let loading = $state(true);
	let requests = $state<PublishRequest[]>([]);
	let note = $state('');
	let busy = $state(false);
	let formError = $state('');

	const latest = $derived(
		requests.filter((r) => r.courseId === courseId).sort((a, b) => b.id - a.id)[0] ?? null
	);

	async function load() {
		loading = true;
		try {
			requests = await fetchMyPublishRequests();
		} catch {
			requests = [];
		} finally {
			loading = false;
		}
	}

	$effect(() => {
		courseId;
		note = '';
		formError = '';
		void load();
	});

	// Keputusan yang baru terlihat langsung ditandai dibaca (bell ikut bersih).
	$effect(() => {
		const l = latest;
		if (!l || l.status === 'pending' || l.seenAt) return;
		void markPublishRequestsSeen()
			.then(() => {
				window.dispatchEvent(new CustomEvent('instruktur:notif-refresh'));
				return load();
			})
			.catch(() => {});
	});

	async function handleRequest() {
		formError = '';
		const trimmed = note.trim();
		if (trimmed.length > 0 && trimmed.length < 3) {
			formError = 'Catatan minimal 3 karakter (atau kosongkan).';
			return;
		}
		busy = true;
		try {
			await requestCoursePublish(courseId, trimmed ? { note: trimmed } : {});
			toast.success('Pengajuan terkirim, menunggu persetujuan admin.');
			note = '';
			window.dispatchEvent(new CustomEvent('instruktur:notif-refresh'));
			await load();
		} catch (e) {
			formError = e instanceof Error ? e.message : 'Gagal mengirim pengajuan.';
		} finally {
			busy = false;
		}
	}
</script>

{#if courseStatus === 'draft'}
	{#if loading}
		<p class="rounded-2xl border border-slate-200 bg-white p-4 text-xs text-slate-500" role="status">
			Memuat status pengajuan penerbitan…
		</p>
	{:else if latest?.status === 'pending'}
		<div class="rounded-2xl border border-amber-200 bg-amber-50 p-4" role="status">
			<p class="flex items-center gap-2 text-sm font-bold text-amber-800">
				<i class="fa-solid fa-hourglass-half" aria-hidden="true"></i> Menunggu persetujuan admin
			</p>
			<p class="mt-1 text-xs text-amber-700">
				Pengajuanmu sedang antre. Kursus terbit otomatis begitu admin menyetujui.
				{#if latest.note}Catatanmu: “{latest.note}”.{/if}
			</p>
		</div>
	{:else if latest?.status === 'rejected'}
		<div class="rounded-2xl border border-red-200 bg-red-50 p-4">
			<p class="flex items-center gap-2 text-sm font-bold text-red-800">
				<i class="fa-solid fa-circle-xmark" aria-hidden="true"></i> Pengajuan ditolak admin
			</p>
			{#if latest.decidedNote}
				<p class="mt-1 text-xs text-red-700">Alasan: “{latest.decidedNote}”</p>
			{/if}
			<p class="mt-1 text-xs text-red-600">Perbaiki kursusmu, lalu ajukan ulang di bawah.</p>
			<label for="repub-note" class="mb-1 mt-3 block text-xs font-bold text-slate-700">
				Catatan untuk admin <span class="font-normal text-slate-400">(opsional)</span>
			</label>
			<textarea
				id="repub-note"
				rows="2"
				bind:value={note}
				placeholder="cth. Kuis penutup modul 3 sudah ditambahkan."
				class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-sm focus:border-red-400 focus:outline-2 focus:outline-red-500"
			></textarea>
			{#if formError}
				<p class="mt-1 text-xs font-medium text-red-600" role="alert">{formError}</p>
			{/if}
			<button
				type="button"
				disabled={busy}
				onclick={() => void handleRequest()}
				class="mt-2 inline-flex min-h-11 items-center gap-1.5 rounded-xl bg-slate-900 px-4 py-2 text-xs font-bold text-white transition-colors hover:bg-slate-700 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-slate-900"
			>
				{#if busy}<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Mengirim…{:else}<i class="fa-solid fa-paper-plane" aria-hidden="true"></i> Ajukan ulang{/if}
			</button>
		</div>
	{:else}
		<div class="rounded-2xl border border-blue-200 bg-blue-50/60 p-4">
			<p class="flex items-center gap-2 text-sm font-bold text-slate-900">
				<i class="fa-solid fa-rocket text-blue-600" aria-hidden="true"></i> Siap diterbitkan?
			</p>
			<p class="mt-1 text-xs text-slate-600">
				Materi sudah lengkap? Minta admin menerbitkan kursus ini. Kursus terbit otomatis begitu
				disetujui.
			</p>
			<label for="pub-note" class="mb-1 mt-3 block text-xs font-bold text-slate-700">
				Catatan untuk admin <span class="font-normal text-slate-400">(opsional)</span>
			</label>
			<textarea
				id="pub-note"
				rows="2"
				bind:value={note}
				placeholder="cth. 5 modul + kuis sudah lengkap, siap direview."
				class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600"
			></textarea>
			{#if formError}
				<p class="mt-1 text-xs font-medium text-red-600" role="alert">{formError}</p>
			{/if}
			<button
				type="button"
				disabled={busy}
				onclick={() => void handleRequest()}
				class="mt-2 inline-flex min-h-11 items-center gap-1.5 rounded-xl bg-blue-600 px-4 py-2 text-xs font-bold text-white transition-colors hover:bg-blue-700 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-blue-600"
			>
				{#if busy}<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Mengirim…{:else}<i class="fa-solid fa-paper-plane" aria-hidden="true"></i> Minta diterbitkan{/if}
			</button>
		</div>
	{/if}
{/if}
