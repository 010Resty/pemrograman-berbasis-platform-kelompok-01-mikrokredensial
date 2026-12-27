# `frontend/shared/` — Kontrak API + Skenario Uji Multi-Platform

Direktori ini adalah **satu-satunya acuan kontrak** yang dipakai bersama
aplikasi web (`frontend/web`, SvelteKit/TypeScript) dan aplikasi Android
(`frontend/android`, Flutter/Dart).

## Kenapa ada direktori ini

Klien web dan Android ditulis dalam bahasa berbeda sehingga **tidak bisa
berbagi kode** API client. Yang dibagi adalah kontrak:

- `contract/envelope.md` — bentuk respons, skema auth, konvensi umum.
- `contract/endpoints.json` — daftar endpoint yang dipakai aplikasi
  (machine-readable; bisa dipakai generator klien / test).
- `scenarios/k-01-k-08.md` — skenario uji HTTP per aturan bisnis.
  Kedua platform wajib lolos skenario yang sama.

Kontrak normatif lengkap tetap `backend/docs/API_CONTRACT.md`.
Bila keduanya berbeda, yang menang adalah perilaku backend aktual
(verifikasi dengan test integrasi backend).

Versi terkini `1.8.0` (111 endpoint): mencakup Learning Path (Graf) —
katalog/detail publik, builder admin (course/node/edge/cabang, publish,
arsip/pulihkan/hapus), enroll peserta, akses/progres, seleksi cabang, dan
klaim sertifikat per course, serta pembayaran paket Path
(`POST /paths/:id/payments`). Field/filter `level` kursus sudah dihapus
dari kontrak dan backend (migrasi `0044`); kedalaman ditentukan posisi
course di Path. Sejak 1.8.0 endpoint pengajuan penerbitan kursus
(`publish-requests`, 6 endpoint: instruktur minta/riwayat/seen + admin
daftar/approve/reject) juga masuk mirror ini — sebelumnya hanya ada di
kontrak backend.

## Aturan perubahan

1. Backend berubah → perbarui `endpoints.json` + `scenarios/` + `CHANGELOG.md`
   dalam commit yang sama.
2. Jangan menambah endpoint di sini yang tidak ada di backend.
3. Versi kontrak mengikuti versi backend (`package.json` backend).

## Konsumsi

- Web: `frontend/web/src/lib/api/*.ts` mengikuti kontrak ini (termasuk
  `learning-paths.ts` untuk Path Graf).
- Android (Flutter): `lib/features/*_api.dart` mengikuti `endpoints.json`
  (termasuk `features/path/path_api.dart` + model bertipe `path_models.dart`);
  Portal peserta memakai kontrak yang sama (tab Path, roadmap, cabang,
  konteks Path pada progres/kuis/tugas). Uji dengan skenario + tes mock HTTP
  di `frontend/android/test/` dan `frontend/web/tests/`.
