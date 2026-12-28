import { createHash, timingSafeEqual } from "node:crypto";
import { NextFunction, Request, Response } from "express";
import type { AuthenticatedRequest } from "./auth.middleware";
import {
  authenticatedReadConfig,
  authenticatedWriteConfig,
  courseDetailConfig,
  courseListConfig,
  internalConfig,
  learningPathCatalogConfig,
  LimiterClassConfig,
  loginAccountConfig,
  loginIpConfig,
  otpAccountConfig,
  otpIpConfig,
  patunganSubmitConfig,
  patunganValidateConfig,
  paymentCreationConfig,
  publicReadConfig,
  publicSubmitConfig,
  refreshIpConfig,
  searchConfig,
  sensitiveIpConfig,
  sensitiveUserConfig,
  uploadConfig,
  webhookConfig,
} from "./rate-limit.config";
import { getRateLimitStore, type RateLimitDecision } from "./rate-limit.store";

/**
 * Multi-layer rate limiting.
 *
 * Identitas (berurutan):
 *  1. Internal Service — header token valid dari server frontend saja.
 *  2. User ID — bila JWT sudah terverifikasi oleh middleware auth sebelumnya.
 *  3. IP — anonim.
 *
 * Semua batas berasal dari `rate-limit.config.ts` (satu sumber, env-configurable).
 * Penyimpanan lewat `RateLimitStore` (in-memory, satu instance — tanpa Redis).
 */

export interface RateLimitOptions {
  windowMs: number;
  max: number;
  message?: string;
}

type IdentityType = "internal" | "user" | "ip" | "account";
type IdentityMode = "ip" | "user-or-ip";

interface RateLimiterOptions {
  config: LimiterClassConfig;
  identityMode?: IdentityMode;
  /** Izinkan bucket internal bila token service valid. Default false. */
  allowInternal?: boolean;
  message?: string;
}

const sha256 = (value: string): string => createHash("sha256").update(value).digest("hex");

/** Route pattern untuk kunci & metrik: template route, bukan path konkret ber-ID. */
const routePatternOf = (req: Request): string => {
  const route = (req as Request & { route?: { path?: string } }).route;
  const base = req.baseUrl || "";
  if (route?.path) return `${base}${route.path}`;
  return (req.path || "/")
    .replace(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi, ":id")
    .replace(/\d+/g, ":id");
};

const hashToken = (token: string): Buffer => createHash("sha256").update(token).digest();

/**
 * Validasi token internal secara timing-safe. Token kosong/tidak dikonfigurasi
 * selalu tidak valid — pemanggil lalu jatuh ke aturan eksternal.
 */
export const isValidInternalServiceRequest = (req: Request): boolean => {
  const secret = process.env.INTERNAL_SERVICE_TOKEN;
  if (!secret) return false;
  const provided = req.headers["x-internal-service-token"];
  if (typeof provided !== "string" || provided.length === 0) return false;
  try {
    return timingSafeEqual(hashToken(provided), hashToken(secret));
  } catch {
    return false;
  }
};

interface Identity {
  type: IdentityType;
  /** Identifier sesudah namespace, aman disimpan (bukan email/token mentah). */
  id: string;
}

const resolveIdentity = (req: AuthenticatedRequest, mode: IdentityMode): Identity => {
  const userId = req.user?.id;
  if (mode === "user-or-ip" && userId) return { type: "user", id: String(userId) };
  return { type: "ip", id: req.ip ?? "unknown" };
};

/* ---------------- Observabilitas (tanpa data sensitif) ---------------- */

const metricCounts = new Map<string, number>();

const recordMetric = (limiter: string, pattern: string, identityType: IdentityType, allowed: boolean): void => {
  const key = `${limiter}|${pattern}|${identityType}|${allowed ? "allowed" : "rejected"}`;
  metricCounts.set(key, (metricCounts.get(key) ?? 0) + 1);
};

/** Snapshot counter limiter (diagnostik internal/tes; bukan endpoint publik). */
export const getRateLimitMetrics = (): Record<string, number> => Object.fromEntries(metricCounts);

export const resetRateLimitMetrics = (): void => {
  metricCounts.clear();
};

