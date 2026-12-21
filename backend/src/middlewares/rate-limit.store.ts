import { createHash } from "node:crypto";
import { and, eq, lt } from "drizzle-orm";
import { db } from "../db";
import { rateLimitCounters } from "../db/schema";
import type { LimiterClassConfig } from "./rate-limit.config";

/**
 * Abstraksi penyimpanan rate limiting.
 *
 * Middleware hanya bergantung pada interface ini. Implementasi aktif sekarang
 * adalah in-memory untuk deployment satu instance (tanpa Redis). Bila
 * `RATE_LIMIT_STORE=db`, bucket disimpan di MySQL (`rate_limit_counters`,
 * migrasi 0043) sehingga limit konsisten lintas instance yang berbagi database
 * yang sama — tanpa menambah dependensi/infrastruktur baru. Kunci yang masuk ke
 * store selalu di-hash oleh implementasi; email/token/secret mentah tidak pernah
 * menjadi kunci atau isi row.
 */
export interface RateLimitDecision {
  allowed: boolean;
  /** Sisa kuota sesudah keputusan ini (untuk token bucket bisa pecahan). */
  remaining: number;
  /** Milidetik sampai percobaan berikutnya masuk akal; 0 bila diizinkan. */
  retryAfterMs: number;
  /** Akhir window/penuh berikutnya dalam epoch ms. */
  resetAt: number;
}

export interface RateLimitStore {
  consume(
    key: string,
    config: LimiterClassConfig,
    now?: number
  ): RateLimitDecision | Promise<RateLimitDecision>;
  reset(): void | Promise<void>;
}

export interface BucketState {
  windowStart: number;
  prev: number;
  curr: number;
  tokens: number;
  lastRefill: number;
}

const freshState = (config: LimiterClassConfig, now: number): BucketState => ({
  windowStart:
    config.algorithm === "token" ? now : Math.floor(now / config.windowMs) * config.windowMs,
  prev: 0,
  curr: 0,
  tokens: config.algorithm === "token" ? (config.burst ?? config.limit) : 0,
  lastRefill: now,
});

/**
 * Hitung satu keputusan dari state sebelumnya — dipakai bersama oleh store
 * in-memory dan MySQL agar algoritma tidak divergen.
 *
 * Sliding: counter window berjalan + sebelumnya tertimbang proporsi waktu yang
 * tersisa (tidak ada burst 2× di pergantian window). Request ditolak ikut
 * menambah hitungan window berjalan, tetapi `resetAt` tidak mundur.
 *
 * Token bucket: kapasitas = `burst ?? limit`, terisi ulang merata sebesar
 * `limit` per `windowMs`.
 */
export const computeConsume = (
  input: BucketState | null,
  config: LimiterClassConfig,
  now: number
): { state: BucketState; decision: RateLimitDecision } => {
  const state = input ?? freshState(config, now);
  const { limit, windowMs } = config;

  if (config.algorithm === "token") {
    const capacity = config.burst ?? limit;
    const refillPerMs = limit / windowMs;
    const elapsed = Math.max(0, now - state.lastRefill);
    state.tokens = Math.min(capacity, state.tokens + elapsed * refillPerMs);
    state.lastRefill = now;
    if (state.tokens >= 1) {
      state.tokens -= 1;
      return {
        state,
        decision: {
          allowed: true,
          remaining: Math.floor(state.tokens),
          retryAfterMs: 0,
          resetAt: now + Math.ceil(((capacity - state.tokens) / limit) * windowMs),
        },
      };
    }
    const deficit = 1 - state.tokens;
    const retryAfterMs = Math.max(1, Math.ceil(deficit / refillPerMs));
    return {
      state,
      decision: { allowed: false, remaining: 0, retryAfterMs, resetAt: now + retryAfterMs },
    };
  }

  const windowStart = Math.floor(now / windowMs) * windowMs;
  if (state.windowStart + 2 * windowMs <= now) {
    state.windowStart = windowStart;
    state.prev = 0;
    state.curr = 0;
  } else if (state.windowStart < windowStart) {
    state.prev = state.windowStart === windowStart - windowMs ? state.curr : 0;
    state.curr = 0;
    state.windowStart = windowStart;
  }
  const elapsed = now - state.windowStart;
  const effective = state.prev * (1 - elapsed / windowMs) + state.curr;
  state.curr += 1;
  const resetAt = state.windowStart + windowMs;
  if (effective < limit) {
    return {
      state,
      decision: {
        allowed: true,
        remaining: Math.max(0, Math.floor(limit - effective - 1)),
        retryAfterMs: 0,
        resetAt,
      },
    };
  }
  return {
    state,
    decision: {
      allowed: false,
      remaining: 0,
      retryAfterMs: Math.max(1, resetAt - now),
      resetAt,
    },
  };
};

/**
 * Store in-memory satu proses (default deployment saat ini, tanpa Redis).
 * Pembersihan berkala membuang bucket yang sudah tidak aktif >30 menit.
 */
