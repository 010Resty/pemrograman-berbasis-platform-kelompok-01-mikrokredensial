import nodemailer, { type Transporter } from "nodemailer";
import { z } from "zod";

/**
 * Pengiriman email via Nodemailer SMTP (satu-satunya pengirim asli):
 * OTP verifikasi, OTP reset password, dan undangan instruktur.
 *
 * Driver dipilih lewat `MAIL_PROVIDER`:
 * - `smtp` : SMTP via nodemailer (Gmail / Mailtrap / VPS). Satu-satunya
 *   driver yang mengirim ke inbox asli; wajib di production.
 * - `ethereal` : SMTP uji ethereal.email (dev saja) — pesan dikirim
 *   sungguhan lewat SMTP tetapi hanya tampil sebagai preview URL di log,
 *   TIDAK masuk inbox penerima. Ditolak saat production.
 * - `log`  : cetak ke console (default dev bila SMTP belum diisi).
 *
 * Aturan port/secure yang ditegakkan (fail-fast, pesan Indonesia):
 * - Port 465  → `SMTP_SECURE=true`  (implicit TLS).
 * - Port 587/25 → `SMTP_SECURE=false` (STARTTLS).
 *
 * Gmail wajib memakai App Password 16 huruf + 2-Step Verification aktif
 * (password login biasa selalu ditolak Google). Spasi pada App Password
 * yang disalin dari popup Google otomatis dihapus.
 *
 * Rahasia (SMTP_PASS) hanya dibaca dari environment,
 * tidak pernah di-hardcode di sini dan tidak pernah dikembalikan ke klien.
 */

export type MailProvider = "smtp" | "log" | "ethereal";

const booleanFromEnv = z.preprocess((value) => {
  if (typeof value === "boolean") return value;
  if (typeof value !== "string") return undefined;
  const s = value.trim().toLowerCase();
  if (s === "true") return true;
  if (s === "false") return false;
  return value;
}, z.boolean());

const smtpEnvSchema = z
  .object({
    provider: z.preprocess(
      (value) => {
        if (typeof value !== "string") return value;
        const s = value.trim().toLowerCase();
        // Nilai lama (provider Resend sudah dihapus) — fallback otomatis.
        if (s === "resend") {
          console.warn(
            "[mailer] MAIL_PROVIDER=resend tidak didukung lagi; pakai smtp/ethereal/log."
          );
          return undefined;
        }
        return s === "" ? undefined : s;
      },
      z.enum(["smtp", "log", "ethereal"]).optional()
    ),
    host: z.string().trim().max(255).optional(),
    port: z.coerce
      .number()
      .int("SMTP_PORT harus bilangan bulat")
      .min(1, "SMTP_PORT harus 1-65535")
      .max(65535, "SMTP_PORT harus 1-65535")
      .default(587),
    user: z.string().trim().max(320).optional(),
    // App Password Google ditampilkan "xxxx xxxx xxxx xxxx" — spasi dihapus.
    pass: z.preprocess(
      (value) => (typeof value === "string" ? value.replace(/\s+/g, "") : value),
      z.string().max(1024).optional()
    ),
    secure: booleanFromEnv.default(false),
    from: z.string().trim().max(320).optional(),
  })
  .superRefine((cfg, ctx) => {
    const wantsSmtp =
      cfg.provider === "smtp" || (!cfg.provider && !!cfg.host);
    if (cfg.provider === "smtp" || (!cfg.provider && (!!cfg.host || !!cfg.user))) {
      if (!cfg.host) {
        ctx.addIssue({
          code: "custom",
          path: ["SMTP_HOST"],
          message: "SMTP_HOST wajib diisi bila MAIL_PROVIDER=smtp",
        });
      }
      if (!cfg.user) {
        ctx.addIssue({
          code: "custom",
          path: ["SMTP_USER"],
          message: "SMTP_USER wajib diisi bila MAIL_PROVIDER=smtp",
        });
      }
    }
    if (!wantsSmtp) return;
    if (cfg.port === 465 && !cfg.secure) {
      ctx.addIssue({
        code: "custom",
        path: ["SMTP_SECURE"],
        message:
          "Port 465 wajib SMTP_SECURE=true (implicit TLS). Pasangan benar: 465+true, 587/25+false.",
      });
    } else if ((cfg.port === 587 || cfg.port === 25) && cfg.secure) {
      ctx.addIssue({
        code: "custom",
        path: ["SMTP_SECURE"],
        message:
          "Port 587/25 wajib SMTP_SECURE=false (STARTTLS). Pasangan benar: 465+true, 587/25+false.",
      });
    }
  });

