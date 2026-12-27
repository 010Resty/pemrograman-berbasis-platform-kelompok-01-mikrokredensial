# ARISTOTELES Android (Tahap 3–5 multi-platform)

Aplikasi Flutter login-first — **tanpa rute publik, tanpa landing page**.
Pengguna wajib masuk (atau daftar + OTP) sebelum melihat konten apa pun.

## Struktur

```
lib/
  main.dart            # entry point + tumpukan layar auth + SplashGate
  core/
    config.dart        # API_BASE_URL via --dart-define (default emulator)
    api_client.dart    # envelope ketat {status,message,data} + timeout 15 dtk
    models.dart        # AppUser, AppRole, AuthPayload (cermin kontrak shared)
    auth_api.dart      # endpoint auth 1:1 kontrak (tanpa logika bisnis)
    session.dart       # access di memori, refresh di secure storage
  widgets/
    app_logo.dart      # logo + wordmark (cermin web Logo.svelte)
    auth_background.dart # gradien biru + bercak (latar semua layar auth)
    app_top_bar.dart   # TopAppBar peserta + SectionHeader (judul + aksi)
    course_card.dart   # kartu kursus bersama (tanpa rating/instruktur palsu)
    metric_tile.dart   # ubin metrik angka+label (dashboard/Kursus Saya)
    app_progress_bar.dart # progress bar standar + semantik persen
    loading_button.dart # tombol CTA lebar-penuh dengan state sibuk
    activity_tile.dart # baris timeline aktivitas (tanpa skor/kejadian palsu)
    google_g_icon.dart # ikon "G" multicolor (tanpa dep baru)
    section_header.dart # judul section + aksi "Lihat Semua"
  shared_ui.dart       # state loading/error/kosong, formatIDR, konfirmasi
  features/
    auth/              # splash, login, register, verify OTP, lupa/reset
    home/              # router + home per peran + beranda peserta + top bar
    catalog/           # Kursusku, detail kursus (CourseHeader/ModuleSection/MaterialTile
                       # reusable), materi kaya (rich_material_text: Tiptap terstruktur +
                       # media), kuis (termasuk media soal), tugas (feedback + rubrik)
    path/              # Learning Path peserta: katalog tab Path (pengganti Jelajahi),
                       # detail roadmap berlapis, pilihan cabang, sertifikat per course
    learning/          # API belajar: progres, kuis, tugas, enrollment (konteks Path)
    activity/          # timeline pembayaran + sertifikat (+ filter)
    promo/             # daftar + detail kampanye promo (tanpa kuota palsu)
    payment/           # bayar QRIS, unggah bukti, polling
    certificate/       # sertifikat saya, unduh PDF, verifikasi publik
    profile/           # lihat + ubah profil (+ avatar, kata sandi, keluar)
    instructor/        # kursusku (+ panel ajukan penerbitan untuk kursus draft), antrean penilaian + rubrik, sertifikat, pendapatan, ajukan promo
    admin/             # dasbor, laporan, peserta, undangan, voucher, verifikasi bayar
test/
  envelope_test.dart   # unit parser envelope + model (tanpa jaringan)
  api_contract_test.dart # kontrak endpoint vs mock HTTP (tanpa backend)
  bottom_nav_test.dart # widget bottom nav per peran + menu "Lainnya" (tanpa jaringan)
  activity_feed_test.dart # gabung + urut + label grup timeline (tanpa backend)
  promo_api_test.dart  # parsing promo + detail 404 → null (tanpa backend)
  student_dashboard_test.dart # render beranda + pintasan redirect tab (mock HTTP)
  path_layers_test.dart  # layering roadmap Graf (paritas web) + peran node
  path_models_test.dart  # parsing model Path bertipe (detail/access/progres)
  rich_material_text_test.dart # renderer Tiptap kaya + ekstraksi id video
  ...
```

Kontrak acuan: `frontend/shared/` (envelope, 111 endpoint, skenario K-01–K-08, contractVersion 1.8.0 — termasuk 6 endpoint `publish-requests` untuk pengajuan penerbitan instruktur).

Navigasi peserta: tab tengah kini **Path** (`PathCatalogPage`: Path Saya +
katalog Path terbit) menggantikan tab Jelajahi/semua kursus satuan — katalog
satuan tetap dibuka sebagai halaman penuh dari tab Path/dashboard. Warna dan
font tetap token bawaan tema (`AppColors` biru `#004AC6`, Material/Roboto);
field `level` kursus tidak ada lagi di model maupun UI (kedalaman ditentukan
posisi course di Path).

Aset brand (`assets/logo/`, disalin dari `frontend/web/src/lib/assets/logo/`;
tiap platform membundel asetnya sendiri):
- `aristoteleslogo.png` — logo utama (dipakai `AppLogo` di splash + auth).
- `unira.jpeg` — logo ko-branding UNIRA (siap dipakai bila layar butuh).

## Cara jalan

```sh
cd frontend/android
flutter pub get

# Emulator Android (10.0.2.2 = localhost mesin host):
flutter run

# Backend di URL lain:
flutter run --dart-define=API_BASE_URL=https://api.domain.id/api/v1
```

## Verifikasi

```sh
flutter analyze   # 0 issue
flutter test      # 118 tes: envelope, model, kontrak endpoint, dashboard, Path, renderer materi, patungan, voucher/pengguna/promo admin, kelayakan + authoring instruktur (mock HTTP)
```

