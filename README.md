# JUDUL PROJECT
## Aristoteles (Artificial Intelligence Research, Innovation, Science, Technology, and Engineering Laboratory for Education and Systems)

# ANGGOTA
1. Rayyan (2024520047)
2. Ahmad Farizi (2024520011)
3. Mohammad Khoirun Nizam (2024520069)
4. Resty Amylia Margareta (2024520010)

# PEMBAGIAN PERAN

# TENTANG APLIKASI

ARISTOTELES adalah platform pembelajaran mikrokredensial: katalog pelatihan publik,
portal belajar peserta, pengelolaan kursus instruktur, dan administrasi (pengguna,
instruktur, kursus, voucher, undangan, sertifikat, pembayaran, promo/patungan,
bagi hasil).

Kursus dapat berdiri sendiri **atau** dirangkai menjadi **Learning Path** (Graf
berarah: lanjutan biasa, cabang pilihan, dan titik gabung). Halaman publik
`/pelatihan` adalah **Roadmap** Learning Path; peserta menemukan jalur lewat
`/user/paths` (web) / tab **Path** (Android). Membeli paket Path memberikan akses
ke semua course di dalamnya (prasyarat DAG tetap berlaku), dan course juga bisa
dibeli satuan. Kedalaman kesulitan ditentukan posisi course di Path (paling awal
= pemula, makin dalam makin lanjut) — kolom `level` kursus sudah dihapus dari
database (migrasi `0044`), dan konsep sub-modul juga dihapus (`0045`):
hierarki hanya modul → materi dengan kunci belajar sekuensial penuh
(K-07 revisi 2026-12-22). Sertifikat terbit **per course yang tuntas** (K-05),
bukan per modul. Instruktur mengajukan penerbitan kursus draft; admin
menyetujui/menolak dari halaman Publikasi Kursus setelah memeriksa pratinjau isi
kursus tanpa kunci.

Aturan bisnis K-01–K-08 disepakati 2026-10-24 (K-05 diperbarui 2026-12-16);
status implementasi per fitur lihat
`frontend/web/docs/04-inventaris-fitur.md` — keputusan bukan bukti sudah selesai di kode.

# STRUKTUR REPO

| Direktori | Isi |
|---|---|
| `frontend/web/` | SvelteKit 2 + Svelte 5 + TypeScript + Tailwind CSS 4 (aplikasi web). Lihat `frontend/web/README.md`. |
| `frontend/shared/` | Kontrak API + skenario uji K-01–K-08 dipakai bersama web + Android. Lihat `frontend/shared/README.md`. |
| `frontend/android/` | Aplikasi Flutter login-first tanpa landing page: peserta (Beranda, **Path**, Kursus Saya, Aktivitas, Profil), instruktur, admin. Lihat `frontend/android/README.md`. |
| `backend/` | Express + TypeScript + Drizzle ORM + MySQL, prefix API `/api/v1`. Lihat `backend/README.md`. |
| `frontend/web/docs/` | Dokumentasi proyek: ringkasan (`01`), rute (`02`), arsitektur (`03`), status fitur (`04`), kebutuhan backend (`05`), aturan bisnis K-01–K-08 (`06`), risiko (`07`), keputusan (`09`). |

# CARA MENJALANKAN (RINGKAS)

Prasyarat: Node.js, MySQL berjalan, backend dulu baru frontend.

```sh
# 1) Backend
cd backend
cp .env.example .env   # isi DB_* / DATABASE_URL dan JWT_SECRET (min. 32 karakter acak)
npm install
npm run db:migrate
npm run dev            # http://localhost:3000

# 2) Frontend web (terminal lain)
cd frontend/web
npm install
npm run dev            # http://localhost:5173 (port dikunci strictPort)
npm run check          # type-check + validasi Svelte
```

Opsional: `PUBLIC_API_BASE_URL` (frontend) bila backend tidak di `http://localhost:3000`;
tanpa SMTP, email OTP/undangan hanya tercatat di log konsol backend (`MAIL_PROVIDER=log`).
Untuk SSR internal frontend→backend, isi `INTERNAL_SERVICE_TOKEN` (≥32 byte acak) yang
**sama** di `.env` backend dan frontend; nilai ini server-only dan tidak pernah terekspos
ke browser. Rate-limit default in-memory; `RATE_LIMIT_STORE=db` memakai store MySQL
(migrasi `0043`) bila ingin berbagi antar-instance — Redis tidak dipakai.

# STATUS JUJUR (audit statis + uji 2026-12-22)

- Autentikasi nyata via backend (JWT + OTP email + undangan instruktur + refresh
  rotasi + login UNIRA backend-to-backend). Tidak ada akun demo di bundle;
  pendaftaran publik selalu peran student (K-01).
- Backend: 22 modul, 105 endpoint di kontrak bersama `frontend/shared/`,
  **360/360 tes hijau** (`npm test`), migrasi s.d. `0045` (termasuk store
  rate-limit MySQL `0043`, penghapusan kolom `courses.level` `0044`, dan
  penghapusan sub-modul `0045` — hierarki kini modul → materi dengan kunci
  sekuensial penuh K-07 revisi).
  Kecuali transport DOKU, semua logika bisnis inti nyata (transaksional + Zod + audit).
- Learning Path (Graf) sudah end-to-end di web dan Android peserta; model Tahap
  (staged) tidak lagi dipakai UI (endpoint backend-nya dormant). Di database dev
  saat ini ada draft Path berisi course, tetapi **belum ada Path published** —
  bagian Path di landing/publik akan terisi otomatis setelah admin publish.
- Rate limiting berlapis (baca publik, baca/tulis terautentikasi, OTP/login
  akun+IP dengan cooldown progresif, pembuatan pembayaran, webhook DOKU terpisah,
  SSR internal bertoken) dengan sliding-window/token-bucket; default in-memory.
- Pembayaran via **QRIS dinamis DOKU** (`frontend/web/src/routes/user/pembayaran/`,
  `frontend/android/lib/features/payment/`): pindai QR → nominal tampil otomatis
  → webhook memverifikasi → akses dibuka. Tanpa konfigurasi DOKU, backend
  menjawab 503 jujur (tanpa QR palsu); pemetaan endpoint live menunggu API spec
  DOKU (`backend/src/modules/doku/` + `backend/src/modules/payments/README.md`).
- Frontend web: `npm run check` 0 errors 0 warnings; semua portal memanggil
  backend nyata (tanpa `DEMO_ACCOUNTS`/`VALID_CODES`/`purchaseCourse`); proxy tugas
  502 jujur bila backend offline. Lihat `frontend/web/README.md`.
- Detail per fitur (sudah jalan / sebagian / mock / belum ada) dan skenario uji K-01–K-08:
  `frontend/web/docs/04-inventaris-fitur.md` dan `frontend/web/docs/07-risiko-dan-validasi.md`.
- Kontrak bersama web+Android: `frontend/shared/` (contractVersion 1.7.0, sinkron
  dengan backend; bila beda, perilaku backend aktual yang menang).
