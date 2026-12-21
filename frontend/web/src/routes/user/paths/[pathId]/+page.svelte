<script lang="ts">
	import { onMount } from 'svelte';
	import { page } from '$app/state';
	import Breadcrumb from '$lib/components/ui/Breadcrumb.svelte';
	import EmptyState from '$lib/components/ui/EmptyState.svelte';
	import PageHeader from '$lib/components/ui/PageHeader.svelte';
	import PathRoadmap from '$lib/components/learning-path/PathRoadmap.svelte';
	import PathGroupChoice, {
		type GroupChoiceOption
	} from '$lib/components/learning-path/PathGroupChoice.svelte';
	import { computeLayers, nodeRoleOf } from '$lib/components/learning-path/pathLayout';
	import type { PathPreviewDetails } from '$lib/components/learning-path/types';
	import {
		claimPathCertificate,
		enrollPath,
		fetchBranchSelections,
		fetchPathAccess,
		fetchPathDetail,
		fetchPathProgress,
		leaveBranch,
		selectBranch,
		type PathEdge,
		type PathGroup,
		type PathNode,
		type PathOption,
		type PathSummary
	} from '$lib/api/learning-paths';
	import { fetchPublicCourses } from '$lib/api/courses';
	import { toast } from '$lib/stores/toast.svelte';

	const pathId = $derived(Number(page.params.pathId));

	let path = $state<PathSummary | null>(null);
	let nodes = $state<PathNode[]>([]);
	let edges = $state<PathEdge[]>([]);
	let groups = $state<PathGroup[]>([]);
	let options = $state<PathOption[]>([]);
	let courseTitles = $state(new Map<number, string>());
	let enrollmentId = $state<number | null>(null);
	let unlocked = $state<number[]>([]);
	let progresses = $state<Array<{ courseId: number; status: string }>>([]);
	let percent = $state(0);
	let selectedIds = $state<Set<number>>(new Set());
	let loading = $state(true);
	let loadError = $state('');
	let enrolling = $state(false);
	let busyOptionId = $state<number | null>(null);
	let claimingId = $state<number | null>(null);

	function formatIDR(n: number): string {
		if (!n) return 'GRATIS';
		return 'Rp' + n.toString().replace(/\B(?=(\d{3})+(?!\d))/g, '.');
	}

	const nodeById = $derived(new Map(nodes.map((n) => [n.id, n])));
	const incomingByNode = $derived(() => {
		const m = new Map<number, PathEdge[]>();
		for (const e of edges) {
			const list = m.get(e.toNodeId) ?? [];
			list.push(e);
			m.set(e.toNodeId, list);
		}
		return m;
	});
	const optionsByGroup = $derived(() => {
		const m = new Map<number, PathOption[]>();
		for (const o of options) {
			const list = m.get(o.groupId) ?? [];
			list.push(o);
			m.set(o.groupId, list);
		}
		return m;
	});
	const layers = $derived(() => computeLayers(nodes, edges));

	const progressByCourse = $derived(() => {
		const m = new Map<number, string>();
		for (const p of progresses) m.set(p.courseId, p.status);
		return m;
	});

	type CourseState = 'done' | 'open' | 'locked';
	function courseState(courseId: number): CourseState {
		if (progressByCourse().get(courseId) === 'completed') return 'done';
		if (unlocked.includes(courseId)) return 'open';
		return 'locked';
	}
	function courseStateText(s: CourseState): string {
		if (s === 'done') return 'Selesai';
		if (s === 'open') return 'Terbuka';
		return 'Terkunci';
	}
	function courseTitle(courseId: number): string {
		return courseTitles.get(courseId) ?? `Course #${courseId}`;
	}

	function layerNote(layer: PathNode[]): { icon: string; text: string; classes: string } | null {
		if (layer.length > 1) {
			const fromSets = layer.map((n) => new Set((incomingByNode().get(n.id) ?? []).map((e) => e.fromNodeId)));
			const common = [...fromSets[0]].filter((id) => fromSets.every((s) => s.has(id)));
			const kinds = new Set(
				layer.flatMap((n) => (incomingByNode().get(n.id) ?? []).map((e) => e.kind))
			);
			if (common.length === 1 && kinds.has('branch')) {
				const fromNode = nodeById.get(common[0]!);
				const opt = options.find(
					(o) => o.fromNodeId === common[0] && layer.some((n) => n.id === o.entryNodeId)
				);
				const grp = groups.find((g) => g.id === opt?.groupId);
				return {
					icon: 'fa-code-branch',
					text: `Pilihan${grp ? ` “${grp.title}”` : ''} setelah “${fromNode?.nodeKey ?? ''}” — boleh pilih lebih dari satu`,
					classes: 'border-violet-200 bg-violet-50 text-violet-700'
				};
			}
		}
		if (layer.length === 1) {
			const conv = (incomingByNode().get(layer[0].id) ?? []).filter((e) => e.kind === 'converge');
			if (conv.length > 0) {
				const dep = conv[0]?.dependency ?? 'ALL';
				return {
					icon: 'fa-arrow-right-to-bracket',
					text:
						dep === 'ANY'
							? 'Titik gabung — cukup salah satu selesai'
							: 'Titik gabung — lanjut setelah semuanya selesai',
					classes: 'border-emerald-200 bg-emerald-50 text-emerald-700'
				};
			}
		}
		return null;
	}

	function previewDetails(n: PathNode): PathPreviewDetails {
		const s = courseState(n.courseId);
		return {
			title: courseTitle(n.courseId),
			statusText:
				s === 'done'
					? 'Selesai'
					: s === 'open'
						? 'Terbuka — lanjutkan belajarmu'
						: 'Terkunci — selesaikan tahap sebelumnya',
			requiredText: n.isRequired ? 'Wajib diselesaikan' : 'Opsional',
			requiredOk: n.isRequired,
			role: nodeRoleOf(n, incomingByNode().get(n.id) ?? [])
		};
	}

	function groupOptions(g: PathGroup): GroupChoiceOption[] {
		return (optionsByGroup().get(g.id) ?? []).map((o) => {
			const nd = nodeById.get(o.entryNodeId);
			const cid = nd?.courseId ?? -1;
			return {
				id: o.id,
				title: o.title,
				courseLabel: nd ? `${nd.nodeKey} — ${courseTitle(cid)}` : `Course #${cid}`,
				statusText: nd ? courseStateText(courseState(cid)) : '—',
				selected: selectedIds.has(o.id)
			};
		});
	}

	async function load() {
		loading = true;
		loadError = '';
		try {
			const [detail, courseList] = await Promise.all([
				fetchPathDetail(pathId),
				fetchPublicCourses(100).catch(() => [] as Array<{ id: number; title: string }>)
			]);
			path = detail.path;
			nodes = detail.nodes;
			edges = detail.edges;
			groups = detail.groups;
			options = detail.options;
			courseTitles = new Map(courseList.map((c) => [c.id, c.title]));
			try {
				let access = await fetchPathAccess(pathId);
				if (!access.hasAccess || !access.enrollment) {
					const out = await enrollPath(pathId);
					enrollmentId = out.enrollmentId;
					toast.success(
						out.already ? 'Kamu sudah terdaftar di Path ini.' : 'Berhasil mendaftar Path. Selamat belajar!'
					);
					access = await fetchPathAccess(pathId);
					if (access.enrollment) enrollmentId = access.enrollment.id;
				} else {
					enrollmentId = access.enrollment.id;
				}
				unlocked = access.unlockedCourseIds ?? [];
			} catch (e) {
				toast.error(e instanceof Error ? e.message : 'Gagal mendaftar Path');
			}
			if (enrollmentId !== null) {
				const [prog, sel] = await Promise.all([
					fetchPathProgress(pathId),
					fetchBranchSelections(pathId, enrollmentId).catch(() => ({ selections: [] }))
				]);
				progresses = prog.progresses;
				percent = prog.percent;
				selectedIds = new Set(sel.selections.map((s) => s.optionId));
			}
		} catch (e) {
			loadError = e instanceof Error ? e.message : 'Gagal memuat Path';
		} finally {
			loading = false;
		}
	}

	onMount(load);

	async function handleEnroll() {
		enrolling = true;
		try {
			const out = await enrollPath(pathId);
			enrollmentId = out.enrollmentId;
			toast.success(
				out.already ? 'Kamu sudah terdaftar di Path ini.' : 'Berhasil mendaftar Path. Selamat belajar!'
			);
			await load();
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal mendaftar Path');
		} finally {
			enrolling = false;
		}
	}

	async function handlePick(optionId: number) {
		if (enrollmentId === null) return;
		busyOptionId = optionId;
		try {
			await selectBranch(pathId, enrollmentId, optionId);
			toast.success('Pilihan ditambahkan. Kamu boleh memilih lebih dari satu.');
			await load();
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal memilih cabang');
		} finally {
			busyOptionId = null;
		}
	}

	async function handleLeave(optionId: number) {
		if (enrollmentId === null) return;
		busyOptionId = optionId;
		try {
			await leaveBranch(pathId, enrollmentId, optionId);
			toast.success('Pilihan dibatalkan. Progres yang sudah ada tetap tersimpan.');
			await load();
		} catch (e) {
			const msg = e instanceof Error ? e.message : 'Gagal membatalkan pilihan';
			toast.error(
				/completed|BRANCH_LOCKED/i.test(msg)
					? 'Tidak bisa dibatalkan: sudah ada kursus yang selesai di pilihan ini.'
					: msg
			);
		} finally {
			busyOptionId = null;
		}
	}

	async function handleClaim(courseId: number) {
		if (enrollmentId === null) return;
		claimingId = courseId;
		try {
			const out = await claimPathCertificate(pathId, enrollmentId, courseId);
			toast.success(out.created ? 'Sertifikat kursus diterbitkan' : 'Sertifikat sudah ada');
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Belum memenuhi syarat sertifikat');
		} finally {
			claimingId = null;
		}
	}
