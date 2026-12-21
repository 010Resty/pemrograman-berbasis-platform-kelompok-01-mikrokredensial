<script lang="ts">
	import { onMount } from 'svelte';
	import { page } from '$app/state';
	import PageHeader from '$lib/components/ui/PageHeader.svelte';
	import Breadcrumb from '$lib/components/ui/Breadcrumb.svelte';
	import WarningModal from '$lib/components/WarningModal.svelte';
	import {
		addPathCourse,
		addPathEdge,
		archivePath,
		unarchivePath,
		createBranchGroup,
		createBranchOption,
		fetchPathDetail,
		patchPath,
		patchPathNode,
		publishPath,


		removePathNode,

		type PathEdge,
		type PathGroup,
		type PathNode,
		type PathOption,
		type PathSummary,
	} from '$lib/api/learning-paths';
	import { assignCourseInstructor, fetchAdminCourses, fetchAdminUsers, unassignCourseInstructor, type AdminUser } from '$lib/api/admin';
	import { createCourse, fetchCourseDetail, updateCourse, type BackendCourse } from '$lib/api/courses';
	import PathLegend from '$lib/components/learning-path/PathLegend.svelte';
	import PathRoadmap from '$lib/components/learning-path/PathRoadmap.svelte';
	import PathNodeCard from '$lib/components/learning-path/PathNodeCard.svelte';
	import PathPreview from '$lib/components/learning-path/PathPreview.svelte';
	import { brightNodeBoxClasses } from '$lib/components/learning-path/pathUi';
	import { computeLayers, nodeRoleOf, reachableNodeIds } from '$lib/components/learning-path/pathLayout';
	import type { PathPreviewDetails, PathNodeRole } from '$lib/components/learning-path/types';
	import { toast } from '$lib/stores/toast.svelte';

	const pathId = $derived(Number(page.params.pathId));

	let path = $state<PathSummary | null>(null);
	let enrollmentCount = $state(0);
	let nodes = $state<PathNode[]>([]);
	let edges = $state<PathEdge[]>([]);
	let groups = $state<PathGroup[]>([]);
	let options = $state<PathOption[]>([]);
	let courses = $state<BackendCourse[]>([]);
	let teacherMap = $state(new Map<number, Array<{ id: number; name: string }>>());
	let loading = $state(true);
	let loadError = $state('');
	let acting = $state<string | null>(null);

	// Node terpilih di peta — menampilkan 3 tombol ikon (Tambah/Edit/Hapus).
	let selectedNodeId = $state<number | null>(null);
	let showEditModal = $state(false);
	let showAddModal = $state(false);
	// Form tambah: buat Course baru (nama + instruktur + deskripsi) atau pasang Course yang ada.
	let addMode = $state<'create' | 'select'>('create');
	let cTitle = $state('');
	let cTeacherId = $state('');
	let cDescription = $state('');
	let cPrice = $state('0');
	let addIntent = $state<'next' | 'choice' | 'merge'>('next');
	let addStep = $state<'intent' | 'form'>('form');
	let teacherOptions = $state<AdminUser[]>([]);
	let teachersLoading = $state(false);
	let aKind = $state('requires');
	let aDep = $state('ALL');
	let mergeSources = $state<number[]>([]);
	let addError = $state('');
	// Mode tambah lewat Peta: node biasa, grup baru, atau kursus ke grup tertentu.
	let targetGroupId = $state<number | null>(null);
	let gSplitter = $state('');
	/** Pemisah yang disarankan per grup (diingat saat grup dibuat dari node). */
	let groupSplitterHint = $state(new Map<number, number>());
	// Form ubah: isi node + isi Course (judul, deskripsi, harga, instruktur).
	let editKey = $state('');
	let editRequired = $state(true);
	let editStart = $state(false);
	let editTitle = $state('');
	let editDesc = $state('');
	let editPrice = $state('0');
	let editPosition = $state('0');
	let editTeacherEmail = $state('');
	let editError = $state('');
	let teacherBusy = $state<number | 'assign' | null>(null);

	// Pilih Course yang ada: cari di daftar lalu pasang sebagai node.
	let selQuery = $state('');
	let selCourseId = $state('');
	let selTeacherId = $state('');
	let selDetail = $state<BackendCourse | null>(null);
	let selLoading = $state(false);

	// Ubah info + harga Path (modal; hanya draft).
	let pathTitle = $state('');
	let pathDesc = $state('');
	let pathCover = $state('');
	let priceInput = $state('0');
	let showEditInfo = $state(false);
	let editInfoError = $state('');
	let editInfoSaving = $state(false);

	// Pratinjau ala peserta (read-only).
	let showPreview = $state(false);

	let showArchive = $state(false);
	let archiving = $state(false);
	let showUnarchive = $state(false);
	let unarchiving = $state(false);
	const unarchiveMessage = $derived(
		`Path kembali menjadi draft dan tidak tampil di katalog peserta sampai diterbitkan ulang.` +
			(enrollmentCount > 0
				? ` Path ini punya ${enrollmentCount} peserta terdaftar — perubahan struktur setelah ini berlaku juga untuk mereka.`
				: '')
	);
	let deleteNodeTarget = $state<PathNode | null>(null);
	let showDeleteNode = $state(false);
	let deletingNode = $state(false);

	const courseById = $derived(new Map(courses.map((c) => [c.id, c])));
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

	function courseTitle(courseId: number): string {
		return courseById.get(courseId)?.title ?? `Course #${courseId}`;
	}

	function courseStatusMeta(courseId: number): { label: string; classes: string } {
		const s = courseById.get(courseId)?.status;
		if (s === 'published') return { label: 'Published', classes: 'border-emerald-200 bg-emerald-50 text-emerald-700' };
		if (s === 'draft') return { label: 'Draft', classes: 'border-amber-200 bg-amber-50 text-amber-700' };
		if (s === 'archived') return { label: 'Arsip', classes: 'border-slate-200 bg-slate-100 text-slate-600' };
		return { label: 'Tak termuat', classes: 'border-slate-200 bg-slate-100 text-slate-500' };
	}

	function pathStatusMeta(status: string): { label: string; classes: string } {
		if (status === 'published') return { label: 'Published', classes: 'border-emerald-200 bg-emerald-50 text-emerald-700' };
		if (status === 'archived') return { label: 'Arsip', classes: 'border-slate-200 bg-slate-100 text-slate-600' };
		return { label: 'Draft', classes: 'border-amber-200 bg-amber-50 text-amber-700' };
	}

	function teachersOf(courseId: number): Array<{ id: number; name: string }> {
		return teacherMap.get(courseId) ?? [];
	}

	function teacherLabel(courseId: number): string {
		const t = teachersOf(courseId);
		if (t.length === 0) return 'Belum ada instruktur';
		if (t.length === 1) return t[0]?.name ?? 'Instruktur';
		return `Ada ${t.length} instruktur — pilih satu saja`;
	}

	function instructorCount(courseId: number): number {
		return teachersOf(courseId).length;
	}

	/** Peran visual sebuah node: awal / pintu cabang / titik gabung / biasa. */
	function nodeRole(n: PathNode): PathNodeRole {
		return nodeRoleOf(n, incomingByNode().get(n.id) ?? []);
	}

	function nodeBoxClasses(n: PathNode): string {
		return brightNodeBoxClasses(nodeRole(n));
	}

	/** Data tampil satu node versi peserta (untuk komponen pratinjau). */
	function previewDetails(n: PathNode): PathPreviewDetails {
		return {
			title: courseTitle(n.courseId),
			statusText: courseStatusMeta(n.courseId).label,
			requiredText: n.isRequired ? 'Wajib diselesaikan' : 'Opsional',
			requiredOk: n.isRequired,
			role: nodeRole(n)
		};
	}

	// Node yang terjangkau dari node awal (BFS mengikuti arah edge).
	const reachable = $derived(() => reachableNodeIds(nodes, edges));

	const orphanNodes = $derived(() => nodes.filter((n) => !n.isStart && !reachable().has(n.id)));

	// Lapisan visual: jalur terpanjang dari node awal (fixpoint, graph asiklik).
	const layers = $derived(() => computeLayers(nodes, edges));

	/**
	 * Keterangan satu lapisan (gaya roadmap.sh: "pick one" / gabungan).
	 * Cabang = beberapa node satu tahap berbagi satu node pemisah.
	 * Gabung = satu node menerima beberapa edge converge.
	 */
	function layerNote(layer: PathNode[]): { icon: string; text: string; classes: string } | null {
		if (layer.length > 1) {
			const fromSets = layer.map(
				(n) => new Set((incomingByNode().get(n.id) ?? []).map((e) => e.fromNodeId))
			);
			const common = [...fromSets[0]].filter((id) => fromSets.every((s) => s.has(id)));
			const kinds = new Set(layer.flatMap((n) => (incomingByNode().get(n.id) ?? []).map((e) => e.kind)));
			if (common.length === 1 && kinds.has('branch')) {
				const fromNode = nodeById.get(common[0]!);
				const opt = options.find((o) => o.fromNodeId === common[0] && layer.some((n) => n.id === o.entryNodeId));
				const grp = groups.find((g) => g.id === opt?.groupId);
				return {
					icon: 'fa-code-branch',
					text: `Titik pilihan${grp ? ` “${grp.title}”` : ''} setelah “${fromNode?.nodeKey ?? ''}” — peserta boleh pilih lebih dari satu`,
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
							? `Titik gabung di “${layer[0].nodeKey}” — cukup SALAH SATU cabang selesai`
							: `Titik gabung di “${layer[0].nodeKey}” — wajib SEMUA cabang yang dipilih selesai`,
					classes: 'border-amber-200 bg-amber-50 text-amber-700'
				};
			}
		}
		return null;
	}

	// Checklist kesiapan publish — cermin guard server (422 bila gagal di API).
	const checks = $derived(() => {
		const hasNodes = nodes.length > 0;
		const hasStart = nodes.some((n) => n.isStart);
		const noOrphan = orphanNodes().length === 0;
		const knownCourses = nodes.every((n) => courseById.has(n.courseId));
		const coursesPublished = knownCourses && nodes.every((n) => courseById.get(n.courseId)?.status === 'published');
		const everyCourseHasTeacher =
			knownCourses &&
			nodes.every((n) => instructorCount(n.courseId) === 1);
		const missingTeacher = knownCourses
			? nodes.filter((n) => instructorCount(n.courseId) === 0)
			: [];
		const multiTeacher = knownCourses
			? nodes.filter((n) => instructorCount(n.courseId) > 1)
			: [];
		const groupsHaveOptions = groups.every((g) => (optionsByGroup().get(g.id) ?? []).length > 0);
		return [
			{ ok: hasNodes, label: 'Minimal 1 Course dalam Path', detail: `${nodes.length} node` },
			{ ok: hasStart, label: 'Minimal 1 node awal (START)', detail: hasStart ? 'ada' : 'belum ada — tandai satu node sebagai awal' },
			{ ok: noOrphan, label: 'Semua node terjangkau dari awal', detail: noOrphan ? 'tidak ada orphan' : `${orphanNodes().length} orphan: ${orphanNodes().map((n) => n.nodeKey).join(', ')}` },
			{
				ok: coursesPublished,
				label: 'Semua Course berstatus published',
				detail: !knownCourses
					? 'sebagian Course tak termuat di daftar (cek manual)'
					: coursesPublished
						? 'semua published'
						: 'ada Course draft/arsip — publish Path akan ditolak server (draft boleh disusun, wajib terbit sebelum publish)'
			},
			{
				ok: everyCourseHasTeacher,
				label: 'Setiap Course punya satu Instruktur',
				detail: !knownCourses
					? 'sebagian Course tak termuat di daftar (cek manual)'
					: everyCourseHasTeacher
						? 'semua Course sudah ada instrukturnya'
						: [
								missingTeacher.length > 0
									? `belum ada instruktur: ${missingTeacher.map((n) => n.nodeKey).join(', ')} — tetapkan dulu sebelum publish`
									: '',
								multiTeacher.length > 0
									? `kelebihan instruktur: ${multiTeacher.map((n) => n.nodeKey).join(', ')} — pilih satu saja`
									: ''
							]
								.filter(Boolean)
								.join(' · ') || 'ada kursus yang instrukturnya belum pas — perbaiki dulu sebelum publish'
			},
			{
				ok: groups.length === 0 || groupsHaveOptions,
				label: 'Setiap titik pilihan punya opsi',
				detail: groups.length === 0 ? 'belum ada titik pilihan' : groupsHaveOptions ? `${groups.length} titik valid` : 'ada titik pilihan tanpa opsi'
			}
		];
	});

	const readyToPublish = $derived(() => checks().every((c) => c.ok));


	async function refreshTeachers(courseIds: number[]) {
		const uniq = [...new Set(courseIds.filter((id) => Number.isInteger(id) && id > 0))];
		const next = new Map<number, Array<{ id: number; name: string }>>();
		await Promise.all(
			uniq.map(async (id) => {
				try {
					const d = await fetchCourseDetail(id);
					next.set(
						id,
						(d.instructors ?? []).map((i) => ({ id: i.id, name: i.name }))
					);
				} catch {
					next.set(id, []);
				}
			})
		);
		teacherMap = next;
	}

	async function load(quiet = false) {
		if (!quiet) loading = true;
		loadError = '';
		try {
			const [detail, courseList] = await Promise.all([fetchPathDetail(pathId), fetchAdminCourses()]);
			path = detail.path;
			enrollmentCount = detail.enrollmentCount ?? 0;
			nodes = detail.nodes;
			edges = detail.edges;
			groups = detail.groups;
			options = detail.options;
			courses = courseList;
			priceInput = String(detail.path.priceNominal ?? 0);
			pathTitle = detail.path.title ?? '';
			pathDesc = detail.path.description ?? '';
			pathCover = detail.path.coverImage ?? '';
			await refreshTeachers(detail.nodes.map((n) => n.courseId));
		} catch (e) {
			loadError = e instanceof Error ? e.message : 'Gagal memuat detail Path';
		} finally {
			if (!quiet) loading = false;
		}
	}

	function formatIDR(n: number): string {
		if (!n) return 'GRATIS';
		return 'Rp' + n.toString().replace(/\B(?=(\d{3})+(?!\d))/g, '.');
	}

	onMount(load);

	function openPanel(nodeId: number) {
		selectedNodeId = selectedNodeId === nodeId ? null : nodeId;
		showEditModal = false;
		showAddModal = false;
	}


	function closePanel() {
		selectedNodeId = null;
		showEditModal = false;
		showAddModal = false;
	}

	function handlePanelKeydown(e: KeyboardEvent) {
		if (e.key !== 'Escape' || showDeleteNode) return;
		if (showEditModal || showAddModal) {
			showEditModal = false;
			showAddModal = false;
			return;
		}
		closePanel();
	}

	function openAddModal(first = false) {
		targetGroupId = null;
		addMode = 'create';
		cTitle = '';
		cTeacherId = '';
		cDescription = '';
		selQuery = '';
		selCourseId = '';
		selTeacherId = '';
		selDetail = null;
		aKind = 'requires';
		aDep = 'ANY';
		mergeSources = selectedNodeId !== null ? [selectedNodeId] : nodes[0] ? [nodes[0].id] : [];
		addIntent = 'next';
		cPrice = '0';
		gSplitter = '';
		addError = '';
		addStep = nodes.length > 0 ? 'intent' : 'form';
		showAddModal = true;
		ensureTeacherOptions();
	}

	function ensureTeacherOptions() {
		if (teacherOptions.length === 0 && !teachersLoading) {
			teachersLoading = true;
			fetchAdminUsers({ role: 'teacher', limit: 200 })
				.then((data) => {
					teacherOptions = data.items;
				})
				.catch((e) => {
					addError = e instanceof Error ? e.message : 'Gagal memuat daftar instruktur.';
				})
				.finally(() => {
					teachersLoading = false;
				});
		}
	}

	/** Buka dialog tambah kursus untuk satu grup tertentu. */
	function openGroupAddModal(groupId: number) {
		targetGroupId = groupId;
		addMode = 'select';
		addIntent = 'choice';
		cPrice = '0';
		cTitle = '';
		cTeacherId = '';
		cDescription = '';
		selQuery = '';
		selCourseId = '';
		selTeacherId = '';
		selDetail = null;
		addError = '';
		const gopts = optionsByGroup().get(groupId) ?? [];
		const hinted = groupSplitterHint.get(groupId);
		const startNode = nodes.find((n) => n.isStart);
		gSplitter = String(
			(hinted !== undefined && nodeById.has(hinted) ? hinted : null) ??
				gopts[0]?.fromNodeId ??
				startNode?.id ??
				nodes[0]?.id ??
				''
		);
		addStep = 'form';
		showAddModal = true;
		ensureTeacherOptions();
	}

	/** Kandidat Course yang bisa dipilih (client-side; daftar admin ≤100 baris). */
	const selCandidates = $derived(() => {
		const q = selQuery.trim().toLowerCase();
		const inPath = new Set(nodes.map((n) => n.courseId));
		return courses
			.filter((c) => !inPath.has(c.id))
			.filter((c) => {
				if (!q) return true;
				return (
					c.title.toLowerCase().includes(q) ||
					(c.description ?? '').toLowerCase().includes(q)
				);
			})
			.slice(0, 30);
	});

	async function loadSelDetail() {
		selDetail = null;
		addError = '';
		if (!selCourseId) return;
		selLoading = true;
		try {
			const d = await fetchCourseDetail(Number(selCourseId));
			selDetail = d;
			await refreshTeachers([d.id]);
		} catch (e) {
			addError = e instanceof Error ? e.message : 'Gagal memuat detail kursus.';
		} finally {
			selLoading = false;
		}
	}
	function openEditModal() {
		const n = selectedNodeId !== null ? nodeById.get(selectedNodeId) : undefined;
		if (!n) return;
		editKey = n.nodeKey;
		editRequired = n.isRequired;
		editStart = n.isStart;
		editTitle = courseTitle(n.courseId);
		const c = courseById.get(n.courseId);
		editDesc = c?.description ?? '';
		editPrice = String(c?.priceNominal ?? 0);
		editPosition = String(n.position ?? 0);
		editTeacherEmail = '';
		editError = '';
		showEditModal = true;
	}

	async function handleEditNode() {
		const id = selectedNodeId;
		editError = '';
		if (id === null) return;
		const n = nodeById.get(id);
		if (!n) return;
		if (!editKey.trim()) {
			editError = 'Nama pendek tidak boleh kosong.';
			return;
		}
		if (editTitle.trim().length < 10) {
			editError = 'Nama kursus minimal 10 karakter.';
			return;
		}
		if (editDesc.trim().length < 30) {
			editError = 'Deskripsi kursus minimal 30 karakter.';
			return;
		}
		const ePriceNum = editPrice.trim() === '' ? 0 : Number(editPrice);
		if (!Number.isInteger(ePriceNum) || ePriceNum < 0 || ePriceNum > 100000000) {
			editError = 'Harga kursus harus bilangan bulat ≥ 0 (0 = gratis).';
			return;
		}
		const ePosNum = editPosition.trim() === '' ? 0 : Number(editPosition);
		if (!Number.isInteger(ePosNum) || ePosNum < 0 || ePosNum > 10000) {
			editError = 'Urutan tampil harus bilangan bulat 0–10000.';
			return;
		}
		acting = 'edit-node';
		try {
			const nodePatch: { nodeKey?: string; isStart?: boolean; isRequired?: boolean; position?: number } = {};
			if (editKey.trim() !== n.nodeKey) nodePatch.nodeKey = editKey.trim();
			if (editStart !== n.isStart) nodePatch.isStart = editStart;
			if (editRequired !== n.isRequired) nodePatch.isRequired = editRequired;
			if (ePosNum !== (n.position ?? 0)) nodePatch.position = ePosNum;
			if (Object.keys(nodePatch).length > 0) await patchPathNode(pathId, id, nodePatch);
			const c = courseById.get(n.courseId);
			const coursePatch: Record<string, unknown> = {};
			if (c && editTitle.trim() !== (c.title ?? '')) coursePatch.title = editTitle.trim();
			if (c && editDesc.trim() !== ((c.description ?? '') as string)) coursePatch.description = editDesc.trim();
			if (c && ePriceNum !== (c.priceNominal ?? 0)) coursePatch.priceNominal = ePriceNum;
			if (Object.keys(coursePatch).length > 0) await updateCourse(n.courseId, coursePatch);
			toast.success(`Node “${n.nodeKey}” diperbarui.`);
			showEditModal = false;
			await load(true);
		} catch (e) {
			editError = e instanceof Error ? e.message : 'Gagal menyimpan perubahan.';
		} finally {
			acting = null;
		}
	}

	/**
	 * Pasang Course yang sudah ada sebagai node (tanpa membuat Course baru).
	 * Menolak duplikasi Course yang sama di Path yang sama agar tidak membingungkan.
	 */
	async function openEditInfo() {
		if (!path) return;
		pathTitle = path.title ?? '';
		pathDesc = path.description ?? '';
		pathCover = path.coverImage ?? '';
		priceInput = String(path.priceNominal ?? 0);
		editInfoError = '';
		showEditInfo = true;
	}

	async function handleSaveInfo() {
		editInfoError = '';
		if (pathTitle.trim().length < 10) {
			editInfoError = 'Nama Learning Path minimal 10 karakter.';
			return;
		}
		const v = Number(priceInput);
		if (!Number.isInteger(v) || v < 0 || v > 100000000) {
			editInfoError = 'Harga paket harus bilangan bulat, minimal 0 (0 = gratis).';
			return;
		}
		editInfoSaving = true;
		try {
			await patchPath(pathId, {
				title: pathTitle.trim(),
				description: pathDesc.trim() || undefined,
				coverImage: pathCover.trim() || undefined,
				priceNominal: v
			});
			toast.success('Informasi Path disimpan sebagai draft.');
			showEditInfo = false;
			await load(true);
		} catch (e) {
			editInfoError = e instanceof Error ? e.message : 'Gagal menyimpan informasi Path.';
		} finally {
			editInfoSaving = false;
		}
	}

	/** Sambungkan node baru: lanjutan biasa, cabang pilihan baru, atau gabungan banyak sumber. */
	/** Nama pendek node otomatis dari judul (unik lawan node yang ada). */
	function autoNodeKey(title: string): string {
		const base =
			title
				.toLowerCase()
				.replace(/[^a-z0-9]+/g, '-')
				.replace(/^-+|-+$/g, '')
				.split('-')
				.filter(Boolean)
				.slice(0, 3)
				.join('-')
				.slice(0, 20) || 'node';
		const used = new Set(nodes.map((n) => n.nodeKey.toLowerCase()));
		let key = base;
		let suffix = 2;
		while (used.has(key)) key = `${base}-${suffix++}`;
		return key;
	}

	async function connectNewNode(newNodeId: number, fromId: number, optionTitle: string) {
		if (aKind === 'converge') {
			const sources = mergeSources.length > 0 ? mergeSources : [fromId];
			for (const src of sources) {
				await addPathEdge(pathId, {
					fromNodeId: src,
					toNodeId: newNodeId,
					kind: 'converge',
					dependency: aDep
				});
			}
			return;
		}
		if (aKind === 'branch') {
			const fromKey = nodes.find((n) => n.id === fromId)?.nodeKey ?? 'node';
			const baseKey = `pilihan-${fromKey}`
				.toLowerCase()
				.replace(/[^a-z0-9]+/g, '-')
				.replace(/^-+|-+$/g, '')
				.slice(0, 64);
			let key = baseKey;
			let suffix = 2;
			while (groups.some((g) => g.key === key)) key = `${baseKey}-${suffix++}`;
			const g = await createBranchGroup(pathId, { key, title: `Pilihan setelah ${fromKey}` });
			await addPathEdge(pathId, {
				fromNodeId: fromId,
				toNodeId: newNodeId,
				kind: 'branch',
				dependency: 'ANY',
				branchGroupId: g.id
			});
			await createBranchOption(pathId, g.id, {
				fromNodeId: fromId,
				entryNodeId: newNodeId,
				title: optionTitle
			});
			return;
		}
		await addPathEdge(pathId, {
			fromNodeId: fromId,
			toNodeId: newNodeId,
			kind: aKind,
			dependency: aDep
		});
	}

	async function handleAddCourse() {
		aKind = addIntent === 'choice' ? 'branch' : addIntent === 'merge' ? 'converge' : 'requires';
		const fromId = selectedNodeId;
		addError = '';
		// Node pertama Path tidak butuh node asal (tanpa edge) dan otomatis START.
		const isFirstNode = nodes.length === 0;
		if (fromId === null && !isFirstNode) return;
		if (cTitle.trim().length < 10 || cTitle.trim().length > 120) {
			addError = 'Judul kursus minimal 10 dan maksimal 120 karakter.';
			return;
		}
		if (!cTeacherId) {
			addError = 'Pilih instrukturnya dulu.';
			return;
		}
		if (cDescription.trim().length < 30) {
			addError = 'Deskripsi minimal 30 karakter.';
			return;
		}
		if (aKind === 'converge' && mergeSources.length === 0) {
			addError = 'Pilih minimal satu node sumber penggabungan.';
			return;
		}
		acting = 'add-course';
		try {
			const nodeKey = autoNodeKey(cTitle.trim());
			const priceNum = Number(cPrice);
			if (!Number.isInteger(priceNum) || priceNum < 0) {
				addError = 'Harga harus bilangan bulat ≥ 0.';
				return;
			}
			const created = await createCourse({
				title: cTitle.trim(),
				description: cDescription.trim(),
				priceNominal: priceNum
			});
			await assignCourseInstructor(created.id, { userId: Number(cTeacherId) });
			const node = await addPathCourse(pathId, {
				courseId: created.id,
				nodeKey,
				isStart: isFirstNode,
				isRequired: true,
				position: nodes.length
			});
			if (!isFirstNode) {
				await connectNewNode(node.id, fromId!, cTitle.trim());
			}
			toast.success(`Kursus "${created.title}" dibuat dan dipasang sebagai node "${nodeKey}".`);
			showAddModal = false;
			await load(true);
			await refreshTeachers([created.id]);
			selectedNodeId = node.id;
		} catch (e) {
			addError = e instanceof Error ? e.message : 'Gagal menambah kursus/node.';
		} finally {
			acting = null;
		}
	}

	async function handleAddExisting() {
		aKind = addIntent === 'choice' ? 'branch' : addIntent === 'merge' ? 'converge' : 'requires';
		const fromId = selectedNodeId;
		addError = '';
		// Node pertama Path tidak butuh node asal (tanpa edge) dan otomatis START.
		const isFirstNode = nodes.length === 0;
		if (fromId === null && !isFirstNode) return;
		const courseId = Number(selCourseId);
		if (!Number.isInteger(courseId) || courseId <= 0) {
			addError = 'Pilih dulu kursus yang akan dipasang.';
			return;
		}
		if (nodes.some((n) => n.courseId === courseId)) {
			addError = 'Course ini sudah ada di Path ini — pilih kursus lain atau ubah node yang ada.';
			return;
		}
		if (aKind === 'converge' && mergeSources.length === 0) {
			addError = 'Pilih minimal satu node sumber penggabungan.';
			return;
		}
		const teachers = teacherMap.get(courseId) ?? [];
		if (teachers.length === 0) {
			await refreshTeachers([courseId]);
		}
		const resolved = teacherMap.get(courseId) ?? [];
		if (resolved.length === 0 && !selTeacherId) {
			addError = 'Kursus ini belum punya instruktur — pilih instrukturnya di bawah.';
			return;
		}
		acting = 'add-course';
		try {
			if (resolved.length === 0 && selTeacherId) {
				await assignCourseInstructor(courseId, { userId: Number(selTeacherId) });
			}
			const nodeKey = autoNodeKey(selDetail?.title ?? courseById.get(courseId)?.title ?? 'kursus');
			const node = await addPathCourse(pathId, {
				courseId,
				nodeKey,
				isStart: nodes.length === 0,
				isRequired: true,
				position: nodes.length
			});
			if (!isFirstNode) {
				await connectNewNode(node.id, fromId!, selDetail?.title ?? courseById.get(courseId)?.title ?? 'Kursus');
			}
			const picked = courseById.get(courseId);
			const installedCount = (teacherMap.get(courseId) ?? []).length;
			toast.success(
				installedCount > 1
					? `Kursus “${picked?.title ?? courseId}” dipasang sebagai node “${nodeKey}” — kursus ini punya lebih dari satu instruktur, pilih satu saja lewat Ubah sebelum publish.`
					: `Kursus “${picked?.title ?? courseId}” dipasang sebagai node “${nodeKey}”.`
			);
			showAddModal = false;
			await load(true);
			await refreshTeachers([courseId]);
			selectedNodeId = node.id;
		} catch (e) {
			addError = e instanceof Error ? e.message : 'Gagal memasang kursus.';
		} finally {
			acting = null;
		}
	}

	async function handleAddGroupCourse() {
		const groupId = targetGroupId;
		if (!groupId) return;
		addError = '';
		if (nodes.length === 0) {
			addError = 'Tambahkan dulu satu node awal lewat Peta sebelum mengisi grup.';
			return;
		}
		let courseId = 0;
		let assignTeacher: number | null = null;
		if (addMode === 'create') {
			if (cTitle.trim().length < 10 || cTitle.trim().length > 120) {
				addError = 'Judul kursus minimal 10 dan maksimal 120 karakter.';
				return;
			}
			if (!cTeacherId) {
				addError = 'Pilih instrukturnya dulu.';
				return;
			}
			if (cDescription.trim().length < 30) {
				addError = 'Deskripsi minimal 30 karakter.';
				return;
			}
		} else {
			const cid = Number(selCourseId);
			if (!Number.isInteger(cid) || cid <= 0) {
				addError = 'Pilih dulu kursus yang akan dipasang.';
				return;
			}
			if (nodes.some((n) => n.courseId === cid)) {
				addError = 'Course ini sudah ada di Path ini — pilih kursus lain atau ubah node yang ada.';
				return;
			}
			const teachers = teacherMap.get(cid) ?? [];
			if (teachers.length === 0) {
				await refreshTeachers([cid]);
			}
			const resolved = teacherMap.get(cid) ?? [];
			if (resolved.length === 0 && !selTeacherId) {
				addError = 'Kursus ini belum punya instruktur — pilih instrukturnya di bawah.';
				return;
			}
			if (resolved.length === 0 && selTeacherId) assignTeacher = Number(selTeacherId);
			courseId = cid;
		}
		const splitter = Number(gSplitter);
		if (!Number.isInteger(splitter) || splitter <= 0 || !nodeById.has(splitter)) {
			addError = 'Pilih node pemisah tempat pilihan ini muncul.';
			return;
		}
		acting = 'add-course';
		try {
			if (addMode === 'create') {
				const priceNum = Number(cPrice);
				if (!Number.isInteger(priceNum) || priceNum < 0) {
					addError = 'Harga harus bilangan bulat ≥ 0.';
					return;
				}
				const created = await createCourse({
					title: cTitle.trim(),
					description: cDescription.trim(),
				priceNominal: priceNum
				});
				await assignCourseInstructor(created.id, { userId: Number(cTeacherId) });
				courseId = created.id;
			} else if (assignTeacher !== null) {
				await assignCourseInstructor(courseId, { userId: assignTeacher });
			}
			const nodeKey = autoNodeKey(addMode === 'create' ? cTitle.trim() : (selDetail?.title ?? courseById.get(courseId)?.title ?? 'kursus'));
			const optTitle = addMode === 'create' ? cTitle.trim() : (selDetail?.title ?? courseById.get(courseId)?.title ?? 'Kursus pilihan');
			const node = await addPathCourse(pathId, {
				courseId,
				nodeKey,
				isStart: false,
				isRequired: true,
				position: nodes.length
			});
			await addPathEdge(pathId, {
				fromNodeId: splitter,
				toNodeId: node.id,
				kind: 'branch',
				dependency: 'ANY'
			});
			await createBranchOption(pathId, groupId, {
				fromNodeId: splitter,
				entryNodeId: node.id,
				title: optTitle
			});
			const grp = groups.find((g) => g.id === groupId);
			toast.success(`Kursus dipasang sebagai opsi "${optTitle}" di grup "${grp?.title ?? ''}".`);
			targetGroupId = null;
			showAddModal = false;
			await load(true);
			await refreshTeachers([courseId]);
			selectedNodeId = node.id;
		} catch (e) {
			addError = e instanceof Error ? e.message : 'Gagal menambah kursus ke grup.';
		} finally {
			acting = null;
		}
	}

	async function handleAssignTeacher(courseId: number) {
		editError = '';
		if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(editTeacherEmail.trim())) {
			editError = 'Isi email instruktur yang valid.';
			return;
		}
		teacherBusy = 'assign';
		try {
			await assignCourseInstructor(courseId, { email: editTeacherEmail.trim() });
			toast.success(
				instructorCount(courseId) > 0
					? 'Instruktur berhasil diganti.'
					: 'Instruktur berhasil ditetapkan.'
			);
			editTeacherEmail = '';
			await refreshTeachers([courseId]);
		} catch (e) {
			editError = e instanceof Error ? e.message : 'Gagal menetapkan instruktur';
		} finally {
			teacherBusy = null;
		}
	}

	async function handleUnassignTeacher(courseId: number, teacherId: number, teacherName: string) {
		teacherBusy = teacherId;
		try {
			await unassignCourseInstructor(courseId, teacherId);
			toast.success(`“${teacherName}” dilepas dari kursus ini. Tetapkan satu instruktur agar bisa dipublish.`);
			await refreshTeachers([courseId]);
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal melepas instruktur');
		} finally {
			teacherBusy = null;
		}
	}

	async function handlePublish() {
		if (!path || path.status !== 'draft') return;
		const failed = checks().filter((c) => !c.ok);
		if (failed.length > 0) {
			toast.error(`Belum bisa publish: ${failed[0]?.label}. ${failed[0]?.detail ?? ''}`);
			return;
		}
		acting = 'publish';
		try {
			await publishPath(pathId);
			toast.success('Path dipublikasikan. Peserta kini bisa mendaftar.');
			await load(true);
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal publish');
		} finally {
			acting = null;
		}
	}

	async function confirmArchive() {
		if (!path) return;
		archiving = true;
		try {
			await archivePath(pathId);
			toast.success('Path diarsipkan. Progres dan sertifikat peserta tetap utuh.');
			showArchive = false;
			await load(true);
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal mengarsipkan');
		} finally {
			archiving = false;
		}
	}

	async function confirmUnarchive() {
		if (!path) return;
		unarchiving = true;
		try {
			await unarchivePath(pathId);
			toast.success('Path dipulihkan ke draft. Edit bila perlu, lalu publish ulang agar tampil lagi di katalog.');
			showUnarchive = false;
			await load(true);
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal memulihkan Path');
		} finally {
			unarchiving = false;
		}
	}

	async function confirmDeleteNode() {
		if (!deleteNodeTarget) return;
		deletingNode = true;
		try {
			await removePathNode(pathId, deleteNodeTarget.id);
			toast.success(`Node "${deleteNodeTarget.nodeKey}" dihapus beserta relasinya. Course aslinya tidak ikut terhapus.`);
			deleteNodeTarget = null;
			showDeleteNode = false;
			closePanel();
			await load(true);
		} catch (e) {
			toast.error(e instanceof Error ? e.message : 'Gagal hapus node (mungkin ada enrollment aktif).');
		} finally {
			deletingNode = false;
		}
	}

