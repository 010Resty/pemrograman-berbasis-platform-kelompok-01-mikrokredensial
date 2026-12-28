# ARISTOTELES Backend

Backend platform mikrokredensial **ARISTOTELES**: Express + TypeScript + Drizzle ORM +
MySQL. Prefix API: `/api/v1`. Auth JWT via header `Authorization: Bearer <token>`.
Kontrak endpoint: `docs/API_CONTRACT.md`.

## Struktur aktual

```
backend/
├── src/
│   ├── app.ts                  # Mount router + middleware + error handler
│   ├── server.ts               # Entry point
│   ├── middlewares/
│   │   ├── auth.middleware.ts  # authenticate, requireRole, optionalAuthenticate
│   │   ├── rate-limit.middleware.ts  # limiter berlapis (publik/terautentikasi/sensitif/pembayaran/SSR internal)
│   │   ├── rate-limit.config.ts      # konfigurasi limiter dari env
│   │   └── rate-limit.store.ts       # store in-memory (default) / MySQL opsional (RATE_LIMIT_STORE=db)
│   ├── db/
│   │   ├── schema.ts           # 50 tabel Drizzle + indeks (tanpa kolom level kursus — 0044; tanpa sub-modul — 0045)
│   │   ├── index.ts            # Pool MySQL + DATABASE_URL/DB_HOST… fallback
│   │   ├── migrate.ts          # Runner migrasi (drizzle-orm migrator)
│   │   └── seed.ts             # Data demo dev (JANGAN di production; abort bila users terisi)
│   ├── utils/
│   │   ├── response.ts         # Tipe envelope {status,message,data}
│   │   └── mailer.ts           # SMTP Nodemailer (atau mode log bila tanpa SMTP)
│   └── modules/
│       ├── auth/               # register (selalu student), verify-email, login,
│       │                       # forgot/verify-reset-code/reset-password, refresh rotasi + grace, logout, me
│       ├── profile/            # profil milik sendiri (baca/ubah/hapus avatar)
│       ├── courses/            # kursus + kurikulum (modul/submodul/materi, versi K-08 + riwayat)
│       ├── categories/         # kategori kursus (publik + kelola admin)
│       ├── progress/           # tandai/batalkan selesai, progres saya + ringkasan
│       ├── quiz/               # bank soal + percobaan (nilai terbaik di server, agregat SQL)
│       ├── enrollments/        # enroll gratis + grant/revoke admin + audit
│       ├── submissions/        # kumpul tugas + nilai pengelola + antrean review (filter ?courseId=)
│       ├── certificates/       # kelayakan, terbit idempoten, verify publik, unduh PDF, cabut (eligibility batch)
│       ├── vouchers/           # buat/kelola admin + tukar atomik peserta + statistik 1-query (/stats)
│       ├── admin/              # kelola user + penugasan instruktur + laporan (agregat scoped per halaman)
│       ├── invitations/        # undangan instruktur (token hash) + aktivasi + terbit ulang
│       ├── applications/       # pengajuan instruktur publik (rate-limit) + tinjauan admin
│       ├── dashboard/          # ringkasan instruktur (+ helper statistik scoped untuk laporan)
│       ├── learning-paths/     # Learning Path Graf: builder admin, publish/unarchive/hapus, enroll, progres, cabang, akses course-in-path
│       ├── publish-requests/   # pengajuan penerbitan kursus instruktur → keputusan admin (pratinjau isi tanpa kunci di UI)
│       ├── doku/               # klien QRIS dinamis DOKU + verifikasi signature webhook
│       ├── uploads/            # upload base64 + serve berkas (assignment privat, varian ?w=)
│       ├── payments/           # QRIS dinamis DOKU (gateway) + manual lawas, lihat README di dalamnya
│       ├── promos/             # promo diskon/kurasi/patungan + usulan instruktur
│       ├── patungan/           # grup iuran patungan (lunas-semua baru grant)
│       └── revenues/           # bagi hasil instruktur (snapshot per bayar) + payout
├── drizzle/                    # Migrasi 0000–0045 + meta/_journal.json (0042 publish requests, 0043 rate-limit store, 0044 drop courses.level, 0045 drop submodules)
├── docs/
│   └── API_CONTRACT.md         # Kontrak endpoint dari kode aktual
├── uploads/                    # Byte berkas (nama UUID); metadata di tabel files
├── .env.example
└── package.json
```

## Setup environment

```bash
cp .env.example .env   # lalu isi nilai berikut
```

