import { afterEach, describe, it } from "node:test";
import assert from "node:assert/strict";
import type { Request, Response, NextFunction } from "express";
import {
  authenticatedReadLimiter,
  getRateLimitMetrics,
  loginLimiter,
  otpLimiter,
  publicReadLimiter,
  rateLimit,
  resetRateLimitForTest,
} from "../../middlewares/rate-limit.middleware";
import type { LimiterClassConfig } from "../../middlewares/rate-limit.config";
import { InMemoryRateLimitStore } from "../../middlewares/rate-limit.store";
import {
  clearLoginFailures,
  getLoginCooldownRetryMs,
  recordLoginFailure,
  resetLoginCooldownForTest,
} from "../../modules/auth/login-cooldown";

/**
 * Rate limiter — unit murni dengan req/res palsu, tanpa server.
 * Mencakup store (sliding/token bucket), identitas, token internal,
 * dual bucket login/OTP, dan pengaman koherensi route pattern.
 */

interface FakeOptions {
  ip?: string;
  path?: string;
  baseUrl?: string;
  routePath?: string;
  userId?: string;
  body?: unknown;
  headers?: Record<string, string>;
}

const fakePair = (opts: FakeOptions = {}) => {
  let statusCode = 0;
  let body: unknown = null;
  const headers: Record<string, string> = {};
  const res = {
    set: (k: string, v: string) => {
      headers[k] = v;
      return res;
    },
    status: (code: number) => {
      statusCode = code;
      return res;
    },
    json: (payload: unknown) => {
      body = payload;
      return res;
    },
  } as unknown as Response;
  const req = {
    ip: opts.ip ?? "10.0.0.1",
    path: opts.path ?? "/instructor-applications",
    baseUrl: opts.baseUrl ?? "",
    route: opts.routePath ? { path: opts.routePath } : undefined,
    user: opts.userId ? { id: opts.userId, email: "u@uji.io", role: "student" } : undefined,
    body: opts.body ?? {},
    headers: opts.headers ?? {},
    method: "GET",
  } as unknown as Request;
  let nextCount = 0;
  const next = (() => {
    nextCount += 1;
  }) as unknown as NextFunction;
  return {
    req,
    res,
    next,
    nextCount: () => nextCount,
    out: () => ({ statusCode, body, headers }),
  };
};

const run = async (limiter: ReturnType<typeof rateLimit>, opts: FakeOptions = {}) => {
  const p = fakePair(opts);
  await limiter(p.req as never, p.res, p.next);
  return p;
};

afterEach(() => {
  resetRateLimitForTest();
  resetLoginCooldownForTest();
  delete process.env.INTERNAL_SERVICE_TOKEN;
});

describe("rateLimit (kompat lama)", () => {
  it("melewatkan di bawah batas, 429 + Retry-After di atas batas", async () => {
    const limiter = rateLimit({ windowMs: 60_000, max: 2 });
    for (let i = 0; i < 2; i += 1) {
      const p = await run(limiter);
      assert.equal(p.nextCount(), 1);
      assert.equal(p.out().statusCode, 0);
    }
    const over = await run(limiter);
    assert.equal(over.nextCount(), 0);
    assert.equal(over.out().statusCode, 429);
    assert.ok(over.out().headers["Retry-After"]);
    const payload = over.out().body as { status: string };
    assert.equal(payload.status, "error");
  });
});

describe("InMemoryRateLimitStore sliding window", () => {
  const cfg: LimiterClassConfig = { name: "t-sliding", algorithm: "sliding", limit: 2, windowMs: 1000 };

  it("tidak memberi burst 2x di pergantian window", () => {
    const store = new InMemoryRateLimitStore();
    assert.equal(store.consume("k", cfg, 900).allowed, true);
    assert.equal(store.consume("k", cfg, 950).allowed, true);
    // Window fixed akan mengizinkan 2 lagi di t=1000; sliding menolak karena
    // window sebelumnya masih berbobot penuh di awal window baru.
    assert.equal(store.consume("k", cfg, 1000).allowed, false);
    // Mendekati akhir window berjalan, bobot window sebelumnya meluruh.
    assert.equal(store.consume("k", cfg, 1900).allowed, true);
  });

  it("concurrent consume menghormati batas secara atomik", async () => {
    const store = new InMemoryRateLimitStore();
    const decisions = await Promise.all(
      Array.from({ length: 10 }, () => Promise.resolve(store.consume("k", cfg, 0)))
    );
    assert.equal(decisions.filter((d) => d.allowed).length, 2);
  });

  it("membersihkan bucket kedaluwarsa", () => {
    const store = new InMemoryRateLimitStore();
    store.consume("old-key", cfg, 0);
    // Ribuan consume memicu sweep; key lama harus terbuang.
    for (let i = 0; i < 1100; i += 1) store.consume("hot", cfg, 31 * 60_000);
    assert.equal(store.size() < 1100, true);
  });
});