export type SmtpConfig = z.infer<typeof smtpEnvSchema>;

/** Baca + validasi konfigurasi SMTP dari environment (fail-fast). */
export const getSmtpConfig = (): SmtpConfig => {
  const parsed = smtpEnvSchema.safeParse({
    provider: process.env.MAIL_PROVIDER,
    host: process.env.SMTP_HOST,
    port: process.env.SMTP_PORT,
    user: process.env.SMTP_USER,
    pass: process.env.SMTP_PASS,
    secure: process.env.SMTP_SECURE,
    from: process.env.MAIL_FROM,
  });
  if (!parsed.success) {
    const detail = parsed.error.issues
      .map((i) => `${i.path.join(".") || "config"}: ${i.message}`)
      .join("; ");
    throw new Error(`Konfigurasi SMTP tidak valid — ${detail}`);
  }
  return parsed.data;
};

export const getMailProvider = (): MailProvider => {
  const cfg = getSmtpConfig();
  if (cfg.provider) return cfg.provider;
  // Default aman: bila SMTP terisi pakai SMTP, bila tidak pakai log.
  if (cfg.host) return "smtp";
  return "log";
};

export const getMailFrom = (): string => {
  const cfg = getSmtpConfig();
  return cfg.from || cfg.user || "ARISTOTELES <noreply@localhost>";
};

/**
 * Validasi konfigurasi email saat boot (fail-fast di production,
 * peringatan jelas di development). Mengubah risiko ".env belum diisi"
 * dari kegagalan diam-diam saat kirim menjadi pesan startup yang
 * bisa ditindaklanjuti — tanpa pernah mencetak rahasia.
 * Di production, SMTP dan FRONTEND_URL wajib benar: server menolak
 * start bila salah satunya belum diisi (tautan undangan yang salah
 * domain lebih buruk daripada deploy yang tertahan).
 */
export const checkMailEnvAtBoot = (): void => {
  const prod =
    (process.env.NODE_ENV || "development").trim().toLowerCase() === "production";
  try {
    const cfg = getSmtpConfig();
    if (prod && cfg.provider === "ethereal") {
      throw new Error(
        "MAIL_PROVIDER=ethereal hanya untuk development (preview saja, bukan inbox asli). Production wajib MAIL_PROVIDER=smtp + SMTP_HOST/SMTP_PORT/SMTP_USER/SMTP_PASS."
      );
    }
    if (prod && !cfg.host && cfg.provider !== "smtp") {
      throw new Error(
        "SMTP belum dikonfigurasi. Wajib di production: MAIL_PROVIDER=smtp + SMTP_HOST/SMTP_PORT/SMTP_USER/SMTP_PASS (+ SMTP_SECURE=true bila port 465). Lihat backend/.env.example."
      );
    }
    if (!prod && cfg.provider === "ethereal") {
      console.log(
        "[mail] MAIL_PROVIDER=ethereal aktif (dev) — email dikirim via SMTP ethereal.email dan hanya tampil sebagai preview URL di log, TIDAK masuk inbox asli."
      );
    } else if (!cfg.host) {
      console.warn(
        "[mail] SMTP belum diisi → mode log (email hanya dicetak ke console). Isi SMTP_* di backend/.env untuk pengiriman asli."
      );
    } else {
      console.log(`[mail] SMTP aktif (${cfg.host}:${cfg.port}, secure=${cfg.secure})`);
    }
    warmMailTransport(getMailProvider());
    if (!process.env.FRONTEND_URL?.trim()) {
      if (prod) {
        throw new Error(
          "FRONTEND_URL wajib diisi di production (domain publik frontend, mis. https://domain-anda.id) agar tautan undangan di email benar. Lihat backend/.env.example."
        );
      }
      console.warn(
        "[mail] FRONTEND_URL kosong → tautan undangan fallback ke APP_URL/localhost (cukup untuk dev)."
      );
    }
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    if (prod) throw new Error(`[mail] ${message}`);
    console.warn(`[mail] ${message} → mode log sampai diperbaiki.`);
  }
};

