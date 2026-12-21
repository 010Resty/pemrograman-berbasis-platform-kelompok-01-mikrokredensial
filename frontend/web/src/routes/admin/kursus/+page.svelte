<script lang="ts">
	import PageHeader from '$lib/components/ui/PageHeader.svelte';
	import CourseManager from '$lib/components/admin/CourseManager.svelte';

	/**
	 * CRUD kursus admin (halaman khusus): tambah, ubah (termasuk status
	 * draf/terbit/arsip), tugaskan pengampu, dan hapus permanen via
	 * CourseManager. Hapus di sini permanen dari server; berbeda dengan
	 * hapus node di Learning Path yang hanya melepas relasi alur.
	 */
</script>

<svelte:head>
	<title>Kursus — Admin Aristoteles</title>
	<meta name="description" content="Kelola kursus platform Aristoteles: tambah, ubah, arsipkan, dan hapus permanen." />
</svelte:head>

<div class="page-wrap page-stack">
	<PageHeader
		eyebrow="Admin · Katalog"
		title="Kelola Kursus"
		description="Tambah, ubah, arsipkan, tugaskan pengampu, dan hapus permanen kursus. Hapus permanen berbeda dengan menghapus node di Learning Path — kursus ikut hilang dari server."
	/>

	<CourseManager />
</div>
