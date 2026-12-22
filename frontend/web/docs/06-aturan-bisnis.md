# 06 — Aturan Bisnis ARISTOTELES (K-01–K-08)

> Pisahkan fakta kode dari aturan final. `[Terverifikasi]` = perilaku kode saat ini (2026-11-24). `[Keputusan pengguna]` = aturan disepakati 2026-10-24 (diperbarui 2026-11-02). `[Belum diputuskan]` = butuh jawaban.

## Peran [Keputusan pengguna]

- Admin: buat/undang instruktur, buat/kelola voucher, terbit/cabut sertifikat, kelola data.
- Instruktur: kelola kurikulum + materi + ambang kuis + nilai tugas.
- Peserta: belajar, kerjakan kuis/tugas, tukar voucher, terima sertifikat bila syarat terpenuhi.

## K-01 Undangan instruktur [Keputusan pengguna]

- Hanya admin dapat membuat/mengundang instruktur fase awal. Tanpa pendaftaran bebas.
- Alur [Keputusan pengguna 2026-11-02]: admin buat undangan (email+nama) → token 1x pakai kedaluwarsa 7 hari → pendaftar atur password sendiri → akun aktif; klik link = aktivasi, tanpa OTP.
- Status [Terverifikasi]: backend undangan + SMTP + aktivasi; `register/+page.svelte` selalu buat student (pilihan teacher hanya informatif); UI admin label bahasa ganda.

## K-02 Kuis [Keputusan pengguna]

- Tanpa batas percobaan. Acuan = nilai terbaik. Default 70, instruktur dapat ubah per kuis. Lulus bertahan walau coba berikut lebih rendah. Riwayat persisten di backend.
- Uji: coba 60 lalu 80 → lulus pakai 80; coba 90 lalu 50 → tetap lulus.
- Status [Terverifikasi]: agregat SQL di server (`COUNT/MAX/lulus-menempel`); `QuizMaterial` tampilkan terbaik + riwayat; `DEFAULT_PASS_SCORE` + `normalizePassScore` + indeks memori di `quiz-drafts.ts`.

## K-03 Voucher [Keputusan pengguna]

- Resmi, hanya admin buat/kelola, 1 voucher = 1 akun + 1 kursus, tukar kode oleh peserta, validasi 4 cocok (akun, kursus, kode, status) di backend, 1x pakai, status `Aktif/Digunakan/Dinonaktifkan`, tetap tersedia sampai dipakai/dinonaktifkan, catat penerima+kursus+waktu+status, anti-race tanpa akses ganda. Masa berlaku opsional.
- Jenis `diskon` (opsi A, disepakati pemilik produk): potongan harga persen (1–100) atau nominal rupiah, dipakai saat bayar, hangus saat pembayaran disetujui. Jenis `personal`/`umum` tetap akses penuh dan TIDAK dapat ditukar di halaman pembayaran.
- Status [Terverifikasi]: tukar atomik + statistik 1-query + validasi tanpa hangus; UI label bahasa ganda.

## K-04 Materi [Keputusan pengguna + perilaku sesuai, Terverifikasi]

- Perilaku: navigasi Berikutnya memanggil `markDone` di `user/kursusku/.../+page.svelte`; kuis via `onPass`, tugas via `onSubmit`.
- Aturan: materi biasa selesai via Berikutnya, tanpa tombol terpisah. Berikutnya tidak meluluskan kuis/tugas.

## K-05 Sertifikat kursus [Keputusan pengguna 2026-12-16 — menggantikan "sertifikat per modul" 2026-11-02]

- Satu sertifikat per kursus yang tuntas; tidak ada lagi sertifikat per modul. Otomatis terbit bila seluruh modul bermateri tuntas: materi wajib selesai + kuis wajib lulus + tugas wajib penuhi syarat. Identitas = nama+email+judul kursus+tanggal+kode verifikasi + tautan cek `/verifikasi` (tanpa NIM/foto). Baris sertifikat modul lama tetap tersimpan sebagai riwayat (tidak diterbitkan lagi).
- Status [Terverifikasi]: gate otomatis agregat kursus + PDF + verify publik + QR + cabut beralasan; terbit ulang pasca-cabut ditolak 409.

## K-06 Tugas [Keputusan pengguna]

- Kumpul ulang tanpa batas sampai lulus. Belum lulus = belum penuhi sertifikat. Nilai pakai rubrik. Simpan riwayat berkas+waktu+nilai+feedback+status di backend.
- Rubrik seragam nasional [Keputusan pengguna 2026-11-02]: 3 kriteria tetap (Kelengkapan, Ketepatan isi, Kerapian), bobot sama, rata-rata = nilai.
- Status [Terverifikasi]: `AssignmentMaterial` izinkan `revising` tanpa batas; rata-rata dihitung server; keputusan eksplisit di UI penilaian.

## K-07 Sekuensial modul + materi [Keputusan pengguna 2026-12-22]

- Sub-modul dihapus: hierarki hanya modul → materi. Peserta tidak bisa lompat materi maupun lompat modul — materi/modul berikutnya terkunci sampai semua materi sebelumnya (urut modul lalu posisi) selesai [Keputusan pengguna 2026-12-22, menggantikan aturan 2026-11-02]. Sertifikat tetap satu per kursus yang tuntas (K-05).
- Status [Terverifikasi]: UI web+Android mengunci global per kursus (`isMaterialLockedInCourse`/`isModuleLocked`); gate Path (`PATH_LOCKED`) tetap ditegakkan server untuk konteks Path; copy pembayaran diperbarui ("belajar berurutan dari modul pertama").

## K-08 Perubahan materi [Keputusan pengguna]

- Tidak hapus progres otomatis. Ulang hanya materi terdampak bila perubahan penting. Catat perubahan + terdampak + alasan + status.
- Penting [Keputusan pengguna 2026-11-02] = ubah isi kuis/tugas/ambang lulus atau hapus materi; ringan = typo/format/sampul/judul. Diputus instruktur pemilik kursus.
- Status [Terverifikasi]: `expectedUpdatedAt` + 409 `MATERIAL_CONFLICT` + audit + `GET /materials/:id/changes`; progres tidak terhapus; riwayat tampil di editor.