const isGmailUser = (user: string | undefined): boolean =>
  !!user && /@(gmail|googlemail)\.com$/i.test(user.trim());

/** Peringatan App Password Gmail (tidak throw — provider lain bebas). */
const warnGmailAppPassword = (cfg: SmtpConfig): void => {
  if (!isGmailUser(cfg.user)) return;
  if ((cfg.pass ?? "").length !== 16) {
    console.warn(
      "[mailer] SMTP_USER Gmail terdeteksi tapi SMTP_PASS bukan 16 huruf. " +
        "Gmail menolak password login biasa — aktifkan 2-Step Verification lalu " +
        "buat App Password (Google Account → Keamanan → App passwords) dan isi " +
        "16 hurufnya ke SMTP_PASS."
    );
  }
};

let smtpTransport: Transporter | null = null;
let smtpTransportKey = "";

function getSmtpTransport(): Transporter {
  const cfg = getSmtpConfig();
  if (!cfg.host || !cfg.user) {
    throw new Error("SMTP_HOST/SMTP_USER belum dikonfigurasi");
  }
  warnGmailAppPassword(cfg);
  const key = JSON.stringify({
    h: cfg.host,
    p: cfg.port,
    u: cfg.user,
    w: cfg.pass ?? "",
    s: cfg.secure,
  });
  if (smtpTransport && smtpTransportKey === key) return smtpTransport;
  // Pool: handshake TLS+AUTH sekali per koneksi, dipakai ulang antar kirim
  // (tanpa pool tiap OTP membuka koneksi baru — terukur ±4 dtk/kirim).
  smtpTransport = nodemailer.createTransport({
    pool: true,
    maxConnections: 10,
    maxMessages: 100,
    host: cfg.host,
    port: cfg.port,
    secure: cfg.secure,
    auth: { user: cfg.user, pass: cfg.pass ?? "" },
  });
  smtpTransportKey = key;
  return smtpTransport;
}

async function sendViaSmtp(
  to: string,
  subject: string,
  html: string
): Promise<void> {
  await getSmtpTransport().sendMail({ from: getMailFrom(), to, subject, html });
}

// --- Ethereal (dev-only): SMTP sungguhan, pesan hanya jadi preview ---
let etherealTransport: Transporter | null = null;
let etherealTransportPromise: Promise<Transporter> | null = null;

async function getEtherealTransport(): Promise<Transporter> {
  if (etherealTransport) return etherealTransport;
  etherealTransportPromise ??= (async () => {
    const account = await nodemailer.createTestAccount();
    etherealTransport = nodemailer.createTransport({
      pool: true,
      maxConnections: 5,
      maxMessages: 100,
      host: account.smtp.host,
      port: account.smtp.port,
      secure: account.smtp.secure,
      auth: { user: account.user, pass: account.pass },
    });
    console.log(
      `[mailer:ethereal] akun uji dibuat: ${account.user} @ ${account.smtp.host}:${account.smtp.port} (dev saja — email TIDAK masuk inbox asli)`
    );
    return etherealTransport;
  })();
  return etherealTransportPromise;
}

/**
 * Pemanasan transporter saat boot (tanpa memblokir start): kirim pertama
 * oleh pengguna tidak lagi membayar handshake TLS+AUTH (dan untuk
 * ethereal: pembuatan akun uji). Untuk SMTP asli, verify() juga
 * memvalidasi kredensial sejak awal — password salah langsung terlihat
 * di log startup, bukan saat register pertama.
 */
function warmMailTransport(provider: MailProvider): void {
  try {
    if (provider === "ethereal") {
      // verify() membuka koneksi pool sejak boot (akun saja belum cukup:
      // koneksi SMTP dibuat lazy pada kirim pertama).
      void getEtherealTransport()
        .then((t) => t.verify())
        .catch((e: unknown) => {
          console.warn(
            `[mail] pemanasan ethereal gagal (akan dicoba lagi saat kirim pertama): ${e instanceof Error ? e.message : String(e)}`
          );
        });
    } else if (provider === "smtp") {
      const cfg = getSmtpConfig();
      if (!cfg.host || !cfg.user) return;
      void getSmtpTransport()
        .verify()
        .then(() => {
          console.log("[mail] SMTP terverifikasi (koneksi + auth OK)");
        })
        .catch((e: unknown) => {
          console.warn(
            `[mail] SMTP belum bisa dipakai: ${e instanceof Error ? e.message : String(e)}`
          );
        });
    }
  } catch {
    // Konfigurasi tidak valid sudah dilaporkan jalur boot normal.
  }
}

