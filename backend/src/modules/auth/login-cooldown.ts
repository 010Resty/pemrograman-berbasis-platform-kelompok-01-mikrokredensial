import { createHash } from "node:crypto";

/**
 * Cooldown bertahap untuk kegagalan login berulang.
 *
 * Kunci adalah hash SHA-256 dari `email|ip`, jadi:
 * - penyerang dari IP lain tidak mengunci percobaan sah pemilik dari IP-nya sendiri
 *   (mengurangi account-denial-of-service), sementara limiter akun+IP di middleware
 *   tetap membatasi total percobaan per akun.
 * - email mentah tidak pernah disimpan sebagai kunci/log.
 *
 * Setelah kegagalan ke-5 berturut-turut, cooldown naik bertahap:
 * 1 menit → 5 menit → 15 menit → 30 menit (maksimum, tidak pernah permanen).
 * Login berhasil membersihkan hitungan untuk pasangan akun+IP tersebut.
 * State in-memory per proses (reset saat restart) — dapat dipindah ke store
 * bersama bila kelak multi-instance.
 */

const FAILURE_THRESHOLD = 5;
const COOLDOWN_TIERS_MS = [60_000, 5 * 60_000, 15 * 60_000, 30 * 60_000];
const ENTRY_TTL_MS = 24 * 60 * 60_000;

interface CooldownEntry {
  failures: number;
  unlockAt: number;
  lastSeen: number;
}

const entries = new Map<string, CooldownEntry>();

const keyOf = (email: string, ip: string): string =>
  createHash("sha256").update(`${email.trim().toLowerCase()}|${ip || "unknown"}`).digest("hex");

const sweep = (now: number): void => {
  if (entries.size < 5000) return;
  for (const [key, entry] of entries) {
    if (entry.lastSeen + ENTRY_TTL_MS <= now) entries.delete(key);
  }
};

/** Sisa cooldown dalam ms, atau 0 bila percobaan login boleh dilanjutkan. */
export const getLoginCooldownRetryMs = (email: string, ip: string, now = Date.now()): number => {
  const entry = entries.get(keyOf(email, ip));
  if (!entry) return 0;
  return Math.max(0, entry.unlockAt - now);
};

/** Catat satu kegagalan kredensial; mengembalikan sisa cooldown sesudahnya. */
export const recordLoginFailure = (email: string, ip: string, now = Date.now()): number => {
  sweep(now);
  const key = keyOf(email, ip);
  const entry = entries.get(key) ?? { failures: 0, unlockAt: 0, lastSeen: now };
  entry.failures += 1;
  entry.lastSeen = now;
  if (entry.failures >= FAILURE_THRESHOLD) {
    const tier = Math.min(entry.failures - FAILURE_THRESHOLD, COOLDOWN_TIERS_MS.length - 1);
    entry.unlockAt = now + COOLDOWN_TIERS_MS[tier]!;
  }
  entries.set(key, entry);
  return Math.max(0, entry.unlockAt - now);
};

/** Bersihkan hitungan sesudah login berhasil. */
export const clearLoginFailures = (email: string, ip: string): void => {
  entries.delete(keyOf(email, ip));
};

/** Reset untuk tes. */
export const resetLoginCooldownForTest = (): void => {
  entries.clear();
};