describe("InMemoryRateLimitStore token bucket", () => {
  const cfg: LimiterClassConfig = {
    name: "t-token",
    algorithm: "token",
    limit: 2,
    windowMs: 1000,
    burst: 2,
  };

  it("burst sampai kapasitas lalu terisi ulang merata", () => {
    const store = new InMemoryRateLimitStore();
    assert.equal(store.consume("k", cfg, 0).allowed, true);
    assert.equal(store.consume("k", cfg, 0).allowed, true);
    const denied = store.consume("k", cfg, 0);
    assert.equal(denied.allowed, false);
    assert.ok(denied.retryAfterMs > 0);
    assert.equal(store.consume("k", cfg, 500).allowed, true);
  });
});

describe("identitas per pengguna vs IP", () => {
  const cfg: LimiterClassConfig = { name: "t-authread", algorithm: "sliding", limit: 2, windowMs: 60_000 };

  it("dua user dari IP sama punya bucket masing-masing", async () => {
    const limiter = authenticatedReadLimiter(cfg);
    assert.equal((await run(limiter, { userId: "1" })).nextCount(), 1);
    assert.equal((await run(limiter, { userId: "1" })).nextCount(), 1);
    assert.equal((await run(limiter, { userId: "1" })).nextCount(), 0);
    // User lain di IP yang sama tidak ikut terblokir.
    assert.equal((await run(limiter, { userId: "2" })).nextCount(), 1);
  });

  it("anonim dari IP sama berbagi bucket IP; tanpa user tidak bisa memakai bucket user", async () => {
    const limiter = authenticatedReadLimiter(cfg);
    assert.equal((await run(limiter)).nextCount(), 1);
    assert.equal((await run(limiter)).nextCount(), 1);
    const over = await run(limiter);
    assert.equal(over.nextCount(), 0);
    assert.equal(over.out().statusCode, 429);
  });

  it("route pattern yang sama berbagi bucket walau ID konkret berbeda", async () => {
    const limiter = publicReadLimiter({ name: "t-pattern", algorithm: "sliding", limit: 1, windowMs: 60_000 });
    const a = await run(limiter, { path: "/courses/1", baseUrl: "/api/v1", routePath: "/courses/:id" });
    const b = await run(limiter, { path: "/courses/2", baseUrl: "/api/v1", routePath: "/courses/:id" });
    assert.equal(a.nextCount(), 1);
    assert.equal(b.nextCount(), 0);
  });
});

describe("token internal SSR", () => {
  const cfg: LimiterClassConfig = { name: "t-public", algorithm: "sliding", limit: 2, windowMs: 60_000 };

  it("token valid memakai bucket internal; tidak valid/kosong jatuh ke eksternal", async () => {
    process.env.INTERNAL_SERVICE_TOKEN = "test-internal-secret-0123456789abcdef";
    const limiter = publicReadLimiter(cfg);

    // Habiskan bucket eksternal (IP).
    assert.equal((await run(limiter)).nextCount(), 1);
    assert.equal((await run(limiter)).nextCount(), 1);
    assert.equal((await run(limiter)).nextCount(), 0);

    // Token tidak valid dan token kosong tetap eksternal (429).
    const bad = await run(limiter, { headers: { "x-internal-service-token": "salah-total" } });
    assert.equal(bad.out().statusCode, 429);
    const empty = await run(limiter, { headers: { "x-internal-service-token": "" } });
    assert.equal(empty.out().statusCode, 429);

    // Token valid lolos lewat bucket internal yang segar.
    const good = await run(limiter, { headers: { "x-internal-service-token": "test-internal-secret-0123456789abcdef" } });
    assert.equal(good.nextCount(), 1);

    // Metrik tidak mencatat token/email/IP mentah.
    const metrics = JSON.stringify(getRateLimitMetrics());
    assert.equal(metrics.includes("test-internal-secret"), false);
    assert.equal(metrics.includes("10.0.0.1"), false);
  });

  it("tanpa env token, header apa pun tidak menjadi internal", async () => {
    const limiter = publicReadLimiter(cfg);
    const p = await run(limiter, { headers: { "x-internal-service-token": "apa-saja-nilainya-123" } });
    assert.equal(p.nextCount(), 1);
    const metrics = JSON.stringify(getRateLimitMetrics());
    assert.equal(metrics.includes("internal"), false);
  });
});