const logRejection = (limiter: string, pattern: string, identityType: IdentityType, retryAfterMs: number): void => {
  // Terstruktur dan bebas data sensitif: tidak ada IP/email/token/user-id mentah.
  console.warn(
    JSON.stringify({
      event: "rate_limit_rejected",
      limiter,
      route: pattern,
      identityType,
      retryAfterMs,
    })
  );
};

/* ---------------- Inti middleware ---------------- */

const reject = (
  res: Response,
  message: string,
  retryAfterMs: number,
  config: LimiterClassConfig,
  resetAt: number
): void => {
  const retryAfterSec = Math.max(1, Math.ceil(retryAfterMs / 1000));
  res.set("Retry-After", String(retryAfterSec));
  res.set("X-RateLimit-Limit", String(config.limit));
  res.set("X-RateLimit-Remaining", "0");
  res.set("X-RateLimit-Reset", String(Math.ceil(resetAt / 1000)));
  res.status(429).json({
    status: "error",
    message,
    errors: null,
    data: null,
  });
};

const applyDecisionHeaders = (res: Response, config: LimiterClassConfig, decision: RateLimitDecision): void => {
  res.set("X-RateLimit-Limit", String(config.limit));
  res.set("X-RateLimit-Remaining", String(Math.max(0, Math.floor(decision.remaining))));
  res.set("X-RateLimit-Reset", String(Math.ceil(decision.resetAt / 1000)));
};

const createLimiter = (options: RateLimiterOptions) => {
  const {
    config,
    identityMode = "ip",
    allowInternal = false,
    message = "Terlalu banyak permintaan. Coba lagi nanti.",
  } = options;

  return async (req: AuthenticatedRequest, res: Response, next: NextFunction): Promise<void> => {
    try {
      const pattern = routePatternOf(req);
      const store = getRateLimitStore();

      if (allowInternal && isValidInternalServiceRequest(req)) {
        const internal = internalConfig();
        const decision = await store.consume(`internal:${pattern}`, internal);
        recordMetric(config.name, pattern, "internal", decision.allowed);
        if (!decision.allowed) {
          logRejection(config.name, pattern, "internal", decision.retryAfterMs);
          reject(res, message, decision.retryAfterMs, internal, decision.resetAt);
          return;
        }
        applyDecisionHeaders(res, internal, decision);
        next();
        return;
      }

      const identity = resolveIdentity(req, identityMode);
      const key = `${config.name}:${pattern}:${identity.type}:${identity.id}`;
      const decision = await store.consume(key, config);
      recordMetric(config.name, pattern, identity.type, decision.allowed);
      if (!decision.allowed) {
        logRejection(config.name, pattern, identity.type, decision.retryAfterMs);
        reject(res, message, decision.retryAfterMs, config, decision.resetAt);
        return;
      }
      applyDecisionHeaders(res, config, decision);
      next();
    } catch (err) {
      next(err as Error);
    }
  };
};

/**
 * Limiter generik lama (`rateLimit({windowMs, max, message})`) — dipertahankan
 * kompatibel untuk pemanggil lama/tes. Berbasis IP dengan algoritma sliding.
 */
export const rateLimit = (options: RateLimitOptions) => {
  const config: LimiterClassConfig = {
    name: "legacy",
    algorithm: "sliding",
    limit: options.max,
    windowMs: options.windowMs,
  };
  return createLimiter({
    config,
    identityMode: "ip",
    message: options.message ?? "Terlalu banyak permintaan. Coba lagi nanti.",
  });
};

/* ---------------- Factory per kelas ---------------- */

const PUBLIC_READ_MESSAGE = "Terlalu banyak permintaan dari jaringan ini. Coba lagi beberapa menit.";

/** Baca publik generik (identitas IP, token internal diizinkan untuk SSR). */
export const publicReadLimiter = (config: LimiterClassConfig = publicReadConfig()) =>
  createLimiter({ config, identityMode: "ip", allowInternal: true, message: PUBLIC_READ_MESSAGE });

export const courseListLimiter = () =>
  createLimiter({
    config: courseListConfig(),
    identityMode: "ip",
    allowInternal: true,
    message: PUBLIC_READ_MESSAGE,
  });