| Variabel | Wajib | Keterangan |
|---|---|---|
| `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, `DB_NAME` | ya (salah satu) | atau satu `DATABASE_URL=mysql://…` (diprioritaskan) |
| `JWT_SECRET` | ya | ≥32 karakter acak; server menolak start tanpa ini |
| `JWT_EXPIRES_IN` | tidak | default `15m` (access token pendek, untuk web + mobile) |
| `REFRESH_EXPIRES_DAYS` | tidak | default `30`; umur refresh token opaque sekali pakai (web + mobile) |
| `IMAGE_QUALITY_<KIND>`, `IMAGE_QUALITY_<KIND>_ALPHA`, `IMAGE_MAX_SIDE_PIXELS` | tidak | override kualitas WebP per kind (1–100) dan batas sisi px anti decompression-bomb (default 8000) |
| `REFRESH_REUSE_GRACE_MS` | tidak | default `60000`; jendela pakai-ulang refresh token yang masih diputar dari penerus (anti-nuke saat web + aplikasi refresh bersamaan) |
| `CORS_ORIGIN` | tidak | default `http://localhost:5173` |
| `FRONTEND_URL` | ya (production) | basis tautan undangan di email; server production menolak start bila kosong |
| `SEED_DEMO_PASSWORD` | tidak | hanya untuk `db:seed` (dev) |
| `MAIL_PROVIDER`, `SMTP_HOST/PORT/USER/PASS/SECURE`, `MAIL_FROM` | tidak | tanpa SMTP → mode `log` (OTP/undangan hanya ke konsol, untuk dev); `ethereal` = SMTP uji dev yang pesannya hanya tampil sebagai preview URL di log (bukan inbox asli, ditolak di production) |
| `OTP_EXPIRES_MIN`, `OTP_RESEND_COOLDOWN_SEC`, `OTP_MAX_ATTEMPTS` | tidak | default `10`, `60`, `5` |
| `AUTH_OTP_RATE_LIMIT_MAX/WINDOW_MS`, `SUBMIT_RATE_LIMIT_MAX/WINDOW_MS` | tidak | batas khusus OTP/pengajuan per IP (default 300 dan 60 per 15 menit; bucket per-IP sengaja longgar untuk banyak pengguna di balik satu NAT — proteksi utama di bucket per-akun) |
| `INTERNAL_SERVICE_TOKEN` | tidak | token SSR frontend→backend (server-only, ≥32 byte acak; dibandingkan timing-safe setelah hash). Kosong = jalur internal nonaktif (bucket eksternal biasa) |
| `RATE_LIMIT_STORE` | tidak | `db` = store MySQL (`rate_limit_counters`, migrasi 0043); selain itu in-memory (default) |
| `RATE_LIMIT_*` (per kelas) | tidak | override kuota/jendela limiter per kelas (publik, terautentikasi, sensitif, pembayaran, SSR internal) — lihat `rate-limit.config.ts` |
| `TRUST_PROXY` | tidak | `1` bila di belakang proxy tepercaya (IP klien dari header proxy) |

## Migrasi & seed

```bash
npm run db:generate   # buat migrasi baru dari schema (jangan edit 0000–0011)
npm run db:migrate    # terapkan ke DB sesuai .env
npm run db:seed       # DEV SAJA; abort bila tabel users sudah berisi data
```

## Menjalankan server & pengujian

```bash
npm run dev     # tsx watch src/server.ts (http://localhost:3000)
npm run build   # tsc → dist/
npm start       # node dist/server.js
npm test        # seluruh suite (360 tes hijau; DB tes terisolasi per file, dibuat+DROP otomatis)
npm run mail:check  # kirim email tes (butuh SMTP)
```

Catatan: `uploads/` dipakai bersama tes integrasi — file dummy 42-byte berekstensi
`.pdf` di dalamnya adalah sisa upload dari tes (nama UUID acak), bukan data pengguna.

## Kebijakan keamanan ringkas

- Identitas selalu dari JWT (`authenticate`); peran via `requireRole`; skor/nilai/
  kelulusan dihitung server, tidak pernah dari klien.
- OTP: 6 digit, hash SHA-256 di DB, kedaluwarsa 10 menit, cooldown kirim ulang 60 detik,
  maks 5x salah (baris OTP dihapus) — berlaku untuk verifikasi email dan reset password.
- Endpoint OTP (`register`, `verify-email`, `resend-verification`, lupa/reset
  password) dibatasi ganda: per akun (hash email, 10x per 15 menit) dan per IP
  (300x per 15 menit); pengajuan publik 60x per 15 menit per IP. Bucket per-IP
  longgar by design untuk banyak pengguna di balik satu NAT (lab kampus) —
  perlindungan akun tetap di bucket per-akun + cooldown progresif login.
- Rate limiting berlapis: baca publik, baca/tulis terautentikasi, sensitif
  OTP/login (bucket akun+IP ganda dengan cooldown progresif), pembuatan
  pembayaran (webhook DOKU limiter terpisah), dan SSR internal bertoken
  (`INTERNAL_SERVICE_TOKEN`, token bucket). Algoritma sliding-window untuk kelas
  interaktif/sensitif; store default in-memory satu instance, opsional MySQL
  (`RATE_LIMIT_STORE=db`) — Redis tidak dipakai. Respons katalog publik
  menyertakan header cache; token internal valid memakai bucket terpisah.
- Kunci kuis tidak keluar ke peserta; berkas assignment hanya untuk
  pemilik/pengampu terkait/admin.
- Tulis sensitif (grant, nilai, terbit/cabut sertifikat, voucher, user,
  undangan) dicatat di `audit_logs` dalam transaksi yang sama.
