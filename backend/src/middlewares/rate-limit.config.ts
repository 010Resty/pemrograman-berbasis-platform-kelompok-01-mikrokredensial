/**
 * Konfigurasi rate limiting terpusat (satu sumber untuk semua kelas limiter).
 *
 * Semua batas dapat diubah lewat environment variable. Variabel lama
 * (`READ_LIMIT_*`, `AUTH_OTP_RATE_LIMIT_*`, `SUBMIT_RATE_LIMIT_*`) tetap dibaca
 * sebagai fallback agar deployment lama tidak berubah senyap.
 *
 * Kalibrasi default: bucket per-IP sengaja longgar untuk banyak pengguna
 * di balik satu IP publik yang sama (NAT lab kampus/kantor — puluhan
 * pengguna berbagi satu alamat). Perlindungan utama tetap di bucket
 * per-akun/per-user yang ketat (OTP per email, login per akun, cooldown
 * progresif); bucket IP hanya backstop anti-penyalahgunaan massal.
 */

export type RateLimitAlgorithm = "sliding" | "token";

export interface LimiterClassConfig {
  name: string;
  algorithm: RateLimitAlgorithm;
  limit: number;
  windowMs: number;
  /** Kapasitas burst khusus token bucket (default = limit). */
  burst?: number;
}

const intEnv = (names: string[], fallback: number): number => {
  for (const name of names) {
    const raw = Number.parseInt(process.env[name] || "", 10);
    if (Number.isFinite(raw) && raw > 0) return raw;
  }
  return fallback;
};

const MINUTE = 60_000;
const FIFTEEN_MINUTES = 15 * 60_000;

export const publicReadConfig = (name = "public-read"): LimiterClassConfig => ({
  name,
  algorithm: "sliding",
  limit: intEnv(["RATE_PUBLIC_READ_MAX", "READ_LIMIT_MAX"], 600),
  windowMs: intEnv(["RATE_PUBLIC_READ_WINDOW_MS", "READ_LIMIT_WINDOW_MS"], MINUTE),
});

export const courseListConfig = (): LimiterClassConfig => ({
  name: "course-list",
  algorithm: "sliding",
  limit: intEnv(["RATE_COURSE_LIST_MAX"], publicReadConfig().limit),
  windowMs: intEnv(["RATE_COURSE_LIST_WINDOW_MS"], publicReadConfig().windowMs),
});

export const courseDetailConfig = (): LimiterClassConfig => ({
  name: "course-detail",
  algorithm: "sliding",
  limit: intEnv(["RATE_COURSE_DETAIL_MAX"], 300),
  windowMs: intEnv(["RATE_COURSE_DETAIL_WINDOW_MS"], MINUTE),
});

export const searchConfig = (): LimiterClassConfig => ({
  name: "search",
  algorithm: "sliding",
  limit: intEnv(["RATE_SEARCH_MAX"], 180),
  windowMs: intEnv(["RATE_SEARCH_WINDOW_MS"], MINUTE),
});

export const learningPathCatalogConfig = (): LimiterClassConfig => ({
  name: "learning-path-catalog",
  algorithm: "sliding",
  limit: intEnv(["RATE_LEARNING_PATH_CATALOG_MAX"], publicReadConfig().limit),
  windowMs: intEnv(["RATE_LEARNING_PATH_CATALOG_WINDOW_MS"], publicReadConfig().windowMs),
});

export const authenticatedReadConfig = (): LimiterClassConfig => ({
  name: "authenticated-read",
  algorithm: "sliding",
  limit: intEnv(["RATE_AUTH_READ_MAX"], 300),
  windowMs: intEnv(["RATE_AUTH_READ_WINDOW_MS"], MINUTE),
});

export const authenticatedWriteConfig = (): LimiterClassConfig => ({
  name: "authenticated-write",
  algorithm: "sliding",
  limit: intEnv(["RATE_AUTH_WRITE_MAX"], 120),
  windowMs: intEnv(["RATE_AUTH_WRITE_WINDOW_MS"], MINUTE),
});

/** Aksi sensitif terautentikasi yang sebelumnya memakai authOtpLimiter (30/15 mnt). */
export const sensitiveUserConfig = (name = "sensitive-user"): LimiterClassConfig => ({
  name,
  algorithm: "sliding",
  limit: intEnv(["RATE_SENSITIVE_USER_MAX", "AUTH_OTP_RATE_LIMIT_MAX"], 30),
  windowMs: intEnv(["RATE_SENSITIVE_USER_WINDOW_MS", "AUTH_OTP_RATE_LIMIT_WINDOW_MS"], FIFTEEN_MINUTES),
});

/** Versi IP-only dari batas sensitif (mis. verifikasi sertifikat publik). */
export const sensitiveIpConfig = (name = "sensitive-ip"): LimiterClassConfig => ({
  name,
  algorithm: "sliding",
  limit: intEnv(["RATE_SENSITIVE_IP_MAX", "AUTH_OTP_RATE_LIMIT_MAX"], 120),
  windowMs: intEnv(["RATE_SENSITIVE_IP_WINDOW_MS", "AUTH_OTP_RATE_LIMIT_WINDOW_MS"], FIFTEEN_MINUTES),
});

