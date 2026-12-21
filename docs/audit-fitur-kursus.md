# Laporan Audit Fitur Kursus

> Tanggal: 2026-12-15 · Auditor: agen (kode + dokumen, tanpa menjalankan migrasi ulang)
> Cakupan: seluruh fitur terkait **kursus** — status draft/published, alur pengajuan
> penerbitan baru (instruktur meminta → admin menyetujui), builder Learning Path
> (staged vs legacy), sampul kursus, serta dokumen yang mengklaim perilaku kursus.
> Kondisi kerja saat audit: perubahan fitur kursus berstatus **uncommitted (WIP)**,
> belum di-push. Metode: baca kode + route + skema + tes, silang dengan 6 dokumen
> di `docs/`, `frontend/web/docs/`, `backend/docs/`, `README.md`.
> Berkas `.docx` di `docs/` tidak diaudit (biner, tidak terbaca sebagai teks).

## Ringkasan eksekutif

| Area | Verdict |
|---|---|
| Backend alur pengajuan penerbitan (modul `publish-requests`, migrasi 0042) | ✅ Sesuai desain, 3/3 tes hijau, full suite 345/345 |
| UI instruktur (panel + chip + bell) | ✅ Terpasang dan terhubung ke endpoint yang benar |
| UI admin (halaman `publikasi-kursus` + nav + bell) | ✅ Terpasang; 1 celah kecil (F3) |
| Dokumentasi API backend (`API_CONTRACT.md` §3b) | ✅ Sudah diperbarui |
| Kontrol langsung status kursus (draft↔published) di UI | ❌ Tidak ada di mana pun (F2) |
| Kode mati terkait kursus (`CourseManager`, `admin/courses/`) | ❌ Ada, klaim dokumen jadi salah (F1) |
| Dokumen proyek (`docs/`, `frontend/web/docs/`, `README.md`) | ❌ Kedaluwarsa di 7 titik (F5) |
| Paritas Android + kontrak shared | ❌ Endpoint baru tidak dicakup (F4) |
| Halaman peserta untuk Path staged | ⚠️ Masih legacy, publish staged masih diblokir (F6, pra-ada) |

## 1. Alur baru pengajuan penerbitan — audit per lapisan

Keputusan yang diaudit: full sekaligus, pengaju = pengampu/pembuat (`canManageCourse`),
tolak wajib alasan + boleh ajukan ulang, antrean admin = halaman baru + bell.

### 1.1 Backend — SESUAI
- Tabel `course_publish_requests` ada di `backend/src/db/schema.ts` (+ index status/
  course/by) dan migrasi `backend/drizzle/0042_course_publish_requests.sql` +
  entri idx 42 di `drizzle/meta/_journal.json`. Diverifikasi fisik: tabel ada di
  DB dev `aristoteles`.
- Endpoint (terdaftar di `backend/src/app.ts` via `publish-request.routes.ts`):
  `POST /instructor/courses/:id/publish-request`, `GET /instructor/publish-requests`,
  `POST /instructor/publish-requests/seen`, `GET /admin/publish-requests`,
  `POST /admin/publish-requests/:id/approve|reject` — cocok dengan §3b API_CONTRACT.
- Aturan ditegakkan di `publish-request.service.ts`: 403 `NOT_YOUR_COURSE`,
  404 `COURSE_NOT_FOUND`/`REQUEST_NOT_FOUND`, 409 `COURSE_NOT_DRAFT`/
  `REQUEST_EXISTS`/`REQUEST_DECIDED`, 400 note penolakan kosong, 401 tanpa token.
  Approve atomik (request approved + `courses.status='published'` + audit
  `publish.request.*`).
- Tes `publish-requests.test.ts` 3/3 hijau; terdaftar di skrip `npm test`;
  full suite **345/345** (342 lama + 3 baru), `npx tsc --noEmit` bersih.

### 1.2 UI instruktur — SESUAI
- `CoursePublishPanel.svelte` tampil hanya untuk kursus server berstatus draft
  (`kursusku/[courseId]/+page.svelte:433-434`, guard `serverMode && serverCourse`
  + `courseStatus === 'draft'` di dalam panel). Tidak ada kontrol status langsung —
  konsisten dengan aturan "terbit milik admin".
- Chip antrean di `kursusku/+page.svelte`, tandai-dibaca saat halaman dibuka,
  bell + entri dropdown di `instruktur/+layout.svelte`. `npm run check` 0/0.

### 1.3 UI admin — SESUAI, 1 catatan (F3)
- Halaman `admin/publikasi-kursus/+page.svelte` (filter, setujui + modal,
  tolak + alasan wajib), nav `Katalog → Publikasi Kursus` + badge, bell +
  dropdown di `admin/+layout.svelte`. `WarningModal` dipakai dengan API yang
  benar (`bind:open`).