async function sendViaEthereal(
  to: string,
  subject: string,
  html: string
): Promise<void> {
  const transport = await getEtherealTransport();
  const info = await transport.sendMail({
    from: getMailFrom(),
    to,
    subject,
    html,
  });
  const preview = nodemailer.getTestMessageUrl(info);
  console.log(
    `[mailer:ethereal] ${subject} -> ${to}: ${preview || "(preview tidak tersedia)"}`
  );
}

const escapeHtml = (value: string): string =>
  value
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");

const otpHtml = (
  title: string,
  intro: string,
  code: string,
  recipientName?: string | null
): string => {
  const trimmedName = recipientName?.trim();
  const greeting = trimmedName ? `Halo ${trimmedName},` : "Halo,";
  // Warna teks dipatok eksplisit per elemen + latar kontainer putih agar
  // kontras aman di mode terang maupun mode gelap klien email (tanpa latar
  // eksplisit, teks abu di atas kanvas gelap klien sulit terbaca).
  return `
<div style="background-color:#ffffff;padding:24px 0">
<div style="font-family:Arial,sans-serif;max-width:480px;margin:0 auto;padding:24px;border:1px solid #e2e8f0;border-radius:16px;background-color:#ffffff;color:#0f172a">
  <h2 style="color:#1d4ed8;margin:0 0 8px">${escapeHtml(title)}</h2>
  <p style="color:#475569;font-size:14px">${escapeHtml(greeting)}</p>
  <p style="color:#475569;font-size:14px">${escapeHtml(intro)}</p>
  <div style="font-size:32px;font-weight:bold;letter-spacing:8px;text-align:center;background-color:#eff6ff;border-radius:12px;padding:16px;margin:16px 0;color:#1e3a8a">${escapeHtml(code)}</div>
  <p style="color:#475569;font-size:13px">Cara memakai kode ini:</p>
  <ol style="color:#475569;font-size:13px;padding-left:20px;margin:0 0 8px">
    <li>Salin 6 digit kode di atas.</li>
    <li>Tempel pada halaman verifikasi ARISTOTELES.</li>
    <li>Selesaikan dalam 10 menit sebelum kedaluwarsa.</li>
  </ol>
  <p style="color:#64748b;font-size:12px">Kode kedaluwarsa dalam 10 menit. Jangan bagikan ke siapa pun, termasuk pihak yang mengaku dari ARISTOTELES. Jika Anda tidak meminta kode ini, abaikan email ini dan pastikan akun Anda aman.</p>
</div>
</div>`;
};

const invitationHtml = (opts: {
  name: string | null;
  inviteUrl: string;
  expiresAt: Date;
}): string => {
  const greeting = opts.name ? `Halo ${opts.name},` : "Halo,";
  const expiry = opts.expiresAt.toLocaleDateString("id-ID", {
    day: "numeric",
    month: "long",
    year: "numeric",
  });
  return `
<div style="font-family:Arial,sans-serif;max-width:480px;margin:0 auto;padding:24px;border:1px solid #e2e8f0;border-radius:16px">
  <h2 style="color:#1d4ed8;margin:0 0 8px">Undangan Instruktur ARISTOTELES</h2>
  <p style="color:#475569;font-size:14px">${escapeHtml(greeting)}</p>
  <p style="color:#475569;font-size:14px">Kabar baik — admin ARISTOTELES mengundang Anda untuk bergabung sebagai <strong>instruktur</strong> di platform pembelajaran mikrokredensial kami. Sebagai instruktur, Anda dapat menyusun kurikulum, mengunggah materi, membuat kuis dan tugas, menilai peserta, serta memantau perkembangan mereka.</p>
  <p style="color:#475569;font-size:14px">Untuk mengaktifkan akun Anda, klik tombol berikut lalu atur kata sandi Anda:</p>
  <p style="text-align:center;margin:20px 0"><a href="${escapeHtml(opts.inviteUrl)}" style="display:inline-block;background:#1d4ed8;color:#fff;text-decoration:none;font-weight:bold;font-size:14px;border-radius:12px;padding:12px 24px">Aktifkan Akun Instruktur</a></p>
  <p style="color:#475569;font-size:13px">Setelah aktivasi:</p>
  <ol style="color:#475569;font-size:13px;padding-left:20px;margin:0 0 8px">
    <li>Masuk dengan email dan kata sandi baru Anda.</li>
    <li>Lengkapi profil dan keahlian Anda.</li>
    <li>Mulai mengelola kursus yang ditugaskan kepada Anda.</li>
  </ol>
  <p style="color:#94a3b8;font-size:12px">Undangan ini berlaku hingga ${escapeHtml(expiry)} dan hanya dapat dipakai satu kali — jangan teruskan ke orang lain. Jika Anda tidak mengenal undangan ini, abaikan email ini.</p>
</div>`;
};

