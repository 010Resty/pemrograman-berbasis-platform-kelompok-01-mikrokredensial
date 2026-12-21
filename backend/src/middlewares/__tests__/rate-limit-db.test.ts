import "./test-env-ratelimitdb";
import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import path from "node:path";
import mysql from "mysql2/promise";
import { migrate } from "drizzle-orm/mysql2/migrator";
import { db, pool } from "../../db/index";
import { DbRateLimitStore } from "../rate-limit.store";
import type { LimiterClassConfig } from "../rate-limit.config";

/**
 * Shared store MySQL (RATE_LIMIT_STORE=db): bucket yang sama dipakai lintas
 * "instance" (dua objek store, satu database), tanpa Redis.
 */

const sliding: LimiterClassConfig = { name: "t-db-sliding", algorithm: "sliding", limit: 2, windowMs: 60_000 };
const token: LimiterClassConfig = { name: "t-db-token", algorithm: "token", limit: 2, windowMs: 1000, burst: 2 };

before(async () => {
  const admin = await mysql.createConnection({ host: "localhost", port: 3306, user: "root", password: "" });
  try {
    await admin.query("CREATE DATABASE IF NOT EXISTS aristoteles_test_ratelimitdb");
  } finally {
    await admin.end();
  }
  await migrate(db, { migrationsFolder: path.resolve("drizzle") });
});

after(async () => {
  await pool.end();
  const admin = await mysql.createConnection({ host: "localhost", port: 3306, user: "root", password: "" });
  try {
    await admin.query("DROP DATABASE aristoteles_test_ratelimitdb");
  } finally {
    await admin.end();
  }
});

describe("DbRateLimitStore (shared store MySQL)", () => {
  it("dua objek store berbagi bucket yang sama seperti dua instance", async () => {
    const instanceA = new DbRateLimitStore();
    const instanceB = new DbRateLimitStore();
    assert.equal((await instanceA.consume("shared-key", sliding, 0)).allowed, true);
    assert.equal((await instanceB.consume("shared-key", sliding, 0)).allowed, true);
    const third = await instanceB.consume("shared-key", sliding, 0);
    assert.equal(third.allowed, false);
    assert.ok(third.retryAfterMs > 0);
  });

  it("token bucket persisten antar-instance", async () => {
    const a = new DbRateLimitStore();
    const b = new DbRateLimitStore();
    assert.equal((await a.consume("tk", token, 0)).allowed, true);
    assert.equal((await b.consume("tk", token, 0)).allowed, true);
    assert.equal((await a.consume("tk", token, 0)).allowed, false);
    assert.equal((await b.consume("tk", token, 500)).allowed, true);
  });

  it("reset membersihkan semua bucket", async () => {
    const store = new DbRateLimitStore();
    await store.reset();
    assert.equal((await store.consume("shared-key", sliding, 0)).allowed, true);
  });
});