### 1.4 Sampul kursus — SESUAI, tidak ada perubahan perilaku
- Batas: JPG/PNG/WebP (magic bytes), **maks 4 MB** (`KIND_MAX_BYTES.cover`,
  frontend juga menolak >4 MB), sisi maks **8000 px** (`IMAGE_MAX_SIDE_PIXELS`),
  tanpa batas minimal, rasio bebas. Output: resize proporsional maks lebar
  **1600 px** → WebP q80 + varian 320–1600 (`image-presets.ts`,
  `image-optimization.service.ts`). Rekomendasi tampilan 1600×900 hanya
  rekomendasi, bukan aturan.

## 2. Temuan yang BELUM SESUAI dan perlu diperbaiki

### F1. Klaim "kelola Course" di admin tidak lagi benar (kode mati)
- Fakta: `frontend/web/src/lib/components/admin/CourseManager.svelte`
  (dropdown Status Diterbitkan/Draf/Diarsipkan) **tidak diimpor di file mana pun**
  di `frontend/web/src` — komponen mati. Folder `routes/admin/courses/` kosong
  (tidak ada `+page.svelte`), jadi rute `/admin/courses` tidak ada.
- Dokumen yang salah:
  - `frontend/web/docs/02-peta-rute-dan-alur.md:42` — "`CourseManager` embedded untuk kelola Course".
  - `frontend/web/docs/02-peta-rute-dan-alur.md:50` — "Kelola Course embedded".
  - `docs/routing.md:21` — mencantumkan `courses` di bawah Admin.
- Perbaikan (pilih satu): (a) hapus klaim + hapus file mati + hapus folder kosong;
  (b) hidupkan kembali sebagai halaman `admin/courses` (pekerjaan lebih besar).
  Rekomendasi: (a) sekarang — alur resmi kini lewat Pengajuan Penerbitan.

### F2. Tidak ada UI untuk mengubah status kursus secara langsung
- Fakta: `PATCH /courses/:id` (termasuk `status`) admin-only dan bekerja
  (terbukti via tes), tetapi tidak ada tombol/form di portal mana pun yang
  memanggilnya dengan `status`. Modal "Ubah" di detail Learning Path
  (`admin/learning-paths/[pathId]/+page.svelte:842-847`) hanya mengirim
  judul/deskripsi/harga. Portal instruktur memang dilarang
  (`kursusku/[courseId]/+page.svelte:227-228`).
- Dampak: admin tidak bisa menerbitkan tanpa pengajuan, tidak bisa
  menurunkan published→draft/archived dari UI, dan alur darurat (mis. kursus
  bermasalah harus segera tak-terbit) harus lewat API mentah.
- Perbaikan: tambah kontrol Status di halaman `admin/publikasi-kursus`
  (mis. tombol "Arsipkan"/"Terbitkan langsung" per baris riwayat) atau di
  modal Ubah kursus. Prioritas menengah — bukan bug alur baru, tapi celah
  operasional.

### F3. Approve tidak memverifikasi ulang status kursus (celah kecil, backend)
- Fakta: `approvePublishRequest` (`publish-request.service.ts`) langsung
  `SET status='published'` tanpa mengecek status terkini. Skenario: kursus
  diarsipkan admin via API saat pengajuan pending → approve menerbitkannya
  kembali tanpa peringatan.
- Perbaikan: tolak 409 `COURSE_NOT_DRAFT` bila status saat approve bukan
  `draft` (pengecualian: `published` boleh dianggap idempoten-sukses), +
  1 kasus tes. Prioritas rendah-menengah.

### F4. Paritas Android + kontrak shared
- Fakta: `frontend/android/` tidak mengandung endpoint pengajuan penerbitan;
  `frontend/shared/contract/endpoints.json` juga tidak mendaftarkannya
  (konsisten dengan pengajuan promo yang sama-sama absen — jadi ini pola,
  bukan kelalaian satu fitur). `frontend/shared/CHANGELOG.md` berhenti di
  1.6.0 (2026-11-24) — tidak ada entri untuk migrasi 0042 maupun 6 endpoint
  baru.
- Perbaikan: daftarkan 6 endpoint ke `endpoints.json` + entri CHANGELOG
  (1.7.0) bila kontrak itu masih dipakai sebagai acuan; putuskan cakupan
  Android (apakah instruktur-Android boleh mengajukan). Prioritas rendah,
  butuh keputusan.