export const sendVerificationEmail = async (
  to: string,
  code: string,
  recipientName?: string | null
): Promise<void> => {
  const subject = "Kode verifikasi ARISTOTELES";
  const html = otpHtml(
    "Verifikasi Email",
    "Masukkan kode 6 digit berikut untuk mengaktifkan akun ARISTOTELES Anda.",
    code,
    recipientName
  );
  const provider = getMailProvider();
  if (provider === "smtp") {
    await sendViaSmtp(to, subject, html);
    return;
  }
  if (provider === "ethereal") {
    await sendViaEthereal(to, subject, html);
    return;
  }
  console.log(`[mailer:log] verification -> ${to}: ${code}`);
};

export const sendPasswordResetEmail = async (
  to: string,
  code: string,
  recipientName?: string | null
): Promise<void> => {
  const subject = "Kode reset password ARISTOTELES";
  const html = otpHtml(
    "Reset Password",
    "Masukkan kode 6 digit berikut beserta password baru Anda.",
    code,
    recipientName
  );
  const provider = getMailProvider();
  if (provider === "smtp") {
    await sendViaSmtp(to, subject, html);
    return;
  }
  if (provider === "ethereal") {
    await sendViaEthereal(to, subject, html);
    return;
  }
  console.log(`[mailer:log] reset -> ${to}: ${code}`);
};

/**
 * Email uji konfigurasi (dipakai `npm run mail:check -- --to=...`).
 * Jalan bila provider smtp (inbox asli) atau ethereal (preview URL di
 * log, dev saja); mode log menolak tanpa sukses palsu.
 */
export const sendTestEmail = async (to: string): Promise<void> => {
  const provider = getMailProvider();
  if (provider !== "smtp" && provider !== "ethereal") {
    throw new Error(
      "Mode log aktif — isi SMTP_* (MAIL_PROVIDER=smtp) atau MAIL_PROVIDER=ethereal di backend/.env dulu sebelum tes kirim."
    );
  }
  const when = new Date().toLocaleString("id-ID");
  await (provider === "ethereal" ? sendViaEthereal : sendViaSmtp)(
    to,
    "Tes SMTP ARISTOTELES",
    `
<div style="font-family:Arial,sans-serif;max-width:480px;margin:0 auto;padding:24px;border:1px solid #e2e8f0;border-radius:16px">
  <h2 style="color:#1d4ed8;margin:0 0 8px">SMTP Berfungsi</h2>
  <p style="color:#475569;font-size:14px">Email uji konfigurasi ARISTOTELES terkirim pada ${escapeHtml(when)}. OTP verifikasi, reset password, dan undangan instruktur akan memakai pengirim ini.</p>
</div>`
  );
};

/**
 * Email undangan instruktur (dipanggil service undangan setelah baris
 * undangan + audit tersimpan; token plaintext hanya ada di `inviteUrl`).
 */
export const sendInvitationEmail = async (
  to: string,
  opts: { name: string | null; inviteUrl: string; expiresAt: Date }
): Promise<void> => {
  const subject = "Undangan Instruktur ARISTOTELES";
  const html = invitationHtml(opts);
  const provider = getMailProvider();
  if (provider === "smtp") {
    await sendViaSmtp(to, subject, html);
    return;
  }
  if (provider === "ethereal") {
    await sendViaEthereal(to, subject, html);
    return;
  }
  console.log(`[mailer:log] invitation -> ${to}: ${opts.inviteUrl}`);
};