/**
 * Daftar kursus publik: kata kunci/filter memakai kelas Search (60/menit),
 * tanpa filter memakai kelas Course List (300/menit). Ditentukan dari query.
 */
export const courseCatalogLimiter = () => {
  const listLimiter = courseListLimiter();
  const searchLimiter = createLimiter({
    config: searchConfig(),
    identityMode: "ip",
    allowInternal: true,
    message: PUBLIC_READ_MESSAGE,
  });
  return (req: AuthenticatedRequest, res: Response, next: NextFunction): void => {
    const q = req.query as Record<string, unknown>;
    const hasFilter = ["q", "search", "category", "period"].some(
      (k) => typeof q[k] === "string" && (q[k] as string).trim() !== ""
    );
    if (hasFilter) {
      void searchLimiter(req, res, next);
      return;
    }
    void listLimiter(req, res, next);
  };
};

/**
 * Detail kursus publik: anonim memakai Course Detail (120/menit/IP),
 * pengguna login memakai Authenticated Read per User ID.
 */
export const courseDetailLimiter = () => {
  const anonLimiter = createLimiter({
    config: courseDetailConfig(),
    identityMode: "ip",
    allowInternal: true,
    message: PUBLIC_READ_MESSAGE,
  });
  const userLimiter = createLimiter({
    config: authenticatedReadConfig(),
    identityMode: "user-or-ip",
    allowInternal: true,
    message: PUBLIC_READ_MESSAGE,
  });
  return (req: AuthenticatedRequest, res: Response, next: NextFunction): void => {
    if (req.user?.id) {
      void userLimiter(req, res, next);
      return;
    }
    void anonLimiter(req, res, next);
  };
};

export const learningPathCatalogLimiter = () =>
  createLimiter({
    config: learningPathCatalogConfig(),
    identityMode: "ip",
    allowInternal: true,
    message: PUBLIC_READ_MESSAGE,
  });

export const authenticatedReadLimiter = (config: LimiterClassConfig = authenticatedReadConfig()) =>
  createLimiter({ config, identityMode: "user-or-ip" });

export const authenticatedWriteLimiter = (config: LimiterClassConfig = authenticatedWriteConfig()) =>
  createLimiter({ config, identityMode: "user-or-ip" });

/** Pilih kelas read/write dari metode HTTP (identitas selalu per user bila login). */
export const authenticatedLimiterByMethod = () => {
  const read = authenticatedReadLimiter();
  const write = authenticatedWriteLimiter();
  return (req: AuthenticatedRequest, res: Response, next: NextFunction): void => {
    if (req.method === "GET" || req.method === "HEAD") {
      void read(req, res, next);
      return;
    }
    void write(req, res, next);
  };
};

/** Aksi sensitif terautentikasi (lama: pengali OTP) — kini per user, default 30/15 mnt. */
export const sensitiveUserLimiter = (config: LimiterClassConfig = sensitiveUserConfig()) =>
  createLimiter({
    config,
    identityMode: "user-or-ip",
    message: "Terlalu banyak permintaan. Coba lagi beberapa menit.",
  });

/** Batas sensitif berbasis IP untuk endpoint anonim non-OTP (mis. verifikasi sertifikat). */
export const sensitiveIpLimiter = (config: LimiterClassConfig = sensitiveIpConfig()) =>
  createLimiter({
    config,
    identityMode: "ip",
    message: "Terlalu banyak permintaan. Coba lagi beberapa menit.",
  });

const emailHashOf = (req: Request): string | null => {
  const body = (req as Request & { body?: unknown }).body as { email?: unknown } | undefined;
  const email = body?.email;
  if (typeof email !== "string" || email.trim() === "") return null;
  return sha256(email.trim().toLowerCase());
};

/**
 * Limiter dua dimensi untuk OTP & login: bucket akun (hash email) dan bucket IP
 * ditegakkan bersamaan; request hanya lolos bila keduanya masih dalam batas.
 */
