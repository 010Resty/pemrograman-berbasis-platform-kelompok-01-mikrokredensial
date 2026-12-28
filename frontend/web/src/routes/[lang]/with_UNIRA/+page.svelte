<script lang="ts">
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import Logo from '$lib/components/Logo.svelte';
	import { uniraLogo } from '$lib/assets/logo';
	import { toast } from '$lib/stores/toast.svelte';
	import { t } from '$lib/i18n/index';
	import { lp, type Locale } from '$lib/i18n/locale';
	import { homeFor, loginWithUniraBackend } from '$lib/stores/auth.svelte';

	const lang: Locale = $derived(page.params.lang === 'en' ? 'en' : 'id');

	let showPassword = $state(false);
	let nim = $state('');
	let password = $state('');
	let isLoading = $state(false);
	let errorMessage = $state('');

	const returnTo = $derived.by(() => {
		const raw = page.url.searchParams.get('returnTo');
		if (!raw || !/^\/(id|en)\/patungan\//.test(raw)) return null;
		if (raw.startsWith('//') || raw.includes('://') || raw.includes('\\')) return null;
		return raw;
	});

	function togglePassword() {
		showPassword = !showPassword;
	}

	/**
	 * Login with UNIRA via backend Aristoteles (POST /api/v1/auth/unira/login).
	 * Frontend tidak pernah memanggil api.unira.ac.id langsung.
	 */
	async function handleSubmit(event: Event) {
		event.preventDefault();
		errorMessage = '';
		// Normalisasi: buang spasi (copy-paste dari KTM sering membawa spasi).
		const cleanNim = nim.trim().replace(/\s+/g, '');
		if (!cleanNim || !password) {
			errorMessage = t(lang, 'unira.errRequired');
			toast.error(errorMessage);
			return;
		}
		if (!/^\d+$/.test(cleanNim) || cleanNim.length < 8 || cleanNim.length > 15) {
			errorMessage = t(lang, 'unira.errFormat');
			toast.error(errorMessage);
			return;
		}
		isLoading = true;
		try {
			const result = await loginWithUniraBackend(cleanNim, password, true);
			if (!result.ok) {
				errorMessage = result.error;
				toast.error(errorMessage);
				return;
			}
			await goto(returnTo ?? homeFor(result.user.role));
		} finally {
			isLoading = false;
		}
	}
</script>

<svelte:head>
	<title>{t(lang, 'unira.pageTitle')}</title>
	<meta
		name="description"
		content={t(lang, 'unira.pageDesc')}
	/>
</svelte:head>

<main class="min-h-dvh bg-white lg:grid lg:grid-cols-[1.05fr_1fr]">
	<!-- Panel kiri (desktop): tipografi + geometri CSS, tanpa gambar -->
	<section aria-label={t(lang, 'unira.badge')} class="relative hidden overflow-hidden bg-abyss text-white lg:flex lg:flex-col">
		<div class="pointer-events-none absolute inset-0" aria-hidden="true">
			<div class="absolute inset-0 bg-[radial-gradient(rgba(255,255,255,0.12)_1.2px,transparent_1.2px)] bg-[size:22px_22px] opacity-70 [mask-image:radial-gradient(ellipse_80%_60%_at_50%_15%,black,transparent)]"></div>
			<div class="absolute top-24 -right-14 h-52 w-52 rotate-12 rounded-[2.5rem] border border-white/10"></div>
			<div class="absolute top-64 -right-6 h-28 w-28 -rotate-12 rounded-[1.75rem] border border-teal/25"></div>
			<p class="absolute -right-3 -bottom-8 font-heading text-[10rem] leading-none font-extrabold tracking-tight text-white/[0.05] select-none xl:text-[13rem]">UNIRA</p>
		</div>

		<div class="relative flex items-center gap-4 p-9 xl:p-12">
			<div class="flex items-center gap-3">
				<Logo size="md" showText={false} />
				<div>
					<span class="block font-heading text-lg leading-tight font-extrabold tracking-tight">Aristoteles</span>
					<span class="block text-xs font-medium text-blue-200">Platform Mikrokredensial</span>
				</div>
			</div>
			<div class="h-10 w-px bg-white/25" aria-hidden="true"></div>
			<img
				src={uniraLogo}
				alt="Logo Universitas Madura"
				class="h-12 w-12 rounded-xl bg-white object-cover ring-1 ring-white/30"
			/>
		</div>

		<h1 class="sr-only">{t(lang, 'unira.h1')}</h1>

		<div class="relative mt-auto p-9 xl:p-12">
			<div aria-hidden="true" class="animate-rise" style="animation-delay:150ms">
				<p class="inline-flex items-center gap-1.5 rounded-full border border-white/20 bg-white/10 px-3.5 py-1.5 font-heading text-xs font-bold tracking-wider text-ice uppercase">
					<i class="fa-solid fa-building-columns"></i>
					{t(lang, 'unira.badge')}
				</p>
				<p class="mt-5 max-w-md font-heading text-4xl leading-[1.08] font-extrabold tracking-tight xl:text-5xl">
					{t(lang, 'unira.h1')}<span class="text-teal">.</span>
				</p>
				<p class="mt-4 max-w-md text-base leading-relaxed text-blue-100">
					{t(lang, 'unira.sub')}
				</p>

				<!-- Diagram alur mini: penanda Learning Path (murni CSS, dekoratif) -->
				<div class="mt-8 flex items-center gap-2">
					<span class="flex h-9 w-9 items-center justify-center rounded-lg bg-blue-600 text-[11px] font-extrabold text-white">01</span>
					<span class="h-px w-9 bg-white/40"></span>
					<span class="flex h-9 w-9 items-center justify-center rounded-lg bg-violet-500 text-[11px] font-extrabold text-white">02</span>
					<span class="h-px w-9 bg-white/40"></span>
					<span class="flex h-9 w-9 items-center justify-center rounded-lg bg-amber-400 text-[11px] font-extrabold text-slate-900">03</span>
					<span class="h-px w-9 bg-white/40"></span>
					<span class="flex h-9 w-9 items-center justify-center rounded-lg bg-teal text-[11px] font-extrabold text-white"><i class="fa-solid fa-flag-checkered"></i></span>
				</div>

				<div class="mt-8 grid max-w-md grid-cols-2 gap-3">
					<div class="flex items-center gap-2.5 rounded-2xl border border-white/15 bg-white/10 px-4 py-3">
						<i class="fa-solid fa-shield-halved text-teal"></i>
						<span class="text-sm font-semibold text-blue-50">{t(lang, 'unira.secure')}</span>
					</div>
					<div class="flex items-center gap-2.5 rounded-2xl border border-white/15 bg-white/10 px-4 py-3">
						<i class="fa-solid fa-certificate text-teal"></i>
						<span class="text-sm font-semibold text-blue-50">{t(lang, 'unira.verified')}</span>
					</div>
				</div>
			</div>
		</div>
	</section>

	<!-- Panel formulir kanan -->
	<section aria-label={t(lang, 'unira.badge')} class="flex min-h-dvh flex-col bg-surface lg:min-h-0">
		<div class="mx-auto flex w-full max-w-md flex-1 flex-col justify-center px-6 py-10 sm:px-8">
			<!-- Branding versi mobile (panel kiri hanya tampil di desktop) -->
			<div class="mb-8 flex animate-rise items-center gap-3 lg:hidden">
				<Logo size="md" showText={false} />
				<div>
					<span class="block font-heading text-base leading-tight font-extrabold tracking-tight text-navy">Aristoteles</span>
					<span class="block text-xs font-medium text-slate-500">Platform Mikrokredensial</span>
				</div>
				<div class="h-9 w-px bg-mist" aria-hidden="true"></div>
				<img
					src={uniraLogo}
					alt="Logo Universitas Madura"
					class="h-11 w-11 rounded-xl object-cover ring-1 ring-mist"
				/>
			</div>

			<div class="animate-rise" style="animation-delay:80ms">
				<p class="inline-flex items-center gap-1.5 rounded-full border border-royal/20 bg-ice px-3.5 py-1.5 font-heading text-xs font-bold tracking-wider text-royal uppercase">
					<i class="fa-solid fa-building-columns" aria-hidden="true"></i>
					{t(lang, 'unira.badge')}
				</p>
				<h2 class="mt-4 font-heading text-2xl font-extrabold tracking-tight text-navy sm:text-3xl">
					{t(lang, 'unira.h1')}
				</h2>
				<p class="mt-2 text-sm leading-relaxed text-slate-500 sm:text-base">
					{t(lang, 'unira.sub')}
				</p>
			</div>

			<!-- novalidate: validasi format NIM diatur manual di handleSubmit
			     agar pesannya jelas (bahasa ID/EN), bukan bubble bawaan browser. -->
			<form class="mt-7 animate-rise space-y-4" style="animation-delay:160ms" onsubmit={handleSubmit} novalidate>
				{#if errorMessage}
					<p
						id="unira-error"
						role="alert"
						class="flex items-start gap-2.5 rounded-2xl border border-red-200 bg-red-50 px-4 py-3 text-sm font-semibold text-red-700"
					>
						<i class="fa-solid fa-circle-exclamation mt-0.5 shrink-0" aria-hidden="true"></i>
						<span>{errorMessage}</span>
					</p>
				{/if}

				<!-- NIM Input -->
				<div>
					<label for="nim" class="mb-1.5 block text-sm font-semibold text-navy">
						{t(lang, 'unira.nimLabel')}
					</label>
					<div class="group flex h-[52px] items-center gap-3 rounded-2xl border border-mist bg-white px-4 shadow-sm shadow-navy/5 transition-all focus-within:border-royal focus-within:ring-4 focus-within:ring-royal/15">
						<i class="fa-solid fa-id-card shrink-0 text-slate-400 transition-colors group-focus-within:text-royal" aria-hidden="true"></i>
						<input
							id="nim"
							name="nim"
							type="text"
							placeholder={t(lang, 'unira.nimPh')}
							bind:value={nim}
							required
							disabled={isLoading}
							inputmode="numeric"
							autocomplete="username"
							maxlength={15}
							aria-invalid={errorMessage ? true : undefined}
							aria-describedby={errorMessage ? 'unira-error' : undefined}
							class="min-w-0 flex-1 bg-transparent text-base text-navy outline-none placeholder:text-slate-400 disabled:opacity-60 sm:text-sm"
						/>
					</div>
				</div>

				<!-- Password Input -->
				<div>
					<div class="mb-1.5 flex items-center justify-between gap-3">
						<label for="unira-password" class="block text-sm font-semibold text-navy">
							{t(lang, 'unira.passLabel')}
						</label>
						<a
							href={lp(lang, '/login')}
							class="inline-flex min-h-11 items-center rounded-xl px-1 text-xs font-bold text-royal transition-colors hover:text-royal-hover hover:underline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-royal"
						>
							{t(lang, 'unira.forgot')}
						</a>
					</div>
					<div class="group flex h-[52px] items-center gap-3 rounded-2xl border border-mist bg-white px-4 shadow-sm shadow-navy/5 transition-all focus-within:border-royal focus-within:ring-4 focus-within:ring-royal/15">
						<i class="fa-solid fa-lock shrink-0 text-slate-400 transition-colors group-focus-within:text-royal" aria-hidden="true"></i>
						<input
							id="unira-password"
							name="password"
							type={showPassword ? 'text' : 'password'}
							placeholder={t(lang, 'unira.passPh')}
							bind:value={password}
							required
							disabled={isLoading}
							autocomplete="current-password"
							aria-invalid={errorMessage ? true : undefined}
							aria-describedby={errorMessage ? 'unira-error' : undefined}
							class="min-w-0 flex-1 bg-transparent text-base text-navy outline-none placeholder:text-slate-400 disabled:opacity-60 sm:text-sm"
						/>
						<button
							type="button"
							aria-label={showPassword ? t(lang, 'unira.hidePw') : t(lang, 'unira.showPw')}
							aria-pressed={showPassword}
							disabled={isLoading}
							onclick={togglePassword}
							class="-mr-2 flex min-h-11 min-w-11 shrink-0 items-center justify-center rounded-xl text-slate-400 transition-colors hover:bg-ice hover:text-royal focus-visible:outline-2 focus-visible:outline-royal disabled:opacity-60"
						>
							<i class="fa-solid {showPassword ? 'fa-eye-slash' : 'fa-eye'}" aria-hidden="true"></i>
						</button>
					</div>
				</div>

				<!-- Submit Button -->
				<button
					type="submit"
					disabled={isLoading}
					class="min-h-11 group flex h-[52px] w-full items-center justify-center gap-2 rounded-xl bg-gradient-to-r from-royal to-primary px-6 font-heading text-sm font-bold text-white shadow-lg shadow-royal/25 transition-all duration-200 hover:-translate-y-0.5 hover:shadow-xl hover:shadow-royal/30 focus-visible:ring-4 focus-visible:ring-royal/30 focus-visible:outline-none active:translate-y-0 disabled:cursor-not-allowed disabled:opacity-70 disabled:shadow-none disabled:hover:translate-y-0"
				>
					{#if isLoading}
						<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i>
						<span>{t(lang, 'unira.submitting')}</span>
					{:else}
						<span>{t(lang, 'unira.submit')}</span>
						<i class="fa-solid fa-arrow-right transition-transform duration-200 group-hover:translate-x-0.5" aria-hidden="true"></i>
					{/if}
				</button>

				<!-- Divider -->
				<div class="flex items-center gap-3" aria-hidden="true">
					<div class="h-px flex-1 bg-mist"></div>
					<span class="text-xs font-bold tracking-wider text-slate-400 uppercase">{t(lang, 'unira.or')}</span>
					<div class="h-px flex-1 bg-mist"></div>
				</div>

				<!-- Alternative Login Button -->
				<a
					href={lp(lang, '/login')}
					class="min-h-11 flex h-[50px] w-full items-center justify-center gap-2 rounded-xl border border-mist bg-white px-6 text-sm font-bold text-navy transition-all duration-200 hover:border-royal/40 hover:bg-ice/60 focus-visible:ring-4 focus-visible:ring-royal/20 focus-visible:outline-none active:scale-[0.99]"
				>
					<i class="fa-solid fa-graduation-cap text-royal" aria-hidden="true"></i>
					<span>{t(lang, 'unira.altLogin')}</span>
				</a>
			</form>

			<div class="mt-6 flex animate-rise flex-wrap items-center justify-center gap-x-4 gap-y-1.5 text-xs font-semibold text-slate-500" style="animation-delay:240ms">
				<span class="flex items-center gap-1.5">
					<i class="fa-solid fa-shield-halved text-teal-600" aria-hidden="true"></i>
					{t(lang, 'unira.secure')}
				</span>
				<span class="flex items-center gap-1.5">
					<i class="fa-solid fa-certificate text-teal-600" aria-hidden="true"></i>
					{t(lang, 'unira.verified')}
				</span>
			</div>

			<div class="mt-8 animate-rise text-center" style="animation-delay:300ms">
				<a
					href={lp(lang, '/')}
					class="inline-flex min-h-11 items-center gap-2 rounded-lg px-3 text-sm font-bold text-navy/70 transition-colors hover:text-royal focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-royal"
				>
					<i class="fa-solid fa-arrow-left" aria-hidden="true"></i>
					{t(lang, 'unira.back')}
				</a>
				<p class="mt-1 text-xs text-slate-500">&copy; 2026 Aristoteles Platform Mikrokredensial. {t(lang, 'unira.rights')}</p>
			</div>
		</div>
	</section>
</main>