</script>

<div class="page-wrap page-stack">
	<Breadcrumb items={[{ label: 'Learning Path', href: '/user/paths' }, { label: path?.title ?? `Path #${pathId}` }]} />

	{#if loading}
		<div class="animate-pulse space-y-3" aria-busy="true" aria-label="Memuat Path">
			<div class="h-8 w-64 rounded bg-slate-100"></div>
			<div class="h-40 rounded-2xl border border-slate-200 bg-white"></div>
			<div class="h-48 rounded-2xl border border-slate-200 bg-white"></div>
		</div>
	{:else if loadError || !path}
		<div class="rounded-2xl border border-red-200 bg-red-50 p-6 text-center" role="alert">
			<p class="text-sm font-bold text-red-700">Gagal memuat Path</p>
			<p class="mt-1 text-sm text-red-600">{loadError || 'Path tidak ditemukan'}</p>
			<button
				type="button"
				onclick={() => void load()}
				class="mt-3 inline-flex min-h-11 items-center gap-2 rounded-xl bg-red-600 px-4 py-2 text-sm font-bold text-white transition-colors hover:bg-red-700 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-red-600"
			>
				<i class="fa-solid fa-rotate-right" aria-hidden="true"></i> Coba lagi
			</button>
		</div>
	{:else}
		{@const price = path.priceNominal ?? 0}
		<PageHeader title={path.title} description={path.description ?? ''} eyebrow="Learning Path" />

		<!-- Ringkasan + progres -->
		<section class="rounded-2xl border border-slate-200 bg-white p-4 sm:p-5" aria-label="Ringkasan Path">
			<div class="flex flex-wrap items-center gap-3">
				{#if path.coverImage}
					<img
						src={path.coverImage}
						alt=""
						loading="lazy"
						class="h-20 w-32 shrink-0 rounded-xl border border-slate-200 object-cover"
					/>
				{/if}
				<div class="min-w-0 flex-1">
					<div class="flex flex-wrap items-center gap-2">
						<span
							class={`rounded-full px-2.5 py-0.5 text-xs font-bold ${price <= 0 ? 'bg-emerald-50 text-emerald-700' : 'bg-amber-50 text-amber-700'}`}
						>
							{path.priceLabel ?? formatIDR(price)}
						</span>
						<span class="text-xs font-semibold text-blue-700">{percent}% selesai</span>
					</div>
					<div
						class="mt-2 h-2.5 w-full overflow-hidden rounded-full bg-slate-100"
						role="progressbar"
						aria-valuenow={percent}
						aria-valuemin={0}
						aria-valuemax={100}
						aria-label="Progres Path"
					>
						<div class="h-full rounded-full bg-blue-600 transition-all" style={`width: ${percent}%`}></div>
					</div>
				</div>
			</div>
			<div class="mt-3 flex flex-wrap gap-2">
				{#if enrollmentId === null}
					<button
						type="button"
						disabled={enrolling}
						onclick={() => void handleEnroll()}
						class="inline-flex min-h-11 items-center gap-2 rounded-xl bg-slate-900 px-4 py-2 text-sm font-bold text-white transition-colors hover:bg-slate-700 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-900"
					>
						{#if enrolling}
							<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Mendaftar…
						{:else}
							<i class="fa-solid fa-user-plus" aria-hidden="true"></i> Daftar Path
						{/if}
					</button>
				{:else}
					<span
						class="inline-flex min-h-11 items-center gap-2 rounded-xl bg-emerald-50 px-4 py-2 text-sm font-bold text-emerald-700"
					>
						<i class="fa-solid fa-circle-check" aria-hidden="true"></i> Terdaftar
					</span>
				{/if}
				{#if price > 0}
					<a
						href={`/user/pembayaran/path/${pathId}`}
						class="inline-flex min-h-11 items-center gap-2 rounded-xl border border-emerald-600 px-4 py-2 text-sm font-bold text-emerald-700 transition-colors hover:bg-emerald-50 focus-visible:outline-2 focus-visible:outline-emerald-600"
					>
						<i class="fa-solid fa-tag" aria-hidden="true"></i> Beli paket sekali bayar
					</a>
				{/if}
			</div>
			<p class="mt-2 text-[11px] text-slate-500">
				Paket membuka seluruh kursus Path ini (termasuk semua pilihan) dalam satu pembayaran. Buka kursus
				dari tombol di bawah agar progresmu tercatat di Path ini.
			</p>
		</section>

		<!-- Alur belajar -->
		<section class="rounded-2xl border border-slate-200 bg-white p-4 sm:p-5" aria-label="Alur belajar">
			<h2 class="flex items-center gap-2 text-sm font-bold text-slate-900">
				<i class="fa-solid fa-diagram-project text-blue-600" aria-hidden="true"></i> Alur belajar
			</h2>
			<PathRoadmap layers={layers()} {edges} noteFor={layerNote} tone="preview" emptyText="Path ini belum punya isi.">
				{#snippet children(n)}
					{@const d = previewDetails(n)}
					{@const st = courseState(n.courseId)}
					<div
						class={`rounded-xl border-2 bg-white p-3 text-left ${st === 'locked' ? 'border-slate-200 bg-slate-50' : d.requiredOk ? 'border-blue-600 bg-blue-50/70 ring-1 ring-blue-600/30' : 'border-violet-300 bg-violet-50'}`}
					>
						<p class="flex items-center gap-1.5 text-sm font-extrabold text-slate-900">
							{#if st === 'done'}
								<i class="fa-solid fa-circle-check text-emerald-500" aria-hidden="true"></i>
							{:else if st === 'locked'}
								<i class="fa-solid fa-lock text-slate-400" aria-hidden="true"></i>
							{:else if d.role === 'branch-entry'}
								<i class="fa-solid fa-code-branch text-violet-500" aria-hidden="true"></i>
							{:else if d.role === 'converge'}
								<i class="fa-solid fa-arrow-right-to-bracket text-emerald-600" aria-hidden="true"></i>
							{:else if d.role === 'start'}
								<i class="fa-solid fa-play text-blue-600" aria-hidden="true"></i>
							{:else}
								<i class="fa-solid fa-book-open text-slate-400" aria-hidden="true"></i>
							{/if}
							<span class="truncate">{n.nodeKey}</span>
						</p>
						<p class="mt-0.5 truncate text-xs text-slate-600">{d.title}</p>
						<p
							class="mt-1 inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[11px] font-bold {st === 'done'
								? 'bg-emerald-100 text-emerald-700'
								: st === 'open'
									? 'bg-blue-100 text-blue-700'
									: 'bg-slate-100 text-slate-500'}"
						>
							{d.statusText}
						</p>
					</div>
				{/snippet}
			</PathRoadmap>
		</section>

		<!-- Pilihan cabang -->
		{#if groups.filter((g) => (optionsByGroup().get(g.id) ?? []).length > 0).length > 0}
			<section class="rounded-2xl border border-slate-200 bg-white p-4 sm:p-5" aria-label="Pilihan cabang">
				<h2 class="flex items-center gap-2 text-sm font-bold text-slate-900">
					<i class="fa-solid fa-code-branch text-violet-600" aria-hidden="true"></i> Pilihan cabang
				</h2>
				<p class="mt-1 text-xs text-slate-500">
					Pilih sesuai minatmu — boleh lebih dari satu. Pilihan yang sudah ada kursus selesainya tidak
					bisa dibatalkan.
				</p>
				<div class="mt-3 grid gap-3 lg:grid-cols-2">
					{#each groups as g (g.id)}
						{@const gopts = optionsByGroup().get(g.id) ?? []}
						{#if gopts.length > 0}
							<PathGroupChoice
								title={g.title}
								options={groupOptions(g)}
								locked={enrollmentId === null}
								busyId={busyOptionId}
								onpick={(id) => void handlePick(id)}
								onleave={(id) => void handleLeave(id)}
							/>
						{/if}
					{/each}
				</div>
			</section>
		{/if}

		<!-- Daftar kursus -->
		<section class="rounded-2xl border border-slate-200 bg-white p-4 sm:p-5" aria-label="Daftar kursus">
			<h2 class="flex items-center gap-2 text-sm font-bold text-slate-900">
				<i class="fa-solid fa-book-open text-slate-500" aria-hidden="true"></i> Kursus dalam Path
			</h2>
			{#if nodes.length === 0}
				<EmptyState
					icon="fa-book-open"
					title="Belum ada kursus"
					description="Path ini belum diisi kursus oleh admin."
				/>
			{:else}
				<ul class="mt-3 space-y-2">
					{#each nodes as n (n.id)}
						{@const st = courseState(n.courseId)}
						{@const pst = progressByCourse().get(n.courseId)}
						<li
							class="flex flex-wrap items-center gap-2 rounded-xl border border-slate-100 bg-slate-50/60 px-3 py-2.5 text-xs"
						>
							<span class="min-w-0 flex-1">
								<span class="block truncate font-bold text-slate-800">
									{n.nodeKey} — {courseTitle(n.courseId)}
								</span>
								<span class="mt-0.5 block text-[11px] text-slate-500">
									{n.isRequired ? 'Wajib diselesaikan' : 'Opsional'} ·
									{#if st === 'done'}
										<span class="font-bold text-emerald-600">Selesai</span>
									{:else if st === 'open'}
										<span class="font-bold text-blue-600">Terbuka</span>
									{:else}
										<span class="font-medium text-slate-400">Terkunci — selesaikan tahap sebelumnya</span>
									{/if}
								</span>
							</span>
							{#if enrollmentId !== null && st !== 'locked'}
								<a
									href={`/user/kursusku/${n.courseId}?pathEnrollmentId=${enrollmentId}`}
									class="inline-flex min-h-10 items-center gap-1.5 rounded-lg border border-blue-600 px-3 text-[11px] font-bold text-blue-700 transition-colors hover:bg-blue-50 focus-visible:outline-2 focus-visible:outline-blue-600"
								>
									<i class="fa-solid fa-arrow-right" aria-hidden="true"></i> Masuk
								</a>
							{/if}
							{#if pst === 'available' || pst === 'completed' || pst === 'in_progress'}
								<button
									type="button"
									disabled={claimingId === n.courseId}
									onclick={() => void handleClaim(n.courseId)}
									class="inline-flex min-h-10 items-center gap-1.5 rounded-lg border border-slate-200 bg-white px-3 text-[11px] font-bold text-slate-600 transition-colors hover:bg-slate-50 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-blue-600"
								>
									{#if claimingId === n.courseId}
										<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i>
									{:else}
										<i class="fa-solid fa-award" aria-hidden="true"></i>
									{/if}
									Sertifikat
								</button>
							{/if}
						</li>
					{/each}
				</ul>
			{/if}
		</section>
	{/if}
</div>
