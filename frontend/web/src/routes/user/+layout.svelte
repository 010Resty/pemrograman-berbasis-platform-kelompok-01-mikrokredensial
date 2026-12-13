<script lang="ts">
	import { page } from '$app/state';
	import { browser } from '$app/environment';
	import { goto } from '$app/navigation';
	import Logo from '$lib/components/Logo.svelte';
	import Sidebar, { type NavItem } from '$lib/components/Sidebar.svelte';
	import { getCurrentUser, homeFor, logout, verifySession } from '$lib/stores/auth.svelte';
	import { clearInstructorCourseCaches } from '$lib/stores/instructor-courses.svelte';
	import { fetchMyCertificates, fetchMyEnrollments } from '$lib/api/progress';
	import type { MyCertificate, MyEnrollment } from '$lib/api/progress';
	import { fetchMyPayments } from '$lib/api/payments';
	import { cachedGet } from '$lib/api/cache';
	import type { MyPaymentListItem } from '$lib/api/payments';
	import { fetchMyPatunganGroups } from '$lib/api/patungan';
	import type { PatunganGroupSummary } from '$lib/api/patungan';
	import { fileUrl } from '$lib/api/courses';
	import { syncEnrollmentsFromServer } from '$lib/stores/enrollment.svelte';
	import { untrack } from 'svelte';
	import { useBadgePolling } from '$lib/stores/badge-poll.svelte';

	let { children } = $props();

	// Guard portal student: sesi diverifikasi ke server (/me), peran dari server.
	// `started` + `untrack`: verifySession membaca $state (via loadSession);
	// tanpa ini $effect berlangganan ulang dan memicu loop /me tanpa henti.
	let phase = $state<'checking' | 'ready' | 'down'>('checking');
	let started = false;

	$effect(() => {
		if (!browser || started) return;
		started = true;
		untrack(() => void runVerify());
	});

	// Badge sidebar dari backend (bukan angka contoh): jumlah kursus diikuti
	// + sertifikat terbit milik sendiri. Gagal dimuat = badge disembunyikan,
	// halaman konten yang menampilkan error + retry.

	let courseBadge = $state<string | undefined>(undefined);
	let certBadge = $state<string | undefined>(undefined);
	let badgesStarted = false;
	let myEnrollments = $state<MyEnrollment[]>([]);
	let myIssuedCerts = $state<MyCertificate[]>([]);
	let pendingPayments = $state(0);
	let rejectedPayments = $state(0);
	let pendingSample = $state<MyPaymentListItem[]>([]);
	let rejectedSample = $state<MyPaymentListItem[]>([]);
	let patunganInvites = $state<PatunganGroupSummary[]>([]);
	let patunganDues = $state<PatunganGroupSummary[]>([]);
	let refreshing = false;

	async function loadBadges(): Promise<void> {
		if (refreshing) return;
		refreshing = true;
		// Badge bell boleh basi ≤45 dtk (disegarkan tiap navigasi/fokus/60 dtk).
		// JANGAN dipakai untuk polling status bayar / akses / progres.
		const BELL_MS = 45_000;
		try {
			const [enrollments, certs, pending, rejected, patungan] = await Promise.all([
				cachedGet('bell:user:enrollments', BELL_MS, () => fetchMyEnrollments()),
				cachedGet('bell:user:certs', BELL_MS, () => fetchMyCertificates()),
				cachedGet('bell:user:pending', BELL_MS, () => fetchMyPayments({ status: 'menunggu', limit: 3 })),
				// Hanya penolakan yang belum dibaca — yang sudah dibuka hilang dari bell.
				cachedGet('bell:user:rejected', BELL_MS, () => fetchMyPayments({ status: 'ditolak', unseen: true, limit: 3 })),
				cachedGet('bell:user:patungan', BELL_MS, () =>
					fetchMyPatunganGroups().catch((): PatunganGroupSummary[] => [])
				)
			]);
			myEnrollments = enrollments;
			myIssuedCerts = certs.filter((c) => c.status === 'issued');
			// Undangan patungan pending + iuran patungan yang belum dibayar (grup pending).
			patunganInvites = patungan.filter((g) => g.status === 'pending' && g.inviteStatus === 'pending');
			patunganDues = patungan.filter(
				(g) => g.status === 'pending' && g.inviteStatus === 'accepted' && g.myPaymentStatus === 'unpaid'
			);
			pendingPayments = pending.total;
			rejectedPayments = rejected.total;
			pendingSample = pending.items;
			rejectedSample = rejected.items;
			courseBadge = String(myEnrollments.length);
			certBadge = String(myIssuedCerts.length);
			// Gerbang materi (ownedCourses) ikut kebenaran server yang sama.
			void syncEnrollmentsFromServer(enrollments);
		} catch {
			// Abaikan: navigasi tetap jalan tanpa badge.
		} finally {
			refreshing = false;
		}
	}

	$effect(() => {
		if (!browser || badgesStarted) return;
		badgesStarted = true;
		untrack(() => void loadBadges());
	});

	// Realtime tanpa push server: refresh saat pindah halaman, tab kembali
	// fokus/visible, + interval 60 dtk. GET didedup di backend.ts.
	$effect(() => {
		if (!browser) return;
		const path = page.url.pathname;
		if (!badgesStarted || phase !== 'ready') return;
		untrack(() => void loadBadges());
		void path;
	});

	// Keputusan yang baru dibaca di halaman pembayaran langsung
	// menyegarkan bell tanpa menunggu interval/navigasi.
	useBadgePolling({
		load: () => void loadBadges(),
		isReady: () => phase === 'ready',
		eventName: 'user:notif-refresh'
	});

	async function runVerify(): Promise<void> {
		phase = 'checking';
		const res = await verifySession();
		if (res.ok) {
			if (res.session.role !== 'student') {
				goto(homeFor(res.session.role));
				return;
			}
			phase = 'ready';
			return;
		}
		if (res.reason === 'backend-down') {
			phase = 'down';
			return;
		}
		goto('/login');
	}

	function handleLogout() {
		clearInstructorCourseCaches();
		logout();
	}

	let sidebarOpen = $state(false);
	let isCollapsed = $state(false);
	let showProfileMenu = $state(false);
	let showNotifMenu = $state(false);

	// Notifikasi jujur dari backend (tanpa tabel notifikasi khusus):
	// - pembayaran menunggu verifikasi (hilang saat diputus admin)
	// - pembayaran ditolak yang belum dibaca (hilang saat dibuka di halaman pembayaran)
	// - undangan patungan pending (hilang saat diterima/ditolak)
	// - iuran patungan belum dibayar (hilang saat iuran dibuat)
	// Kursus aktif & sertifikat terbit bersifat permanen sehingga tidak masuk
	// bell (tetap terlihat sebagai badge sidebar) agar tidak menumpuk.
	// Bell menyala hanya bila ada info (>0); gagal fetch = badge hilang.
	const notifCount = $derived(
		(pendingPayments > 0 ? 1 : 0) +
			(rejectedPayments > 0 ? 1 : 0) +
			(patunganInvites.length > 0 ? 1 : 0) +
			(patunganDues.length > 0 ? 1 : 0)
	);
	const notifLabel = $derived(
		notifCount > 0 ? `${notifCount} informasi penting — buka Notifikasi` : 'Notifikasi'
	);

	// Halaman materi (kursus/modul/materi) tampil full-frame:
	// sidebar utama + header disembunyikan, diganti sidebar modul di halaman itu sendiri.
	const isMaterialPage = $derived(
		/^\/user\/kursusku\/[^/]+\/[^/]+\/[^/]+/.test(page.url.pathname)
	);

	// Dropdown Promo: 3 halaman jenis (tanpa daftar kampanye agar tidak duplikat/generik).
	const promoTypeLinks: NavItem[] = [
		{ label: 'Flash Sale', icon: 'fa-bolt', href: '/user/promo/diskon' },
		{ label: 'Pilihan Unggulan', icon: 'fa-star', href: '/user/promo/kurasi' },
		{ label: 'Promo Patungan', icon: 'fa-people-group', href: '/user/promo/patungan' }
	];
	const promoChildren = $derived<NavItem[]>(promoTypeLinks);

	// Menu utama sesuai kebutuhan user
	const navItems = $derived<NavItem[]>([
		{
			label: 'Belajar',
			icon: 'fa-graduation-cap',
			href: '/user',
			children: [
				{ label: 'Dashboard', icon: 'fa-house', href: '/user' },
				{ label: 'Kursusku', icon: 'fa-book-open', href: '/user/kursusku', badge: courseBadge },
				{ label: 'Learning Path', icon: 'fa-route', href: '/user/paths' },
				{ label: 'Semua Kursus', icon: 'fa-layer-group', href: '/user/semua-kursus' },
				{ label: 'Riwayat Pembayaran', icon: 'fa-money-bill-transfer', href: '/user/pembayaran', badge: pendingPayments > 0 ? String(pendingPayments) : undefined },
				{ label: 'Sertifikat', icon: 'fa-award', href: '/user/sertifikat', badge: certBadge }
			]
		},
		{
			label: 'Promo',
			icon: 'fa-tags',
			href: '/user/promo/diskon',
			collapsible: true,
			linkable: false,
			submenu: 'panel',
			children: promoChildren
		},
		{
			label: 'Akun',
			icon: 'fa-circle-user',
			href: '/user/profile',
			children: [{ label: 'Profil', icon: 'fa-user', href: '/user/profile' }]
		}
	]);

	function toggleProfileMenu() {
		showProfileMenu = !showProfileMenu;
		if (showProfileMenu) showNotifMenu = false;
	}

	function closeProfileMenu() {
		showProfileMenu = false;
	}

	function toggleNotifMenu() {
		showNotifMenu = !showNotifMenu;
		if (showNotifMenu) showProfileMenu = false;
	}

	function closeNotifMenu() {
		showNotifMenu = false;
	}

	function handleWindowKeydown(e: KeyboardEvent) {
		if (e.key === 'Escape') {
			closeProfileMenu();
			closeNotifMenu();
		}
	}

	// Profil dari sesi auth (bukan data dummy): nama/email milik akun yang login.
	const session = $derived(getCurrentUser());
	const displayName = $derived(session?.name ?? 'Pengguna');
	const displayEmail = $derived(session?.email ?? '');
	const displayInitials = $derived(
		(displayName.trim().split(/\s+/).map((w) => w[0]).slice(0, 2).join('') || 'PG').toUpperCase()
	);
	// Foto dari sesi (relatif server) → absolut backend; null = inisial.
	const avatarSrc = $derived(session?.avatarUrl ? fileUrl(session.avatarUrl) : null);