### F5. Dokumen kedaluwarsa (7 titik)
| # | Berkas:baris | Klaim | Fakta kini | Aksi |
|---|---|---|---|---|
| 1 | `docs/database-setup.md` §1, §5–7 | migrasi s/d `0035`, ~30 tabel, tes 241, DB `aristotle` | migrasi **0042** (+`course_publish_requests`, +tabel staged), tes **345**, DB dev terverifikasi `aristoteles` | Perbarui angka + nama DB + sebut tabel baru |
| 2 | `docs/database-setup.md:77` | "jangan edit manual" journal | jurnal 0042 ditulis manual mengikuti pola 0038–0041 yang memang manual | Klarifikasi pengecualian pola migrasi semantik |
| 3 | `docs/routing.md:21` | rute admin `courses` | folder kosong, rute tidak ada (lihat F1) | Hapus dari daftar; tambah `publikasi-kursus` |
| 4 | `docs/routing.md` backend | daftar modul tanpa publish-requests | modul ke-21 ada | Tambah 1 baris |
| 5 | `docs/tautan-video-pengujian.md:8` | `npm test` 241/241 | 345/345 | Perbarui |
| 6 | `frontend/web/docs/02:42,50`, `04:3`, `07:3`, `README.md:57` | `CourseManager` embedded; tes 241; 20 modul/~150 endpoint; migrasi 0035 | lihat F1; tes 345; **21 modul**; migrasi 0042 | Perbarui keempatnya sekaligus |
| 7 | `frontend/web/docs/02:35,49`, `04` | alur instruktur tanpa pengajuan penerbitan | panel + bell + Kursusku chip ada | Tambahkan 2–3 baris alur di `02` + baris fitur di `04` |

### F6. Pra-ada, terkait tampilan kursus: peserta Path staged masih legacy
- Fakta: `routes/user/paths/[pathId]/` tidak mengandung logika staged
  (`builderMode`/`fetchStagedTree` hanya dipakai di rute admin), dan publish
  Path staged masih 422 `PATH_STAGED_PUBLISH_UNSUPPORTED`. Pratinjau admin
  staged sudah bergaya peserta, tetapi peserta belum punya tampilan staged.
- Perbaikan: di luar lingkup alur penerbitan ini; catat sebagai pekerjaan
  tahap publish-staged. Tidak menghalangi fitur kursus.

## 3. Daftar perbaikan prioritas (file tujuan jelas)

- **P0 (kebenaran dokumen):** F1 — hapus klaim `CourseManager`/rute `courses`
  di `frontend/web/docs/02-peta-rute-dan-alur.md:42,50` + `docs/routing.md:21`
  (atau hidupkan halamannya); hapus file mati
  `frontend/web/src/lib/components/admin/CourseManager.svelte` + folder kosong
  `routes/admin/courses/` bila memilih hapus.
- **P0 (kebenaran dokumen):** F5 — perbarui angka (0042/345/21 modul/nama DB)
  di `docs/database-setup.md`, `docs/tautan-video-pengujian.md`,
  `frontend/web/docs/02,04,07`, `README.md`; tambah baris fitur
  pengajuan penerbitan di `02` + `04` + `docs/routing.md`; tambah entri
  `frontend/shared/CHANGELOG.md` bila kontrak shared masih dirawat.
- **P1 (fungsional):** F2 — kontrol status langsung untuk admin
  (di `admin/publikasi-kursus/`).
- **P1 (kebenaran backend):** F3 — guard status di `approvePublishRequest`
  + 1 tes.
- **P2 (keputusan dulu):** F4 — kontrak shared + cakupan Android; F6 —
  tampilan peserta staged + validasi publish staged.

## Catatan kecil non-kursus (ditemukan saat audit, tidak masuk prioritas)
- `routes/[lang]/tentang/untuk-siapa/` hanya berisi `+page.server.ts` tanpa
  `+page.svelte` — satu-satunya folder rute seperti itu; `docs/routing.md`
  mengklaim rute `/[lang]/tentang/**` ada. Perlu dipastikan halaman tampil
  (atau hapus klaim/folder bila sisa eksperimen).
- `CurriculumEditor.svelte` warisan memang tidak dipakai — tetapi ini sudah
  dicatat benar di `frontend/web/docs/04-inventaris-fitur.md:27`, jadi bukan
  temuan baru dan tidak perlu aksi.

## Lampiran: bukti verifikasi
- `npx tsc --noEmit` (backend): bersih. `npm run check` (web): 0/0.
- `npm test`: 345/345 (termasuk `publish-requests.test.ts` 3/3: ajukan +
  penolakan 403/409, approve menerbitkan + approve ganda 409, reject wajib
  alasan + baca keputusan + ajukan ulang).
- Migrasi 0042 diterapkan ke DB dev; tabel `course_publish_requests` terkonfirmasi ada.
- Grep repo: `CourseManager` 0 referensi di `frontend/web/src`;
  `builderMode|fetchStagedTree` hanya di rute admin learning-paths;
  `publish-request` 0 hit di `frontend/android` dan `shared/contract`.