const dualAccountIpLimiter = (account: LimiterClassConfig, ip: LimiterClassConfig, message: string) => {
  const accountLimiter = createLimiter({ config: account, identityMode: "ip", message });
  const ipLimiter = createLimiter({ config: ip, identityMode: "ip", message });

  return async (req: AuthenticatedRequest, res: Response, next: NextFunction): Promise<void> => {
    const emailHash = emailHashOf(req);
    if (!emailHash) {
      // Tanpa email pada body (mis. verifikasi kode): hanya bucket IP yang berlaku.
      void ipLimiter(req, res, next);
      return;
    }
    const pattern = routePatternOf(req);
    const ipAddress = req.ip ?? "unknown";
    try {
      const store = getRateLimitStore();
      const [ipDecision, accountDecision] = await Promise.all([
        store.consume(`${ip.name}:${pattern}:ip:${ipAddress}`, ip),
        store.consume(`${account.name}:${pattern}:account:${emailHash}`, account),
      ]);
      recordMetric(ip.name, pattern, "ip", ipDecision.allowed);
      recordMetric(account.name, pattern, "account", ipDecision.allowed ? accountDecision.allowed : false);
      if (!ipDecision.allowed || !accountDecision.allowed) {
        const retryMs = Math.max(ipDecision.retryAfterMs, accountDecision.retryAfterMs);
        const resetAt = Math.max(ipDecision.resetAt, accountDecision.resetAt);
        const failed = !ipDecision.allowed ? ip : account;
        logRejection(failed.name, pattern, "ip", retryMs);
        reject(res, message, retryMs, failed, resetAt);
        return;
      }
      applyDecisionHeaders(res, account, accountDecision);
      next();
    } catch (err) {
      next(err as Error);
    }
  };
};

export const otpLimiter = () =>
  dualAccountIpLimiter(
    otpAccountConfig(),
    otpIpConfig(),
    "Terlalu banyak permintaan kode dari jaringan ini. Coba lagi beberapa menit."
  );

export const loginLimiter = () =>
  dualAccountIpLimiter(
    loginAccountConfig(),
    loginIpConfig(),
    "Terlalu banyak permintaan. Coba lagi beberapa menit."
  );

export const paymentCreationLimiter = () =>
  createLimiter({
    config: paymentCreationConfig(),
    identityMode: "user-or-ip",
    message: "Terlalu banyak pembuatan pembayaran. Coba lagi beberapa menit.",
  });

/** Webhook provider: bukan OTP, bukan payment creation. Cukup rem IP yang longgar. */
export const webhookLimiter = () =>
  createLimiter({
    config: webhookConfig(),
    identityMode: "ip",
    message: "Terlalu banyak permintaan webhook. Coba lagi beberapa menit.",
  });

export const publicSubmitLimiter = () =>
  createLimiter({
    config: publicSubmitConfig(),
    identityMode: "ip",
    message: "Terlalu banyak pengajuan dari jaringan ini. Coba lagi beberapa menit.",
  });

/** Upload berkas: kelas khusus per user (120/15 mnt) — bukan sensitive-user 30/15 mnt. */
export const uploadLimiter = () =>
  createLimiter({
    config: uploadConfig(),
    identityMode: "user-or-ip",
    message: "Terlalu banyak unggahan berkas. Coba lagi beberapa menit.",
  });

/** Refresh token: bucket IP khusus longgar (600/15 mnt) untuk NAT bersama. */
export const refreshIpLimiter = () =>
  createLimiter({
    config: refreshIpConfig(),
    identityMode: "ip",
    message: "Terlalu banyak permintaan sesi. Coba lagi beberapa menit.",
  });

export const patunganValidateLimiter = () => sensitiveUserLimiter(patunganValidateConfig());

export const patunganSubmitLimiter = () => sensitiveUserLimiter(patunganSubmitConfig());

/**
 * Alias lama: dulu satu limiter untuk OTP sekaligus aksi sensitif.
 * Kini memetakan ke sensitive-user (per user bila login, bila tidak per IP),
 * dengan pesan OTP lama agar klien lama tidak berubah perilakunya.
 */
export const authOtpLimiter = () =>
  createLimiter({
    config: sensitiveUserConfig("auth-otp-legacy"),
    identityMode: "user-or-ip",
    message: "Terlalu banyak permintaan kode dari jaringan ini. Coba lagi beberapa menit.",
  });

/** Reset state (dipakai test saja). */
export const resetRateLimitForTest = (): void => {
  const store = getRateLimitStore();
  void store.reset();
  resetRateLimitMetrics();
};