describe("dual bucket OTP dan login", () => {
  it("OTP: bucket akun menahan lintas IP, akun lain di IP sama tetap lolos", async () => {
    const limiter = otpLimiter();
    const body = { email: "Korban@Uji.io" };
    for (let i = 0; i < 10; i += 1) {
      assert.equal((await run(limiter, { ip: "10.0.0.1", body })).nextCount(), 1);
    }
    // Percobaan ke-11 akun yang sama (kapitalisasi berbeda) dari IP lain: ditolak bucket akun.
    const blocked = await run(limiter, { ip: "10.0.0.2", body: { email: "korban@uji.io" } });
    assert.equal(blocked.out().statusCode, 429);
    // Akun lain dari IP yang sama masih bisa (bucket IP OTP=300 belum penuh).
    assert.equal((await run(limiter, { ip: "10.0.0.1", body: { email: "lain@uji.io" } })).nextCount(), 1);
  });

  it("tanpa email pada body, OTP hanya memakai bucket IP", async () => {
    const limiter = otpLimiter();
    for (let i = 0; i < 5; i += 1) {
      assert.equal((await run(limiter, { body: {} })).nextCount(), 1);
    }
    // Percobaan lanjutan tanpa email tidak terpengaruh bucket akun mana pun.
    assert.equal((await run(limiter, { body: {} })).nextCount(), 1);
  });

  it("login: bucket akun 10/15 menit menahan percobaan berulang", async () => {
    const limiter = loginLimiter();
    const body = { email: "serang@uji.io", password: "x" };
    for (let i = 0; i < 10; i += 1) {
      assert.equal((await run(limiter, { ip: "10.9.9.9", body })).nextCount(), 1);
    }
    const blocked = await run(limiter, { ip: "10.9.9.8", body });
    assert.equal(blocked.out().statusCode, 429);
    assert.ok(blocked.out().headers["Retry-After"]);
  });
});

describe("cooldown login bertahap", () => {
  it("naik 1m → 5m → 15m → 30m, terpisah per IP, bersih setelah sukses", () => {
    const email = "target@uji.io";
    const ip = "198.51.100.7";
    const t0 = 1_000_000;
    for (let i = 0; i < 4; i += 1) recordLoginFailure(email, ip, t0);
    assert.equal(getLoginCooldownRetryMs(email, ip, t0), 0);
    recordLoginFailure(email, ip, t0); // kegagalan ke-5
    assert.equal(getLoginCooldownRetryMs(email, ip, t0), 60_000);
    // IP lain tidak ikut terkunci oleh kegagalan dari IP ini.
    assert.equal(getLoginCooldownRetryMs(email, "198.51.100.8", t0), 0);
    // Setelah cooldown pertama lewat, satu kegagalan lagi naik ke 5 menit.
    recordLoginFailure(email, ip, t0 + 61_000);
    assert.equal(getLoginCooldownRetryMs(email, ip, t0 + 61_000), 300_000);
    recordLoginFailure(email, ip, t0 + 61_000 + 301_000);
    assert.equal(getLoginCooldownRetryMs(email, ip, t0 + 61_000 + 301_000), 900_000);
    recordLoginFailure(email, ip, t0 + 61_000 + 301_000 + 901_000);
    assert.equal(getLoginCooldownRetryMs(email, ip, t0 + 61_000 + 301_000 + 901_000), 1_800_000);
    // Cap di 30 menit, tidak pernah permanen.
    recordLoginFailure(email, ip, t0 + 61_000 + 301_000 + 901_000 + 1_801_000);
    assert.equal(getLoginCooldownRetryMs(email, ip, t0 + 61_000 + 301_000 + 901_000 + 1_801_000), 1_800_000);
    clearLoginFailures(email, ip);
    assert.equal(getLoginCooldownRetryMs(email, ip, t0), 0);
  });
});