> Windows: bila username Windows mengandung spasi, `flutter test/run`
> bisa gagal membangun native-assets (`objective_c` hook). Solusi:
> pindahkan pub cache ke path tanpa spasi, mis. `C:\pub-cache`, lalu
> `setx PUB_CACHE C:\pub-cache` (permanen, buka terminal baru) dan
> `flutter pub get` ulang.
>
> Bila drive C: penuh (menyebabkan `flutter pub get`/build gagal dan IDE
> menampilkan semua package merah), arahkan ke folder di drive lain
> tanpa spasi, mis. `<repo>\frontend\android\.pub-cache` (sudah
> di-gitignore) via `setx PUB_CACHE <path-itu>`, lalu `flutter pub get`
> ulang dan muat ulang jendela VS Code. Jangan menghapus `.pub-cache`
> setelahnya — `package_config.json` menunjuk ke sana; bila dihapus,
> jalankan `flutter pub get` lagi.
>
> `flutter build apk --debug` terverifikasi sukses 2026-12-27
> (setelah dependensi media `video_player`/`webview_flutter`/
> `audioplayers`/`pdfx` ditambahkan; build pertama mengunduh Gradle +
> dependensi native sehingga lama).

## Status penyelesaian batasan sebelumnya

- ✅ Avatar profil dapat diubah dari aplikasi: pilih dari galeri
  (`image_picker`, downscale klien) → validasi JPG/PNG/WebP ≤2MB →
  `POST /uploads {kind: avatar}` → `PATCH /me/profile {avatarFileId}`.
  Hapus via `DELETE /me/profile/avatar`. Cermin web
  (`ProfileEditor.svelte` + `uploads.ts` + `profile.ts`).
- ✅ Cache offline (tanpa dep baru, `path_provider`):
  `lib/core/offline_cache.dart` menyimpan JSON `{savedAt, data}` per kunci
  dengan TTL (katalog 15 mnt, profil 30 mnt). Katalog + Profil menampilkan
  data tersimpan + spanduk "Offline" bila backend tak terjangkau.
  Cache dibersihkan saat logout agar data akun tak tertinggal.
- ✅ Notifikasi: polling lokal tiap 60 detik selama halaman Notifikasi aktif
  + pull-to-refresh + lencana BARU jujur via `lib/core/notification_center.dart`
  (diff vs terakhir dilihat di secure storage). Tanpa Firebase.
- ✅ Keluar semua perangkat: dialog keluar menawarkan "Perangkat ini" vs
  "Semua perangkat" (`POST /auth/logout` tanpa body mencabut semua sesi,
  cermin kontrak `API_CONTRACT.md` §2 + `SessionManager.logout(allDevices)`).

## Learning Path & material kaya (peserta)

- **Path**: katalog dengan section “Path Saya” (progres per Path), detail berisi
  roadmap berlapis (`PathRoadmapView`: node kotak per course, warna+ikon status
  selesai/terbuka/terkunci, cabang menyamping), pilih/batal cabang, lanjut belajar
  dalam konteks Path (`pathEnrollmentId` ke progres/kuis/tugas; gate
  `PATH_LOCKED` ditangani), dan klaim sertifikat per course. Dashboard
  memprioritaskan node Path berikutnya yang terbuka pada kartu lanjut belajar.
- **Material**: dokumen Tiptap dirender terstruktur (heading, paragraf bermark
  termasuk tautan, daftar, kutipan, blok kode, gambar termasuk `data:` URI,
  embed YouTube/Vimeo/berkas, audio, lampiran PDF) via `RichMaterialText`;
  media pada soal kuis tampil, dan riwayat tugas menampilkan feedback + rubrik.
  Media tertanam (`lib/features/catalog/embedded_media.dart`): YouTube/Vimeo
  via `webview_flutter`, berkas video via `video_player`, audio via
  `audioplayers`, PDF via `pdfx` — audio/PDF diunduh ber-auth lewat
  `ApiClient.downloadBytes` lalu diputar/ditampilkan lokal (tile eksternal
  via `url_launcher` sebagai cadangan). Dependensi baru: `video_player`,
  `webview_flutter`, `audioplayers`, `pdfx`.

## Paritas UI yang dilengkapi (cermin web)

- **Admin**: voucher penuh (statistik, buat Personal/Umum/Diskon, disable/enable,
  detail + riwayat penukaran), detail/edit pengguna (+ grant/revoke enrollment
  peserta; peran tetap read-only mengikuti `PATCH /admin/users/:id` backend),
  undangan kirim-ulang/cabut, edit kampanye promo + kelola kursus anggota,
  builder Path lengkap (edit info/node, judul+hapus grup cabang, kelola
  instruktur node, checklist publish per-instruktur).
- **Instruktur**: kelola kurikulum kursus yang diampu (CRUD modul/materi semua
  jenis incl. bank soal & brief tugas, K-08 `expectedUpdatedAt` + riwayat) dan
  halaman kelayakan sertifikat per kursus/peserta. Buat/ubah info kursus tetap
  hak admin — backend menolak teacher (`POST/PATCH /courses` admin-only, sama
  seperti web).
- **Peserta**: patungan penuh (setup grup dengan validasi username, grup saya,
  detail grup: undangan terima/tolak, bayar iuran + unggah bukti — iuran via
  DOKU ditolak backend `PATUNGAN_DOKU_PENDING`, batal grup), cover profil
  (unggah/hapus `kind: profile_cover`), sertifikat tersimpan permanen di
  direktori dokumen aplikasi (+ tombol Bagikan terpisah), halaman Notifikasi
  (polling 60 dtk + lencana BARU via `NotificationCenter`, bell peserta).

## Batasan tersisa (disengaja)

- Push FCM asli (Firebase project + `google-services.json` +
  `firebase_messaging`) belum dipasang — butuh setup native + kredensial
  Firebase yang belum diputuskan. Polling + lencana lokal di atas adalah
  pengganti sementara yang jujur.
- Online-first: tulis (bayar, kumpul tugas, kuis) tetap butuh koneksi;
  yang di-cache hanya baca (katalog, profil).