</script>

<svelte:head>
	<meta name="robots" content="noindex, nofollow" />
</svelte:head>

<svelte:window onkeydown={handleWindowKeydown} />

<!-- Skip link untuk keyboard / screen reader -->
<a
	href="#main-content"
	class="sr-only focus:not-sr-only focus:absolute focus:top-2 focus:left-2 focus:z-[60] focus:rounded-lg focus:bg-blue-600 focus:px-4 focus:py-2 focus:text-sm focus:font-semibold focus:text-white"
>
	Lewati ke konten utama
</a>

{#if phase === 'ready'}
	{#if isMaterialPage}
		<div class="min-h-screen bg-slate-50">
			<main id="main-content" tabindex="-1" class="focus:outline-none">
				{@render children()}
			</main>
		</div>
	{:else}
		<div class="grid min-h-screen grid-cols-1 bg-slate-50 lg:grid-cols-[auto_1fr]">
			<Sidebar
				{navItems}
				bind:sidebarOpen
				bind:isCollapsed
				onClose={() => (sidebarOpen = false)}
				onLogout={handleLogout}
				profileName={displayName}
				profileRole="Mahasiswa"
				profileAlt={`Foto profil ${displayName}`}
			profileAvatarUrl={avatarSrc}
			/>

	<!-- Main column -->
	<div class="flex min-w-0 min-h-0 flex-1 flex-col">
		<!-- Mobile Top Bar -->
		<div
			class="sticky top-0 z-30 flex h-16 items-center justify-between border-b border-slate-200 bg-white px-4 lg:hidden"
		>
			<button
				type="button"
				class="flex min-h-11 min-w-11 items-center justify-center rounded-lg p-2 text-slate-600 transition-colors hover:text-slate-900 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
				onclick={() => (sidebarOpen = !sidebarOpen)}
				aria-label={sidebarOpen ? 'Tutup sidebar' : 'Buka sidebar'}
				aria-expanded={sidebarOpen}
				aria-controls="sidebar"
			>
				<i class="fa-solid {sidebarOpen ? 'fa-xmark' : 'fa-bars'} text-lg" aria-hidden="true"></i>
			</button>
			<Logo size="sm" showText={true} textSize="md" />
			<a
				href="/user/pembayaran"
				class="relative flex min-h-11 min-w-11 items-center justify-center rounded-lg p-2 text-slate-400 transition-colors hover:text-slate-600 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
				aria-label={notifLabel}
			>
				<i class="fa-solid fa-bell text-lg" aria-hidden="true"></i>
				{#if notifCount > 0}
					<span class="absolute top-0.5 right-0.5 inline-flex min-h-5 min-w-5 items-center justify-center rounded-full bg-red-500 px-1 text-[10px] font-bold text-white" aria-hidden="true">{notifCount > 9 ? '9+' : notifCount}</span>
				{/if}
			</a>
		</div>

		<!-- Header: Search & Profile -->
		<header
			class="sticky top-0 z-20 border-b border-slate-200 bg-white/80 px-4 py-3 backdrop-blur-md sm:px-6 lg:px-8"
		>
			<div class="flex items-center justify-end gap-4">
				<!-- Right Section: Profile -->
				<div class="flex items-center gap-3">
					<!-- Notifikasi -->
					<div class="relative">
						<button
							type="button"
							class="relative flex min-h-11 min-w-11 items-center justify-center rounded-xl p-2.5 text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-600 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
							onclick={toggleNotifMenu}
							aria-label={notifLabel}
							aria-expanded={showNotifMenu}
							aria-haspopup="menu"
						>
							<i class="fa-solid fa-bell text-lg" aria-hidden="true"></i>
							{#if notifCount > 0}
								<span class="absolute top-1 right-1 inline-flex min-h-5 min-w-5 items-center justify-center rounded-full border-2 border-white bg-red-500 px-1 text-[10px] font-bold text-white" aria-hidden="true">{notifCount > 9 ? '9+' : notifCount}</span>
							{/if}
						</button>

						{#if showNotifMenu}
							<div
								role="menu"
								aria-label="Notifikasi"
								class="absolute top-full right-0 z-50 mt-2 w-80 overflow-hidden rounded-2xl border border-slate-200/60 bg-white shadow-xl"
							>
								<div class="flex items-center justify-between border-b border-slate-100 px-4 py-3">
									<div>
										<div class="text-sm font-semibold text-slate-800">Notifikasi</div>
										<div class="text-xs text-slate-500">Perlu perhatian Anda</div>
									</div>
									<button
										type="button"
										class="flex min-h-9 min-w-9 items-center justify-center rounded-lg p-2 text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-600 focus-visible:outline-2 focus-visible:outline-blue-600"
										onclick={() => void loadBadges()}
										aria-label="Muat ulang notifikasi"
										title="Muat ulang"
									>
										<i class="fa-solid fa-rotate-right text-xs" aria-hidden="true"></i>
									</button>
								</div>
								<div class="p-1.5" role="none">
									{#if pendingPayments > 0}
										{@const pp = pendingSample[0]}
										<a
											role="menuitem"
											href={pp
												? pp.pathId !== null && pp.pathId !== undefined
													? `/user/pembayaran/path/${pp.pathId}`
													: `/user/pembayaran/${pp.courseId}`
												: '/user/semua-kursus'}
											class="flex items-start gap-2.5 rounded-lg px-3 py-2 text-sm text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-900 focus-visible:outline-2 focus-visible:outline-blue-600"
											onclick={closeNotifMenu}
										>
											<i class="fa-solid fa-money-bill-transfer mt-0.5 w-4 text-center text-blue-500" aria-hidden="true"></i>
											<span>
												<span class="block font-semibold text-slate-800">{pendingPayments} pembayaran menunggu</span>
												<span class="block text-xs text-slate-500">{pp?.pathId !== null && pp?.pathId !== undefined ? `Paket Path #${pp.pathId}` : (pp?.courseTitle ?? 'Menunggu verifikasi admin')} — cek bukti bayar.</span>
											</span>
										</a>
									{/if}
									{#if rejectedPayments > 0}
										{@const rp = rejectedSample[0]}
										<a
											role="menuitem"
											href={rp
												? rp.pathId !== null && rp.pathId !== undefined
													? `/user/pembayaran/path/${rp.pathId}`
													: `/user/pembayaran/${rp.courseId}`
												: '/user/semua-kursus'}
											class="flex items-start gap-2.5 rounded-lg px-3 py-2 text-sm text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-900 focus-visible:outline-2 focus-visible:outline-blue-600"
											onclick={closeNotifMenu}
										>
											<i class="fa-solid fa-circle-exclamation mt-0.5 w-4 text-center text-red-500" aria-hidden="true"></i>
											<span>
												<span class="block font-semibold text-slate-800">{rejectedPayments} pembayaran ditolak</span>
												<span class="block text-xs text-slate-500">{rp?.rejectReason ?? (rp?.pathId !== null && rp?.pathId !== undefined ? `Paket Path #${rp.pathId}` : (rp?.courseTitle ?? 'Perlu perbaikan'))} — ajukan ulang.</span>
											</span>
										</a>
									{/if}
									{#if patunganInvites.length > 0}
										{@const inv = patunganInvites[0]!}
										<a
											role="menuitem"
											href={`/patungan/${inv.id}`}
											class="flex items-start gap-2.5 rounded-lg px-3 py-2 text-sm text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-900 focus-visible:outline-2 focus-visible:outline-blue-600"
											onclick={closeNotifMenu}
										>
											<i class="fa-solid fa-people-group mt-0.5 w-4 text-center text-teal" aria-hidden="true"></i>
											<span>
												<span class="block font-semibold text-slate-800">{patunganInvites.length} undangan patungan</span>
												<span class="block text-xs text-slate-500">{inv.courseTitle ?? 'Grup patungan'} — terima atau tolak undanganmu.</span>
											</span>
										</a>
									{/if}
									{#if patunganDues.length > 0}
										{@const due = patunganDues[0]!}
										<a
											role="menuitem"
											href={`/patungan/${due.id}`}
											class="flex items-start gap-2.5 rounded-lg px-3 py-2 text-sm text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-900 focus-visible:outline-2 focus-visible:outline-blue-600"
											onclick={closeNotifMenu}
										>
											<i class="fa-solid fa-hand-holding-dollar mt-0.5 w-4 text-center text-amber-500" aria-hidden="true"></i>
											<span>
												<span class="block font-semibold text-slate-800">{patunganDues.length} iuran patungan belum dibayar</span>
												<span class="block text-xs text-slate-500">{due.courseTitle ?? 'Grup patungan'} — bayar iuranmu.</span>
											</span>
										</a>
									{/if}
									{#if notifCount === 0}
										<p class="px-3 py-4 text-center text-xs text-slate-500">Semua beres, tidak ada yang perlu perhatian.</p>
									{/if}
									<a
										role="menuitem"
										href="/user/pembayaran"
										class="flex items-start gap-2.5 rounded-lg px-3 py-2 text-sm text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-900 focus-visible:outline-2 focus-visible:outline-blue-600"
										onclick={closeNotifMenu}
									>
										<i class="fa-solid fa-clock-rotate-left mt-0.5 w-4 text-center text-slate-400" aria-hidden="true"></i>
										<span>
											<span class="block font-semibold text-slate-800">Riwayat pembayaran</span>
											<span class="block text-xs text-slate-500">Lanjutkan yang menunggu atau lihat status.</span>
										</span>
									</a>
								</div>
							</div>
						{/if}
					</div>

					<!-- Profile Dropdown -->
					<div class="relative">
						<button
							type="button"
							class="flex items-center gap-2.5 rounded-xl p-1.5 pr-3 transition-colors hover:bg-slate-100 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
							onclick={toggleProfileMenu}
							aria-label={`Menu profil ${displayName}`}
							aria-expanded={showProfileMenu}
							aria-haspopup="menu"
						>
							<span
								class="flex h-9 w-9 items-center justify-center overflow-hidden rounded-full bg-gradient-to-br from-blue-500 to-indigo-600 text-sm font-bold text-white shadow-md"
								aria-hidden="true"
							>
								{#if avatarSrc}
									<img src={avatarSrc} alt="" class="h-full w-full object-cover" />
								{:else}
									{displayInitials}
								{/if}
							</span>
							<span class="hidden text-left sm:block">
								<span class="block text-sm leading-tight font-semibold text-slate-800"
									>{displayName}</span
								>
								<span class="block text-xs leading-tight text-slate-500">{displayEmail}</span>
							</span>
							<i class="fa-solid fa-chevron-down hidden text-xs text-slate-400 sm:block" aria-hidden="true"></i>
						</button>

						{#if showProfileMenu}
							<div
								role="menu"
								aria-label="Menu profil"
								class="absolute top-full right-0 z-50 mt-2 w-56 overflow-hidden rounded-2xl border border-slate-200/60 bg-white shadow-xl"
							>
								<div class="border-b border-slate-100 px-4 py-3">
									<div class="text-sm font-semibold text-slate-800">{displayName}</div>
									<div class="text-xs text-slate-500">{displayEmail}</div>
								</div>
								<div class="p-1.5" role="none">
									<a
										role="menuitem"
										href="/user/kursusku"
										class="flex items-center gap-2.5 rounded-lg px-3 py-2 text-sm text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-900 focus-visible:outline-2 focus-visible:outline-blue-600"
										onclick={closeProfileMenu}
									>
										<i class="fa-solid fa-book-open w-4 text-center text-slate-400" aria-hidden="true"></i>
										Kursusku
									</a>
									<a
										role="menuitem"
										href="/user/sertifikat"
										class="flex items-center gap-2.5 rounded-lg px-3 py-2 text-sm text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-900 focus-visible:outline-2 focus-visible:outline-blue-600"
										onclick={closeProfileMenu}
									>
										<i class="fa-solid fa-award w-4 text-center text-slate-400" aria-hidden="true"></i>
										Sertifikat
									</a>
									<a
										role="menuitem"
										href="/user/profile"
										class="flex items-center gap-2.5 rounded-lg px-3 py-2 text-sm text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-900 focus-visible:outline-2 focus-visible:outline-blue-600"
										onclick={closeProfileMenu}
									>
										<i class="fa-solid fa-user w-4 text-center text-slate-400" aria-hidden="true"></i>
										Profil Saya
									</a>
								</div>
								<div class="border-t border-slate-100 p-1.5">
									<a
										role="menuitem"
										href="/"
										class="flex items-center gap-2.5 rounded-lg px-3 py-2 text-sm text-red-600 transition-colors hover:bg-red-50 focus-visible:outline-2 focus-visible:outline-red-500"
										onclick={() => {
											handleLogout();
											closeProfileMenu();
										}}
									>
										<i class="fa-solid fa-right-from-bracket w-4 text-center" aria-hidden="true"></i>
										Keluar
									</a>
								</div>
							</div>
						{/if}
					</div>
				</div>
			</div>
		</header>

		<!-- Page Content -->
		<main id="main-content" tabindex="-1" class="min-h-0 flex-1 focus:outline-none">
			{@render children()}
		</main>
		</div>
	</div>
	{/if}
{:else}
	<div
		class="flex min-h-screen items-center justify-center bg-slate-50"
		role="status"
		aria-label={phase === 'down' ? 'Backend tidak tersedia' : 'Memeriksa sesi'}
	>
		{#if phase === 'down'}
			<div class="max-w-sm px-6 text-center">
				<p class="flex items-center justify-center gap-2 text-sm font-bold text-slate-700">
					<i class="fa-solid fa-triangle-exclamation text-amber-500" aria-hidden="true"></i>
					Backend tidak tersedia
				</p>
				<p class="mt-1 text-xs text-slate-500">
					Sesi Anda belum diverifikasi ke server. Periksa backend lalu coba lagi — Anda tidak
					dikeluarkan.
				</p>
				<button
					type="button"
					onclick={() => void runVerify()}
					class="mt-3 inline-flex items-center gap-2 rounded-xl bg-blue-600 px-4 py-2 text-xs font-bold text-white hover:bg-blue-700 focus-visible:outline-2 focus-visible:outline-blue-600"
				>
					<i class="fa-solid fa-rotate-right" aria-hidden="true"></i> Coba lagi
				</button>
			</div>
		{:else}
			<p class="flex items-center gap-2 text-sm font-semibold text-slate-500">
				<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Memeriksa sesi portal...
			</p>
		{/if}
	</div>
{/if}