export const otpAccountConfig = (): LimiterClassConfig => ({
  name: "otp-account",
  algorithm: "sliding",
  limit: intEnv(["RATE_OTP_ACCOUNT_MAX"], 10),
  windowMs: intEnv(["RATE_OTP_ACCOUNT_WINDOW_MS", "AUTH_OTP_RATE_LIMIT_WINDOW_MS"], FIFTEEN_MINUTES),
});

export const otpIpConfig = (): LimiterClassConfig => ({
  name: "otp-ip",
  algorithm: "sliding",
  limit: intEnv(["RATE_OTP_IP_MAX", "AUTH_OTP_RATE_LIMIT_MAX"], 300),
  windowMs: intEnv(["RATE_OTP_IP_WINDOW_MS", "AUTH_OTP_RATE_LIMIT_WINDOW_MS"], FIFTEEN_MINUTES),
});

export const loginAccountConfig = (): LimiterClassConfig => ({
  name: "login-account",
  algorithm: "sliding",
  limit: intEnv(["RATE_LOGIN_ACCOUNT_MAX"], 10),
  windowMs: intEnv(["RATE_LOGIN_ACCOUNT_WINDOW_MS", "AUTH_OTP_RATE_LIMIT_WINDOW_MS"], FIFTEEN_MINUTES),
});

export const loginIpConfig = (): LimiterClassConfig => ({
  name: "login-ip",
  algorithm: "sliding",
  limit: intEnv(["RATE_LOGIN_IP_MAX"], 300),
  windowMs: intEnv(["RATE_LOGIN_IP_WINDOW_MS", "AUTH_OTP_RATE_LIMIT_WINDOW_MS"], FIFTEEN_MINUTES),
});

export const paymentCreationConfig = (): LimiterClassConfig => ({
  name: "payment-creation",
  algorithm: "sliding",
  limit: intEnv(["RATE_PAYMENT_CREATE_MAX"], 10),
  windowMs: intEnv(["RATE_PAYMENT_CREATE_WINDOW_MS"], FIFTEEN_MINUTES),
});

export const internalConfig = (): LimiterClassConfig => ({
  name: "internal-ssr",
  algorithm: "token",
  limit: intEnv(["RATE_INTERNAL_MAX"], 30_000),
  windowMs: intEnv(["RATE_INTERNAL_WINDOW_MS"], FIFTEEN_MINUTES),
});

export const webhookConfig = (): LimiterClassConfig => ({
  name: "webhook",
  algorithm: "sliding",
  limit: intEnv(["RATE_WEBHOOK_MAX"], 300),
  windowMs: intEnv(["RATE_WEBHOOK_WINDOW_MS"], MINUTE),
});

export const publicSubmitConfig = (): LimiterClassConfig => ({
  name: "public-submit",
  algorithm: "sliding",
  limit: intEnv(["RATE_SUBMIT_MAX", "SUBMIT_RATE_LIMIT_MAX"], 60),
  windowMs: intEnv(["RATE_SUBMIT_WINDOW_MS", "SUBMIT_RATE_LIMIT_WINDOW_MS"], FIFTEEN_MINUTES),
});

/**
 * Upload berkas terautentikasi: kelas sendiri (bukan sensitive-user
 * 30/15 mnt) agar pembuatan kursus berisi puluhan berkas (sampul, gambar,
 * audio, PDF) tidak terkunci di tengah jalan. Tetap dibatasi — upload
 * mahal (CPU/memori), 120/15 mnt per user sudah longgar untuk manusia.
 */
export const uploadConfig = (): LimiterClassConfig => ({
  name: "upload",
  algorithm: "sliding",
  limit: intEnv(["RATE_UPLOAD_MAX"], 120),
  windowMs: intEnv(["RATE_UPLOAD_WINDOW_MS"], FIFTEEN_MINUTES),
});

/**
 * Refresh token per IP: khusus longgar (600/15 mnt) — banyak perangkat di
 * balik satu NAT me-refresh token bergantian; kredensial tetap wajib
 * valid sehingga bucket ini rem laju, bukan pengaman akun. Sengaja TANPA
 * fallback env legacy AUTH_OTP_* agar nilai OTP tidak diam-diam
 * menurunkannya.
 */
export const refreshIpConfig = (): LimiterClassConfig => ({
  name: "refresh-ip",
  algorithm: "sliding",
  limit: intEnv(["RATE_REFRESH_IP_MAX"], 600),
  windowMs: intEnv(["RATE_REFRESH_IP_WINDOW_MS"], FIFTEEN_MINUTES),
});

export const patunganValidateConfig = (): LimiterClassConfig => ({
  name: "patungan-validate",
  algorithm: "sliding",
  limit: intEnv(["RATE_PATUNGAN_VALIDATE_MAX"], 120),
  windowMs: intEnv(["RATE_PATUNGAN_VALIDATE_WINDOW_MS"], FIFTEEN_MINUTES),
});

export const patunganSubmitConfig = (): LimiterClassConfig => ({
  name: "patungan-submit",
  algorithm: "sliding",
  limit: intEnv(["RATE_PATUNGAN_SUBMIT_MAX"], 10),
  windowMs: intEnv(["RATE_PATUNGAN_SUBMIT_WINDOW_MS"], FIFTEEN_MINUTES),
});