</script>

<svelte:window onkeydown={handlePanelKeydown} />

<div class="page-wrap page-stack">
<Breadcrumb items={[{ label: 'Learning Path', href: '/admin/learning-paths' }, { label: path?.title ?? `Path #${pathId}` }]} />

{#if loading}
	<div class="animate-pulse space-y-3" aria-busy="true" aria-label="Memuat detail Path">
		<div class="h-8 w-64 rounded bg-slate-100"></div>
		<div class="h-24 rounded-2xl border border-slate-200 bg-white"></div>
		<div class="h-48 rounded-2xl border border-slate-200 bg-white"></div>
	</div>
{:else if loadError || !path}
	<div class="rounded-2xl border border-red-200 bg-red-50 p-6 text-center" role="alert">
		<p class="text-sm font-bold text-red-700">Gagal memuat detail Path</p>
		<p class="mt-1 text-sm text-red-600">{loadError || 'Path tidak ditemukan'}</p>
		<button
			type="button"
			onclick={() => void load()}
			class="mt-3 inline-flex min-h-11 items-center gap-2 rounded-xl bg-red-600 px-4 py-2 text-sm font-bold text-white hover:bg-red-700 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-red-600"
		>
			<i class="fa-solid fa-rotate-right" aria-hidden="true"></i> Coba lagi
		</button>
	</div>
{:else}
	{@const pmeta = pathStatusMeta(path.status)}
	{@const pathStatus = path.status}
	<PageHeader title={path.title} description={`/${path.slug} · versi ${path.version} · paket ${path.priceLabel ?? formatIDR(path.priceNominal ?? 0)}`} eyebrow="Learning Path">
		{#snippet actions()}
			<span class={`inline-flex items-center gap-1 self-center rounded-full border px-2.5 py-1 text-xs font-semibold ${pmeta.classes}`}>
				{pmeta.label}
			</span>
			{#if pathStatus === 'draft'}
				<button
					type="button"
					onclick={openEditInfo}
					title="Ubah nama, deskripsi, sampul, dan harga"
					class="inline-flex min-h-11 items-center gap-2 rounded-xl border border-slate-200 bg-white px-4 py-2 text-sm font-bold text-slate-700 transition-colors hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
				>
					<i class="fa-solid fa-pen" aria-hidden="true"></i> Ubah
				</button>
				<button
					type="button"
					disabled={acting === 'publish'}
					onclick={handlePublish}
					title="Validasi kelengkapan lalu publish"
					class="inline-flex min-h-11 items-center gap-2 rounded-xl bg-emerald-600 px-4 py-2 text-sm font-bold text-white transition-colors hover:bg-emerald-700 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-emerald-600"
				>
					{#if acting === 'publish'}
						<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Memeriksa…
					{:else}
						<i class="fa-solid fa-paper-plane" aria-hidden="true"></i> Publish langsung
					{/if}
				</button>
			{:else if pathStatus === 'published'}
				<button
					type="button"
					onclick={() => (showArchive = true)}
					class="inline-flex min-h-11 items-center gap-2 rounded-xl border border-slate-200 bg-white px-4 py-2 text-sm font-bold text-slate-700 transition-colors hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
				>
					<i class="fa-solid fa-box-archive" aria-hidden="true"></i> Arsipkan
				</button>
			{:else if pathStatus === 'archived'}
				<button
					type="button"
					onclick={() => (showUnarchive = true)}
					title="Kembalikan ke draft, lalu publish ulang setelah validasi lolos"
					class="inline-flex min-h-11 items-center gap-2 rounded-xl border border-slate-200 bg-white px-4 py-2 text-sm font-bold text-slate-700 transition-colors hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-blue-600"
				>
					<i class="fa-solid fa-box-open" aria-hidden="true"></i> Pulihkan dari Arsip
				</button>
			{/if}
		{/snippet}
	</PageHeader>

	<!-- Kesiapan publish -->
	<section class="rounded-2xl border border-slate-200 bg-white p-4 sm:p-5" aria-label="Kesiapan publish">
		<h2 class="flex items-center gap-2 text-sm font-bold text-slate-900">
			<i class="fa-solid fa-list-check text-blue-600" aria-hidden="true"></i> Kesiapan publish
			{#if readyToPublish() && pathStatus === 'draft'}
				<span class="rounded-full bg-emerald-50 px-2 py-0.5 text-xs font-bold text-emerald-700">Siap publish</span>
			{/if}
		</h2>
		<ul class="mt-3 grid gap-2 md:grid-cols-2">
			{#each checks() as c (c.label)}
				<li class="flex items-start gap-2.5 rounded-xl border border-slate-100 bg-slate-50/60 px-3 py-2.5">
					<span
						class={`mt-0.5 flex h-5 w-5 shrink-0 items-center justify-center rounded-full text-[10px] ${c.ok ? 'bg-emerald-100 text-emerald-700' : 'bg-red-100 text-red-600'}`}
						aria-hidden="true"
					>
						<i class={`fa-solid ${c.ok ? 'fa-check' : 'fa-xmark'}`}></i>
					</span>
					<span>
						<span class="block text-xs font-bold text-slate-800">{c.label}</span>
						<span class="block text-xs text-slate-500">{c.detail}</span>
					</span>
				</li>
			{/each}
		</ul>
	</section>

	<!-- Peta alur belajar -->
	<section class="rounded-2xl border border-slate-200 bg-white p-4 sm:p-5" aria-label="Peta alur belajar">
		<div class="flex flex-wrap items-center justify-between gap-2">
			<h2 class="flex items-center gap-2 text-sm font-bold text-slate-900">
				<i class="fa-solid fa-diagram-project text-blue-600" aria-hidden="true"></i> Peta alur belajar
			</h2>
			<PathLegend />
		</div>
		{#if showPreview}
			<p class="mt-1.5 text-xs text-slate-500">Tampilan ini persis seperti yang dilihat peserta — tidak bisa diubah dari sini. Tutup pratinjau untuk kembali mengatur node.</p>
		{:else}
			<p class="mt-1.5 text-xs text-slate-500">Klik salah satu kotak untuk menambah lanjutan, mengubah isi node, atau menghapusnya. Node yang dipilih menampilkan tombol tambah, ubah, dan hapus.</p>
		{/if}
		<div class="mt-2 flex flex-wrap items-center gap-2">
			<button
				type="button"
				onclick={() => (showPreview = !showPreview)}
				aria-expanded={showPreview}
				class="inline-flex min-h-10 items-center gap-2 rounded-xl border border-slate-200 bg-white px-3.5 py-2 text-xs font-bold text-slate-700 transition-colors hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-blue-600"
			>
				<i class="fa-solid fa-eye" aria-hidden="true"></i> {showPreview ? 'Tutup pratinjau peserta' : 'Pratinjau ala peserta'}
			</button>
			{#if pathStatus !== 'draft'}
				<span class="text-[11px] font-medium text-slate-400">Struktur dikunci (Path {pathStatus === 'published' ? 'sudah publish' : 'diarsip'} — ubah via Path draft).</span>
			{/if}
		</div>
		{#if showPreview}
			<PathPreview
				nodeCount={nodes.length}
				layers={layers()}
				edges={edges}
				noteFor={layerNote}
				detailsOf={previewDetails}
			/>
		{:else if nodes.length === 0}
			<p class="mt-2 text-sm text-slate-500">Belum ada node. Tambahkan Course sebagai node pertama lewat tombol di bawah — node pertama otomatis menjadi START.</p>
			{#if pathStatus === 'draft'}
				<button
					type="button"
					onclick={() => openAddModal(true)}
					class="mt-2 inline-flex min-h-11 items-center gap-2 rounded-xl bg-slate-900 px-4 py-2.5 text-xs font-bold text-white transition-colors hover:bg-slate-700 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-900"
				>
					<i class="fa-solid fa-plus" aria-hidden="true"></i> Tambah node pertama
				</button>
			{/if}
		{:else}
			<PathRoadmap layers={layers()} {edges} noteFor={layerNote} tone="editor">
				{#snippet children(n)}
					<div>
						<PathNodeCard
							title={courseTitle(n.courseId)}
							selected={selectedNodeId === n.id}
							boxClasses={nodeBoxClasses(n)}
							ariaLabel={`Kelola node ${n.nodeKey}, instruktur: ${teacherLabel(n.courseId)}`}
							onopen={() => openPanel(n.id)}
						/>
									{#if selectedNodeId === n.id}
										{#if pathStatus === 'draft'}
										<div class="mt-1.5 flex justify-center gap-1.5" role="group" aria-label={`Aksi node ${n.nodeKey}`}>
											<button
												type="button"
												onclick={() => openAddModal()}
												title="Tambah node setelah ini"
												aria-label={`Tambah node setelah ${n.nodeKey}`}
												class="flex min-h-11 min-w-11 items-center justify-center rounded-xl bg-slate-900 p-2 text-white shadow-md transition-colors hover:bg-slate-700 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-900"
											>
												<i class="fa-solid fa-plus text-sm" aria-hidden="true"></i>
											</button>
											{#if options.some((o) => o.entryNodeId === n.id)}
												<button
													type="button"
													onclick={() => {
														const gid = options.find((o) => o.entryNodeId === n.id)?.groupId;
														if (gid) openGroupAddModal(gid);
													}}
													title="Tambah pilihan ke grup ini"
													aria-label={`Tambah pilihan ke grup node ${n.nodeKey}`}
													class="flex min-h-11 min-w-11 items-center justify-center rounded-xl bg-violet-600 p-2 text-white shadow-md transition-colors hover:bg-violet-700 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-violet-600"
												>
													<i class="fa-solid fa-code-branch text-sm" aria-hidden="true"></i>
												</button>
											{/if}
											<button
												type="button"
												onclick={openEditModal}
												title="Ubah node / kursus ini"
												aria-label={`Ubah node ${n.nodeKey}`}
												class="flex min-h-11 min-w-11 items-center justify-center rounded-xl bg-blue-600 p-2 text-white shadow-md transition-colors hover:bg-blue-700 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
											>
												<i class="fa-solid fa-pen text-sm" aria-hidden="true"></i>
											</button>
											<button
												type="button"
												onclick={() => {
													deleteNodeTarget = n;
													showDeleteNode = true;
												}}
												title="Hapus node ini"
												aria-label={`Hapus node ${n.nodeKey}`}
												class="flex min-h-11 min-w-11 items-center justify-center rounded-xl bg-white p-2 text-red-600 shadow-md ring-1 ring-red-200 transition-colors hover:bg-red-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-red-600"
											>
												<i class="fa-solid fa-trash-can text-sm" aria-hidden="true"></i>
											</button>
										</div>
										{:else}
										<p class="mt-1.5 text-center text-[11px] font-medium text-slate-400">Struktur dikunci (Path {pathStatus === 'published' ? 'published' : 'diarsip'}).</p>
										{/if}
					{/if}
					</div>
				{/snippet}
			</PathRoadmap>
		{/if}
	</section>


{/if}
</div>

{#if showEditModal}
	{@const en = selectedNodeId !== null ? nodeById.get(selectedNodeId) : undefined}
	{#if en}
		{@const eTeachers = teachersOf(en.courseId)}
		<div class="fixed inset-0 z-50 flex items-center justify-center overflow-y-auto bg-slate-900/50 p-4" role="dialog" aria-modal="true" aria-labelledby="edit-node-title">
			<div class="my-auto max-h-[90vh] w-full max-w-lg overflow-y-auto rounded-2xl bg-white p-5 shadow-2xl sm:p-6">
				<div class="flex items-start justify-between gap-2">
					<div>
						<h2 id="edit-node-title" class="text-base font-bold text-slate-900">Ubah “{en.nodeKey}”</h2>
						<p class="mt-0.5 text-xs text-slate-500">{courseTitle(en.courseId)}</p>
					</div>
					<button
						type="button"
						onclick={() => (showEditModal = false)}
						aria-label="Tutup dialog ubah"
						class="flex min-h-11 min-w-11 shrink-0 items-center justify-center rounded-xl p-2 text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700 focus-visible:outline-2 focus-visible:outline-blue-600"
					>
						<i class="fa-solid fa-xmark text-lg" aria-hidden="true"></i>
					</button>
				</div>
				<form
					class="mt-4 space-y-4"
					onsubmit={(e) => {
						e.preventDefault();
						void handleEditNode();
					}}
					aria-label="Ubah node dan kursus"
				>
					<fieldset class="rounded-xl border border-slate-100 p-3">
						<legend class="px-1 text-xs font-bold text-slate-700">Isi node</legend>
						<div>
							<label for="edit-node-key" class="mb-1 block text-xs font-bold text-slate-700">Nama pendek</label>
							<input id="edit-node-key" bind:value={editKey} placeholder="mis. js" class="w-full rounded-xl border border-slate-200 px-3 py-2.5 font-mono text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
						</div>
						<div class="mt-2 flex flex-wrap gap-3">
							<label class="flex items-center gap-1.5 text-xs font-medium text-slate-700">
								<input type="checkbox" bind:checked={editRequired} class="h-4 w-4 accent-blue-600" /> Wajib diselesaikan
							</label>
							<label class="flex items-center gap-1.5 text-xs font-medium text-slate-700" title="Node awal langsung terbuka begitu peserta mendaftar">
								<input type="checkbox" bind:checked={editStart} class="h-4 w-4 accent-blue-600" /> Node awal (START)
							</label>
						</div>
					</fieldset>
					<fieldset class="rounded-xl border border-slate-100 p-3">
						<legend class="px-1 text-xs font-bold text-slate-700">Isi kursus</legend>
						<div>
							<label for="edit-course-title" class="mb-1 block text-xs font-bold text-slate-700">Nama kursus</label>
							<input id="edit-course-title" bind:value={editTitle} class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
							<p class="mt-1 text-[11px] text-slate-400">{editTitle.trim().length}/120 karakter, minimal 10.</p>
						</div>
						<div>
							<label for="edit-course-desc" class="mb-1 block text-xs font-bold text-slate-700">Deskripsi kursus</label>
							<textarea id="edit-course-desc" rows="3" bind:value={editDesc} class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600"></textarea>
							<p class="mt-1 text-[11px] text-slate-400">{editDesc.trim().length}/5000 karakter, minimal 30.</p>
						</div>
						<div class="grid gap-3 sm:grid-cols-2">
							<div>
								<label for="edit-course-price" class="mb-1 block text-xs font-bold text-slate-700">Harga individual (Rp)</label>
								<input id="edit-course-price" type="number" min="0" max="100000000" step="1" bind:value={editPrice} class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
								<p class="mt-1 text-[11px] text-slate-400">0 = gratis.</p>
							</div>
							<div>
								<label for="edit-node-pos" class="mb-1 block text-xs font-bold text-slate-700" title="Urutan tampil node dalam satu lapisan peta">Urutan tampil</label>
								<input id="edit-node-pos" type="number" min="0" max="10000" step="1" bind:value={editPosition} class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
								<p class="mt-1 text-[11px] text-slate-400">0–10000, kecil tampil dulu dalam satu lapisan.</p>
							</div>
						</div>
						<div class="mt-2">
							<span class="mb-1 block text-xs font-bold text-slate-700">Instruktur kursus ini</span>
							{#if eTeachers.length > 1}
								<p class="mb-2 rounded-xl border border-amber-200 bg-amber-50 px-3 py-2 text-[11px] font-medium text-amber-800" role="alert">
									Kursus ini punya {eTeachers.length} instruktur. Pilih satu saja di bawah agar Path bisa dipublish.
								</p>
							{:else}
								<p class="mb-2 text-[11px] text-slate-500">
									Menetapkan instruktur baru akan menggantikan yang sekarang. Pastikan kursus selalu punya satu instruktur agar bisa dipublish.
								</p>
							{/if}
							{#if eTeachers.length === 0}
								<p class="rounded-xl border border-dashed border-slate-200 p-3 text-center text-xs font-medium text-slate-400">
									Belum ada instruktur — tetapkan di bawah.
								</p>
							{:else}
								<ul class="space-y-1.5">
									{#each eTeachers as t (t.id)}
										<li class="flex items-center justify-between gap-2 rounded-xl bg-slate-50 px-3 py-2 text-xs">
											<span class="min-w-0 truncate font-bold text-slate-800">{t.name}</span>
											<button
												type="button"
												disabled={teacherBusy === t.id}
												onclick={() => void handleUnassignTeacher(en.courseId, t.id, t.name)}
												class="inline-flex min-h-9 shrink-0 items-center gap-1 rounded-lg px-2.5 text-[11px] font-bold text-slate-400 transition-colors hover:bg-red-50 hover:text-red-600 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-red-600"
											>
												{#if teacherBusy === t.id}
													<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i>
												{/if}
												Lepas
											</button>
										</li>
									{/each}
								</ul>
							{/if}
							<div class="mt-2 flex gap-2">
								<label for="edit-teacher-email" class="sr-only">Email instruktur</label>
								<input id="edit-teacher-email" type="email" bind:value={editTeacherEmail} placeholder="email instruktur…" class="min-w-0 flex-1 rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
								<button
									type="button"
									disabled={teacherBusy === 'assign'}
									onclick={() => void handleAssignTeacher(en.courseId)}
									class="inline-flex min-h-11 shrink-0 items-center gap-1.5 rounded-xl bg-blue-600 px-3.5 py-2 text-xs font-bold text-white transition-colors hover:bg-blue-700 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-600"
								>
									{#if teacherBusy === 'assign'}
										<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i>
									{:else}
										<i class="fa-solid fa-plus" aria-hidden="true"></i>
									{/if}
									{eTeachers.length > 0 ? 'Ganti instruktur' : 'Tetapkan instruktur'}
								</button>
							</div>
						</div>
					</fieldset>
					{#if editError}
						<p class="text-xs font-medium text-red-600" role="alert">{editError}</p>
					{/if}
					<div class="flex gap-2">
						<button
							type="button"
							onclick={() => (showEditModal = false)}
							class="flex-1 rounded-xl border border-slate-200 px-4 py-2.5 text-xs font-bold text-slate-600 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-slate-500"
						>
							Batal
						</button>
						<button
							type="submit"
							disabled={acting === 'edit-node' || acting === 'assign' || typeof teacherBusy === 'number'}
							class="flex-1 rounded-xl bg-blue-600 px-4 py-2.5 text-xs font-bold text-white transition-colors hover:bg-blue-700 disabled:cursor-not-allowed disabled:opacity-60 focus-visible:outline-2 focus-visible:outline-blue-600"
						>
							{#if acting === 'edit-node'}
								<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Menyimpan…
							{:else}
								<i class="fa-solid fa-check" aria-hidden="true"></i> Simpan perubahan
							{/if}
						</button>
					</div>
				</form>
			</div>
		</div>
	{/if}
{/if}

{#if showAddModal}
	{@const fn = selectedNodeId !== null ? nodeById.get(selectedNodeId) : undefined}
	<div class="fixed inset-0 z-50 flex items-center justify-center overflow-y-auto bg-slate-900/50 p-4" role="dialog" aria-modal="true" aria-labelledby="add-course-title">
	<div class="my-auto max-h-[90vh] w-full max-w-lg overflow-y-auto rounded-2xl bg-white p-5 shadow-2xl sm:p-6">
		<div class="flex items-start justify-between gap-2">
			<div class="flex items-start gap-2">
				{#if addStep === 'form' && targetGroupId === null && nodes.length > 0}
					<button type="button" onclick={() => (addStep = 'intent')} aria-label="Kembali memilih alur" class="flex min-h-11 min-w-11 shrink-0 items-center justify-center rounded-xl p-2 text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700 focus-visible:outline-2 focus-visible:outline-blue-600">
						<i class="fa-solid fa-arrow-left text-lg" aria-hidden="true"></i>
					</button>
				{/if}
				<div>
					<h2 id="add-course-title" class="text-base font-bold text-slate-900">
{#if addStep === 'intent'}
						Tambah kursus setelah “{fn?.nodeKey ?? ''}”
{:else if targetGroupId !== null}
						Tambah pilihan ke grup “{groups.find((g) => g.id === targetGroupId)?.title ?? ''}”
{:else if nodes.length === 0}
						Tambah kursus pertama
{:else if addIntent === 'choice'}
						Kursus pilihan baru
{:else if addIntent === 'merge'}
						Titik gabung
{:else}
						Lanjutan biasa
{/if}
					</h2>
					<p class="mt-0.5 text-xs text-slate-500">
{#if addStep === 'intent'}
						Pilih alur penambahannya dulu.
{:else if targetGroupId !== null}
						Satu form untuk pilihan baru di grup ini.
{:else if nodes.length === 0}
						Node pertama otomatis menjadi titik awal (START).
{:else if addIntent === 'choice'}
						Pilihan pertama di grup baru — pilihan lain ditambahkan lewat tombol + di node ini setelah tersimpan.
{:else if addIntent === 'merge'}
						Pilih sumber penggabungannya, lalu isi kursusnya.
{:else}
						Sesudah node ini selesai, kursus ini terbuka.
{/if}
					</p>
				</div>
			</div>
			<button type="button" onclick={() => (showAddModal = false)} aria-label="Tutup dialog tambah kursus" class="flex min-h-11 min-w-11 shrink-0 items-center justify-center rounded-xl p-2 text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700 focus-visible:outline-2 focus-visible:outline-blue-600">
				<i class="fa-solid fa-xmark text-lg" aria-hidden="true"></i>
			</button>
		</div>
		{#if addStep === 'intent' && targetGroupId === null && nodes.length > 0}
			<div class="mt-4 space-y-2">
				<button type="button" onclick={() => { addIntent = 'next'; aKind = 'requires'; addError = ''; addStep = 'form'; }} class="flex min-h-[52px] w-full items-center gap-3 rounded-xl border border-slate-200 bg-white px-4 py-3 text-left transition-colors hover:border-blue-500 hover:bg-blue-50 focus-visible:outline-2 focus-visible:outline-blue-600">
					<i class="fa-solid fa-arrow-right text-blue-600" aria-hidden="true"></i>
					<span><span class="block text-sm font-bold text-slate-900">Lanjutan biasa</span><span class="block text-xs text-slate-500">Sesudah node ini selesai, kursus ini terbuka.</span></span>
				</button>
				<button type="button" onclick={() => { addIntent = 'choice'; aKind = 'branch'; addError = ''; addStep = 'form'; }} class="flex min-h-[52px] w-full items-center gap-3 rounded-xl border border-violet-200 bg-violet-50/50 px-4 py-3 text-left transition-colors hover:border-violet-500 focus-visible:outline-2 focus-visible:outline-violet-600">
					<i class="fa-solid fa-code-branch text-violet-600" aria-hidden="true"></i>
					<span><span class="block text-sm font-bold text-slate-900">Kursus pilihan (cabang)</span><span class="block text-xs text-slate-500">Peserta memilih di antaranya. Opsi berikutnya ditambah lewat tombol + di node ini.</span></span>
				</button>
				<button type="button" onclick={() => { addIntent = 'merge'; aKind = 'converge'; addError = ''; addStep = 'form'; }} class="flex min-h-[52px] w-full items-center gap-3 rounded-xl border border-blue-100 bg-blue-50/50 px-4 py-3 text-left transition-colors hover:border-blue-500 focus-visible:outline-2 focus-visible:outline-blue-600">
					<i class="fa-solid fa-link text-blue-600" aria-hidden="true"></i>
					<span><span class="block text-sm font-bold text-slate-900">Titik gabung</span><span class="block text-xs text-slate-500">Beberapa cabang bertemu di kursus ini.</span></span>
				</button>
			</div>
		{:else}
			<form
				class="mt-4 space-y-3"
				onsubmit={(e) => {
					e.preventDefault();
					if (targetGroupId !== null) void handleAddGroupCourse();
					else void (addMode === 'create' ? handleAddCourse() : handleAddExisting());
				}}
				aria-label={targetGroupId !== null ? 'Tambah pilihan ke grup' : addMode === 'create' ? 'Tambah kursus baru' : 'Pilih kursus yang ada'}
			>
			{#if addIntent === 'merge' && targetGroupId === null}
				<div class="rounded-xl border border-blue-100 bg-blue-50/50 p-3">
					<label for="add-dep" class="mb-1 block text-xs font-bold text-slate-700">Kapan node terbuka?</label>
					<select id="add-dep" bind:value={aDep} class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600">
						<option value="ANY">Cukup SALAH SATU cabang selesai (umum)</option>
						<option value="ALL">Wajib SEMUA cabang yang dipilih selesai</option>
					</select>
					<p class="mt-2 text-xs font-bold text-slate-700">Gabungkan dari node-node ini:</p>
					<div class="mt-1 max-h-36 space-y-1 overflow-y-auto rounded-lg border border-slate-200 bg-white p-2">
						{#each nodes as n (n.id)}
							<label class="flex min-h-[36px] cursor-pointer items-center gap-2 rounded-lg px-2 py-1 text-xs font-medium text-slate-700 hover:bg-slate-50">
								<input type="checkbox" checked={mergeSources.includes(n.id)} onchange={(e) => { const checked = (e.currentTarget as HTMLInputElement).checked; mergeSources = checked ? [...mergeSources, n.id] : mergeSources.filter((x) => x !== n.id); }} class="h-4 w-4 accent-blue-600" />
								<span class="font-mono font-bold">{n.nodeKey}</span> — {courseTitle(n.courseId)}
							</label>
						{/each}
					</div>
				</div>
			{/if}
			<div class="grid grid-cols-2 gap-1 rounded-xl bg-slate-100 p-1" role="tablist" aria-label="Sumber kursus">
				<button type="button" role="tab" aria-selected={addMode === 'create'} onclick={() => { addMode = 'create'; addError = ''; }} class={`rounded-lg px-3 py-2 text-xs font-bold transition-colors focus-visible:outline-2 focus-visible:outline-blue-600 ${addMode === 'create' ? 'bg-white text-slate-900 shadow' : 'text-slate-500 hover:text-slate-700'}`}>
					<i class="fa-solid fa-plus mr-1" aria-hidden="true"></i> Buat baru
				</button>
				<button type="button" role="tab" aria-selected={addMode === 'select'} onclick={() => { addMode = 'select'; addError = ''; }} class={`rounded-lg px-3 py-2 text-xs font-bold transition-colors focus-visible:outline-2 focus-visible:outline-blue-600 ${addMode === 'select' ? 'bg-white text-slate-900 shadow' : 'text-slate-500 hover:text-slate-700'}`}>
					<i class="fa-solid fa-list-check mr-1" aria-hidden="true"></i> Pakai yang ada
				</button>
			</div>
			{#if addMode === 'create'}
				<div>
					<label for="add-title" class="mb-1 block text-xs font-bold text-slate-700">Nama kursus <span class="text-red-500" aria-hidden="true">*</span></label>
					<input id="add-title" bind:value={cTitle} placeholder="cth. JavaScript Dasar" class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
					<p class="mt-1 text-[11px] text-slate-400">{cTitle.trim().length}/120 karakter, minimal 10.</p>
				</div>
				<div>
					<label for="add-teacher" class="mb-1 block text-xs font-bold text-slate-700">Instruktur <span class="text-red-500" aria-hidden="true">*</span></label>
					<select id="add-teacher" bind:value={cTeacherId} disabled={teachersLoading} class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600 disabled:opacity-60">
						<option value="">Pilih instruktur...</option>
						{#each teacherOptions as t (t.id)}
							<option value={t.id}>{t.name} — {t.email}</option>
						{/each}
					</select>
					{#if teachersLoading}<p class="mt-1 text-[11px] text-slate-400">Memuat daftar instruktur...</p>{/if}
					{#if !teachersLoading && teacherOptions.length === 0}<p class="mt-1 text-[11px] font-medium text-amber-600">Belum ada akun instruktur — undang dulu via Admin &gt; Undangan.</p>{/if}
				</div>
				<div>
					<label for="add-price" class="mb-1 block text-xs font-bold text-slate-700">Harga (Rp)</label>
					<input id="add-price" type="number" min="0" step="1" bind:value={cPrice} placeholder="cth. 50000" class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
					<p class="mt-1 text-[11px] text-slate-400">0 = gratis.</p>
				</div>
				<div>
					<label for="add-desc" class="mb-1 block text-xs font-bold text-slate-700">Deskripsi singkat <span class="text-red-500" aria-hidden="true">*</span></label>
					<textarea id="add-desc" rows="2" bind:value={cDescription} placeholder="Jelaskan isi kursus ini dalam beberapa kalimat…" class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600"></textarea>
					<p class="mt-1 text-[11px] text-slate-400">{cDescription.trim().length} karakter, minimal 30.</p>
				</div>
			{:else}
				<div>
					<label for="sel-query" class="mb-1 block text-xs font-bold text-slate-700">Cari kursus</label>
					<input id="sel-query" bind:value={selQuery} placeholder="ketik nama atau deskripsi…" class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
					<p class="mt-1 text-[11px] text-slate-400">{selCandidates().length} ditampilkan (maks 30); kursus yang sudah ada di Path disembunyikan agar tidak duplikat.</p>
				</div>
				<div>
					<label for="sel-course" class="mb-1 block text-xs font-bold text-slate-700">Kursus <span class="text-red-500" aria-hidden="true">*</span></label>
					<select id="sel-course" bind:value={selCourseId} onchange={() => void loadSelDetail()} class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600">
						<option value="">— Pilih kursus —</option>
						{#each selCandidates() as c (c.id)}
							<option value={c.id}>{c.title} · {c.status}{c.priceNominal > 0 ? ` · Rp${c.priceNominal}` : ' · GRATIS'}</option>
						{/each}
					</select>
				</div>
				{#if selLoading}
					<p class="text-xs text-slate-500">Memuat detail kursus…</p>
				{:else if selDetail}
					{@const st = selDetail}
					{@const stTeachers = teacherMap.get(st.id) ?? []}
					<div class="rounded-xl border border-slate-200 bg-slate-50 p-3 text-xs leading-relaxed text-slate-600">
						<p><span class="font-bold text-slate-800">{st.title}</span> · {st.status}{st.priceNominal > 0 ? ` · Rp${st.priceNominal}` : ' · GRATIS'}</p>
						<p class="mt-0.5 line-clamp-3">{st.description ?? '—'}</p>
						<p class="mt-1">Instruktur: {#if stTeachers.length === 1}{stTeachers.map((t) => t.name).join(', ')}{:else if stTeachers.length > 1}<span class="font-bold text-amber-700">ada {stTeachers.length} — pilih satu saja setelah dipasang</span>{:else}<span class="font-semibold text-amber-600">belum ada</span>{/if}</p>
					</div>
					{#if stTeachers.length === 0}
						<div>
							<label for="sel-teacher" class="mb-1 block text-xs font-bold text-slate-700">Instruktur <span class="text-red-500" aria-hidden="true">*</span></label>
							<select id="sel-teacher" bind:value={selTeacherId} disabled={teachersLoading} class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600 disabled:opacity-60">
								<option value="">Pilih instruktur...</option>
								{#each teacherOptions as t (t.id)}
									<option value={t.id}>{t.name} — {t.email}</option>
								{/each}
							</select>
							<p class="mt-1 text-[11px] text-slate-400">Kursus ini belum punya Instruktur — wajib tetapkan sebelum dipasang.</p>
						</div>
					{/if}
				{/if}
			{/if}
			{#if addError}
				<p class="text-xs font-medium text-red-600" role="alert">{addError}</p>
			{/if}
			<div class="flex gap-2">
				<button type="button" onclick={() => (showAddModal = false)} class="flex-1 rounded-xl border border-slate-200 px-4 py-2.5 text-xs font-bold text-slate-600 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-blue-600">Batal</button>
				<button type="submit" disabled={acting === 'add-course' || teachersLoading} class="flex-1 rounded-xl bg-slate-900 px-4 py-2.5 text-xs font-bold text-white transition-colors hover:bg-slate-700 disabled:opacity-60 focus-visible:outline-2 focus-visible:outline-slate-900">
					{#if acting === 'add-course'}<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Menyimpan...{:else if targetGroupId !== null}<i class="fa-solid fa-link" aria-hidden="true"></i> Tambah pilihan{:else if addMode === 'create'}<i class="fa-solid fa-plus" aria-hidden="true"></i> Buat dan pasang{:else}<i class="fa-solid fa-link" aria-hidden="true"></i> Pasang kursus{/if}
				</button>
			</div>
		</form>
		{/if}
	</div>
</div>
{/if}
{#if showEditInfo}
	<div class="fixed inset-0 z-50 flex items-center justify-center overflow-y-auto bg-slate-900/50 p-4" role="dialog" aria-modal="true" aria-labelledby="edit-info-title">
		<div class="my-auto max-h-[90vh] w-full max-w-lg overflow-y-auto rounded-2xl bg-white p-5 shadow-2xl sm:p-6">
			<div class="flex items-start justify-between gap-2">
				<div>
					<h2 id="edit-info-title" class="text-base font-bold text-slate-900">Ubah info Path</h2>
					<p class="mt-0.5 text-xs text-slate-500">Nama, deskripsi, sampul, dan harga paket. Hanya bisa diubah saat Path masih draft.</p>
				</div>
				<button
					type="button"
					onclick={() => (showEditInfo = false)}
					aria-label="Tutup dialog ubah info"
					class="flex min-h-11 min-w-11 shrink-0 items-center justify-center rounded-xl p-2 text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700 focus-visible:outline-2 focus-visible:outline-blue-600"
				>
					<i class="fa-solid fa-xmark text-lg" aria-hidden="true"></i>
				</button>
			</div>
			<form
				class="mt-4 space-y-3"
				onsubmit={(e) => {
					e.preventDefault();
					void handleSaveInfo();
				}}
				aria-label="Ubah info Path"
			>
				<div>
					<label for="edit-path-title" class="mb-1 block text-xs font-bold text-slate-700">Nama Path <span class="text-red-500" aria-hidden="true">*</span></label>
					<input id="edit-path-title" bind:value={pathTitle} class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
					<p class="mt-1 text-[11px] text-slate-400">Minimal 10 karakter · slug tidak dapat diubah.</p>
				</div>
				<div>
					<label for="edit-path-desc" class="mb-1 block text-xs font-bold text-slate-700">Deskripsi</label>
					<textarea id="edit-path-desc" rows="3" bind:value={pathDesc} class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600"></textarea>
				</div>
				<div>
					<label for="edit-path-cover" class="mb-1 block text-xs font-bold text-slate-700">URL sampul (opsional)</label>
					<input id="edit-path-cover" bind:value={pathCover} placeholder="https://… atau /api/v1/files/…/content" class="w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
				</div>
				<div>
					<label for="edit-path-price" class="mb-1 block text-xs font-bold text-slate-700">Harga paket (Rp)</label>
					<input id="edit-path-price" type="number" min="0" max="100000000" step="1" bind:value={priceInput} class="w-48 rounded-xl border border-slate-200 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-2 focus:outline-blue-600" />
					<p class="mt-1 text-[11px] text-slate-400">0 = gratis, peserta cukup mendaftar.</p>
				</div>
				{#if editInfoError}
					<p class="text-xs font-medium text-red-600" role="alert">{editInfoError}</p>
				{/if}
				<div class="flex gap-2">
					<button
						type="button"
						onclick={() => (showEditInfo = false)}
						class="flex-1 rounded-xl border border-slate-200 px-4 py-2.5 text-xs font-bold text-slate-600 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-slate-500"
					>
						Batal
					</button>
					<button
						type="submit"
						disabled={editInfoSaving}
						class="flex-1 rounded-xl bg-blue-600 px-4 py-2.5 text-xs font-bold text-white transition-colors hover:bg-blue-700 disabled:cursor-not-allowed disabled:opacity-60 focus-visible:outline-2 focus-visible:outline-blue-600"
					>
						{#if editInfoSaving}
							<i class="fa-solid fa-circle-notch fa-spin" aria-hidden="true"></i> Menyimpan…
						{:else}
							<i class="fa-solid fa-check" aria-hidden="true"></i> Simpan perubahan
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
	message="Path tidak tampil di katalog, tapi progres dan sertifikat peserta tetap utuh."
	confirmText="Ya, arsipkan"
	loading={archiving}
	onconfirm={() => void confirmArchive()}
	oncancel={() => (showArchive = false)}
/>

<WarningModal
	bind:open={showUnarchive}
	type="warning"
	title="Pulihkan Path dari Arsip?"
	message={unarchiveMessage}
	confirmText="Ya, pulihkan ke draft"
	loading={unarchiving}
	onconfirm={() => void confirmUnarchive()}
	oncancel={() => (showUnarchive = false)}
/>

<WarningModal
	bind:open={showDeleteNode}
	type="danger"
	title="Hapus node?"
	message={deleteNodeTarget
		? `Node "${deleteNodeTarget.nodeKey}" dihapus beserta relasinya. Course aslinya tidak ikut terhapus; progres peserta pada Course tersebut tetap utuh.`
		: ''}
	confirmText="Ya, hapus node"
	loading={deletingNode}
	onconfirm={() => void confirmDeleteNode()}
	oncancel={() => {
		deleteNodeTarget = null;
		showDeleteNode = false;
	}}
/>