export class InMemoryRateLimitStore implements RateLimitStore {
  private buckets = new Map<string, BucketState>();
  private sinceSweep = 0;

  consume(key: string, config: LimiterClassConfig, now = Date.now()): RateLimitDecision {
    this.maybeSweep(now);
    const { state, decision } = computeConsume(this.buckets.get(key) ?? null, config, now);
    this.buckets.set(key, state);
    return decision;
  }

  reset(): void {
    this.buckets.clear();
    this.sinceSweep = 0;
  }

  /** Jumlah bucket tersimpan (diagnostik/tes pembersihan). */
  size(): number {
    return this.buckets.size;
  }

  private maybeSweep(now: number): void {
    this.sinceSweep += 1;
    if (this.sinceSweep < 1000 && this.buckets.size < 5000) return;
    this.sinceSweep = 0;
    for (const [key, entry] of this.buckets) {
      if (entry.windowStart + 30 * 60_000 <= now && entry.lastRefill + 30 * 60_000 <= now) {
        this.buckets.delete(key);
      }
    }
  }
}

const isDuplicateKeyError = (e: unknown): boolean => {
  const msg = e instanceof Error ? e.message : String(e);
  return msg.includes("ER_DUP_ENTRY") || msg.includes("1062");
};

/**
 * Store bersama berbasis MySQL yang sudah ada (tanpa Redis).
 * Wajib migrasi 0043 sudah diterapkan sebelum mode ini dipakai.
 * Setiap consume berjalan dalam satu transaksi dengan kunci baris
 * (`SELECT ... FOR UPDATE`) agar instance lain tidak bisa menyalip hitungan;
 * tabrakan insert antar-instance dicoba ulang sekali.
 */
export class DbRateLimitStore implements RateLimitStore {
  private sinceSweep = 0;

  async consume(key: string, config: LimiterClassConfig, now = Date.now()): Promise<RateLimitDecision> {
    const bucketKey = createHash("sha256").update(key).digest("hex");
    for (let attempt = 0; attempt < 2; attempt += 1) {
      try {
        const decision = await db.transaction(async (tx) => {
          const [row] = await tx
            .select()
            .from(rateLimitCounters)
            .where(eq(rateLimitCounters.bucketKey, bucketKey))
            .for("update");
          const state: BucketState | null = row
            ? {
                windowStart: Number(row.windowStart),
                prev: row.prevCount,
                curr: row.currCount,
                tokens: Number(row.tokens),
                lastRefill: Number(row.lastRefill),
              }
            : null;
          const computed = computeConsume(state, config, now);
          const values = {
            windowStart: computed.state.windowStart,
            prevCount: computed.state.prev,
            currCount: computed.state.curr,
            tokens: computed.state.tokens,
            lastRefill: computed.state.lastRefill,
          };
          if (row) {
            await tx
              .update(rateLimitCounters)
              .set(values)
              .where(eq(rateLimitCounters.bucketKey, bucketKey));
          } else {
            await tx.insert(rateLimitCounters).values({ bucketKey, ...values });
          }
          return computed.decision;
        });
        await this.maybeSweep(now);
        return decision;
      } catch (e) {
        if (attempt === 0 && isDuplicateKeyError(e)) continue;
        throw e;
      }
    }
    throw new Error("DbRateLimitStore: consume gagal setelah percobaan ulang");
  }

  async reset(): Promise<void> {
    await db.delete(rateLimitCounters);
  }

  private async maybeSweep(now: number): Promise<void> {
    this.sinceSweep += 1;
    if (this.sinceSweep < 1000) return;
    this.sinceSweep = 0;
    try {
      await db
        .delete(rateLimitCounters)
        .where(
          and(
            lt(rateLimitCounters.windowStart, now - 30 * 60_000),
            lt(rateLimitCounters.lastRefill, now - 30 * 60_000)
          )
        );
    } catch {
      // Pembersihan adalah housekeeping; kegagalan di sini tidak boleh
      // menggagalkan request yang sudah terlayani keputusannya.
    }
  }
}

/**
 * Pilih store dari env: `RATE_LIMIT_STORE=db` untuk MySQL bersama,
 * nilai lain (termasuk kosong) memakai in-memory satu instance.
 */
export const createRateLimitStoreFromEnv = (): RateLimitStore =>
  process.env.RATE_LIMIT_STORE?.trim().toLowerCase() === "db"
    ? new DbRateLimitStore()
    : new InMemoryRateLimitStore();

let defaultStore: RateLimitStore = createRateLimitStoreFromEnv();

export const getRateLimitStore = (): RateLimitStore => defaultStore;

/** Hanya untuk tes: ganti store aktif (mis. store in-memory baru yang terisolasi). */
export const setRateLimitStoreForTest = (store: RateLimitStore): void => {
  defaultStore = store;
};
