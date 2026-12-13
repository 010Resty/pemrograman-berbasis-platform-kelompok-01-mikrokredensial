import "./test-env-path";
import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { once } from "node:events";
import path from "node:path";
import type { AddressInfo } from "node:net";
import type { Server } from "node:http";
import mysql from "mysql2/promise";
import bcrypt from "bcryptjs";
import { migrate } from "drizzle-orm/mysql2/migrator";
import { eq } from "drizzle-orm";
import { db, pool } from "../../../db/index";
import * as schema from "../../../db/schema";
import app from "../../../app";

/**
 * Tahap 1: pembelian paket Learning Path + validasi beli individual terkunci.
 * - Paket: satu transaksi memberi entitlement semua Course (tanpa buka kunci akademik).
 * - Individual: backend tolak 403 COURSE_LOCKED bila prereq Path belum selesai.
 * - Beli paket setelah punya individual: grant sisanya, tanpa refund otomatis.
 */

const TEST_PASSWORD = "Katasandi123";

interface Envelope<T> {
  status: string;
  message: string;
  code?: string;
  data: T;
}

let base = "";
let server: Server | null = null;
const tokens: Record<string, string> = {};
const ids: Record<string, number> = {};

async function api<T>(method: string, url: string, token?: string, body?: unknown) {
  const headers: Record<string, string> = { accept: "application/json" };
  if (token) headers.authorization = `Bearer ${token}`;
  let payload: string | undefined;
  if (body !== undefined) {
    headers["content-type"] = "application/json";
    payload = JSON.stringify(body);
  }
  const res = await fetch(base + url, { method, headers, body: payload });
  const json = (await res.json()) as Envelope<T>;
  return { http: res.status, json };
}

async function login(email: string): Promise<string> {
  const { http, json } = await api<{ accessToken: string }>("POST", "/api/v1/auth/login", undefined, {
    email,
    password: TEST_PASSWORD,
  });
  assert.equal(http, 200);
  return json.data.accessToken;
}

before(async () => {
  const admin = await mysql.createConnection({ host: "localhost", port: 3306, user: "root", password: "" });
  try {
    await admin.query("CREATE DATABASE IF NOT EXISTS aristoteles_test_pathpay");
  } finally {
    await admin.end();
  }
  await migrate(db, { migrationsFolder: path.resolve("drizzle") });

  const hash = await bcrypt.hash(TEST_PASSWORD, 4);
  const mkUser = async (name: string, email: string, role: "admin" | "student") => {
    const [h] = await db.insert(schema.users).values({
      name,
      username: email.split("@")[0] + "-pp",
      email,
      passwordHash: hash,
      role,
      emailVerifiedAt: new Date(),
    });
    return Number((h as unknown as { insertId: number }).insertId);
  };
  ids.admin = await mkUser("Admin Paket", "admin-paket@uji.io", "admin");
  ids.s1 = await mkUser("Siswa Paket Satu", "siswa-paket1@uji.io", "student");
  ids.s2 = await mkUser("Siswa Paket Dua", "siswa-paket2@uji.io", "student");

  const mkCourse = async (title: string, price: number) => {
    const [c] = await db.insert(schema.courses).values({
      title,
      description: `Deskripsi ${title} yang cukup panjang untuk validasi minimal tiga puluh karakter.`,
      level: "Pemula",
      status: "published",
      priceLabel: price === 0 ? "GRATIS" : `Rp${price}`,
      priceNominal: price,
      period: "ongoing",
      outcomes: [],
      tools: [],
      createdBy: ids.admin,
    });
    return Number((c as unknown as { insertId: number }).insertId);
  };
  ids.html = await mkCourse("HTML Paket Fundamentals Panjang", 100000);
  ids.css = await mkCourse("CSS Paket Fundamentals Panjang", 100000);
  ids.js = await mkCourse("JS Paket Fundamentals Panjang", 100000);

  const [p] = await db.insert(schema.learningPaths).values({
    slug: "web-paket-uji",
    title: "Web Paket Uji Cukup Panjang",
    description: "Path uji pembelian paket.",
    status: "published",
    priceLabel: "Rp250000",
    priceNominal: 250000,
    createdBy: ids.admin,
  });
  ids.path = Number((p as unknown as { insertId: number }).insertId);

  const mkNode = async (courseId: number, nodeKey: string, isStart: boolean) => {
    const [n] = await db.insert(schema.learningPathNodes).values({
      pathId: ids.path,
      courseId,
      nodeKey,
      isStart,
      isRequired: true,
      position: 0,
    });
    return Number((n as unknown as { insertId: number }).insertId);
  };
  const n1 = await mkNode(ids.html, "html", true);
  const n2 = await mkNode(ids.css, "css", false);
  const n3 = await mkNode(ids.js, "js", false);
  await db.insert(schema.learningPathEdges).values([
    { pathId: ids.path, fromNodeId: n1, toNodeId: n2, kind: "requires", dependency: "ALL" },
    { pathId: ids.path, fromNodeId: n2, toNodeId: n3, kind: "requires", dependency: "ALL" },
  ]);

  const srv = app.listen(0);
  await once(srv, "listening");
  server = srv;
  const addr = srv.address() as AddressInfo;
  base = `http://127.0.0.1:${addr.port}`;
  tokens.admin = await login("admin-paket@uji.io");
  tokens.s1 = await login("siswa-paket1@uji.io");
  tokens.s2 = await login("siswa-paket2@uji.io");
});

after(async () => {
  if (server) await new Promise<void>((r) => server!.close(() => r()));
  await pool.end();
  const admin = await mysql.createConnection({ host: "localhost", port: 3306, user: "root", password: "" });
  try {
    await admin.query("DROP DATABASE aristoteles_test_pathpay");
  } finally {
    await admin.end();
  }
});

describe("paket learning path", () => {
  it("buat antrean paket + idempoten + tolak voucher", async () => {
    const r = await api<{ id: number; invoice: string; amountExpected: number; status: string }>(
      "POST",
      `/api/v1/paths/${ids.path}/payments`,
      tokens.s1,
      {}
    );
    assert.equal(r.http, 201);
    assert.match(r.json.data.invoice, /^INV-PATH-/);
    assert.equal(r.json.data.amountExpected, 250000);

    const r2 = await api<{ invoice: string }>("POST", `/api/v1/paths/${ids.path}/payments`, tokens.s1, {});
    assert.equal(r2.http, 201);
    assert.equal(r2.json.data.invoice, r.json.data.invoice);

    const bad = await api("POST", `/api/v1/paths/${ids.path}/payments`, tokens.s2, { voucherCode: "X" });
    assert.equal(bad.http, 400);
  });

  it("verifikasi paket memberi entitlement semua course tanpa buka kunci", async () => {
    const my = await api<{ id: number }>("GET", `/api/v1/me/payments?pathId=${ids.path}`, tokens.s1);
    assert.equal(my.http, 200);
    const pid = (my.json.data as unknown as { id: number }).id;

    const v = await api("POST", `/api/v1/admin/payments/${pid}/verify`, tokens.admin, {
      decision: "terima",
      amountPaid: 250000,
    });
    assert.equal(v.http, 200);

    const enr = await api<Array<{ courseId: number }>>("GET", "/api/v1/me/enrollments", tokens.s1);
    const got = new Set(enr.json.data.map((e) => e.courseId));
    assert.ok(got.has(ids.html) && got.has(ids.css) && got.has(ids.js));

    // Eligibility tetap terkunci: CSS/JS belum available walau entitlement ada.
    const acc = await api<{ enrollment: { id: number } }>("GET", `/api/v1/paths/${ids.path}/access`, tokens.s1);
    const eid = acc.json.data.enrollment.id;
    const c2 = await api("GET", `/api/v1/paths/${ids.path}/enrollments/${eid}/courses/${ids.css}/access`, tokens.s1);
    assert.equal(c2.http, 403);
  });

  it("individual terkunci ditolak backend; root boleh dibeli", async () => {
    // s2 belum punya enrollment path apa pun -> belum ada konteks lock.
    // Root HTML boleh dibeli individual (201).
    const rRoot = await api("POST", `/api/v1/courses/${ids.html}/payments`, tokens.s2, {});
    assert.equal(rRoot.http, 201);

    // Buat path gratis (root free) agar s2 bisa enroll tanpa bayar dulu,
    // lalu locked downstream terbukti ditolak 403 COURSE_LOCKED.
    const mkFree = async (title: string) => {
      const [c] = await db.insert(schema.courses).values({
        title,
        description: `Deskripsi ${title} yang cukup panjang untuk validasi minimal tiga puluh karakter.`,
        level: "Pemula",
        status: "published",
        priceLabel: "GRATIS",
        priceNominal: 0,
        period: "ongoing",
        outcomes: [],
        tools: [],
        createdBy: ids.admin,
      });
      return Number((c as unknown as { insertId: number }).insertId);
    };
    const mkPaid = async (title: string, price: number) => {
      const [c] = await db.insert(schema.courses).values({
        title,
        description: `Deskripsi ${title} yang cukup panjang untuk validasi minimal tiga puluh karakter.`,
        level: "Pemula",
        status: "published",
        priceLabel: `Rp${price}`,
        priceNominal: price,
        period: "ongoing",
        outcomes: [],
        tools: [],
        createdBy: ids.admin,
      });
      return Number((c as unknown as { insertId: number }).insertId);
    };
    const freeRoot = await mkFree("Free Root Lock Uji Panjang");
    const paidNext = await mkPaid("Paid Next Lock Uji Panjang", 50000);
    const [p2] = await db.insert(schema.learningPaths).values({
      slug: "lock-uji-gratis",
      title: "Lock Uji Gratis Cukup Panjang",
      description: "Path uji lock.",
      status: "published",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const path2 = Number((p2 as unknown as { insertId: number }).insertId);
    const mkNode2 = async (courseId: number, nodeKey: string, isStart: boolean) => {
      const [n] = await db.insert(schema.learningPathNodes).values({
        pathId: path2,
        courseId,
        nodeKey,
        isStart,
        isRequired: true,
        position: 0,
      });
      return Number((n as unknown as { insertId: number }).insertId);
    };
    const nn1 = await mkNode2(freeRoot, "freeroot", true);
    const nn2 = await mkNode2(paidNext, "paidnext", false);
    await db.insert(schema.learningPathEdges).values([
      { pathId: path2, fromNodeId: nn1, toNodeId: nn2, kind: "requires", dependency: "ALL" },
    ]);
    const enr = await api("POST", `/api/v1/paths/${path2}/enroll`, tokens.s2, {});
    assert.equal(enr.http, 201);
    const rLocked = await api("POST", `/api/v1/courses/${paidNext}/payments`, tokens.s2, {});
    assert.equal(rLocked.http, 403);
    assert.equal((rLocked.json as unknown as { code?: string }).code, "COURSE_LOCKED");
  });

  it("standalone boleh langsung; non-start tanpa enrollment wajib enroll dulu", async () => {
    const mkPaid2 = async (title: string, price: number) => {
      const [c] = await db.insert(schema.courses).values({
        title,
        description: `Deskripsi ${title} yang cukup panjang untuk validasi minimal tiga puluh karakter.`,
        level: "Pemula",
        status: "published",
        priceLabel: `Rp${price}`,
        priceNominal: price,
        period: "ongoing",
        outcomes: [],
        tools: [],
        createdBy: ids.admin,
      });
      return Number((c as unknown as { insertId: number }).insertId);
    };
    // Standalone: tidak di Path published mana pun -> boleh langsung (201).
    const solo = await mkPaid2("Solo Standalone Beli Langsung Panjang", 75000);
    const rSolo = await api("POST", `/api/v1/courses/${solo}/payments`, tokens.s2, {});
    assert.equal(rSolo.http, 201);

    // Non-start tanpa enrollment di Path mana pun -> 403 PATH_ENROLL_REQUIRED.
    const midOnly = await mkPaid2("Mid Only Tanpa Enroll Uji Panjang", 60000);
    const [p3] = await db.insert(schema.learningPaths).values({
      slug: "mid-only-uji-path",
      title: "Mid Only Uji Path Cukup Panjang",
      description: "Path uji enroll wajib.",
      status: "published",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const path3 = Number((p3 as unknown as { insertId: number }).insertId);
    const mkNode3 = async (courseId: number, nodeKey: string, isStart: boolean) => {
      const [n] = await db.insert(schema.learningPathNodes).values({
        pathId: path3,
        courseId,
        nodeKey,
        isStart,
        isRequired: true,
        position: 0,
      });
      return Number((n as unknown as { insertId: number }).insertId);
    };
    const m1 = await mkNode3(ids.html, "h-root", true);
    const m2 = await mkNode3(midOnly, "mid-only", false);
    await db.insert(schema.learningPathEdges).values([
      { pathId: path3, fromNodeId: m1, toNodeId: m2, kind: "requires", dependency: "ALL" },
    ]);
    // s1 belum enroll path3 (hanya enroll path paket via grant, bukan path3) -> wajib enroll dulu.
    const rNeedEnroll = await api("POST", `/api/v1/courses/${midOnly}/payments`, tokens.s1, {});
    assert.equal(rNeedEnroll.http, 403);
    assert.equal((rNeedEnroll.json as unknown as { code?: string }).code, "PATH_ENROLL_REQUIRED");
  });

  it("multi-path: terkunci di satu path tapi awal di path lain tetap boleh dibeli", async () => {
    const mkPaid3 = async (title: string, price: number) => {
      const [c] = await db.insert(schema.courses).values({
        title,
        description: `Deskripsi ${title} yang cukup panjang untuk validasi minimal tiga puluh karakter.`,
        level: "Pemula",
        status: "published",
        priceLabel: `Rp${price}`,
        priceNominal: price,
        period: "ongoing",
        outcomes: [],
        tools: [],
        createdBy: ids.admin,
      });
      return Number((c as unknown as { insertId: number }).insertId);
    };
    const multi = await mkPaid3("Multi Path Konteks Ganda Panjang", 55000);
    const freeRootB = await mkPaid3("Free Root Multi B Panjang", 0);
    await db.update(schema.courses).set({ priceLabel: "GRATIS", priceNominal: 0 }).where(eq(schema.courses.id, freeRootB));
    // Path A: multi sebagai non-start (terkunci) — s1 enroll agar terkunci.
    const [pa] = await db.insert(schema.learningPaths).values({
      slug: "multi-uji-a",
      title: "Multi Uji A Cukup Panjang",
      description: "Path A multi konteks.",
      status: "published",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pathA = Number((pa as unknown as { insertId: number }).insertId);
    const mkNodeA = async (courseId: number, nodeKey: string, isStart: boolean) => {
      const [n] = await db.insert(schema.learningPathNodes).values({
        pathId: pathA,
        courseId,
        nodeKey,
        isStart,
        isRequired: true,
        position: 0,
      });
      return Number((n as unknown as { insertId: number }).insertId);
    };
    const freeA = await mkPaid3("Free Root Multi A Panjang", 0);
    await db.update(schema.courses).set({ priceLabel: "GRATIS", priceNominal: 0 }).where(eq(schema.courses.id, freeA));
    const a1 = await mkNodeA(freeA, "a-root", true);
    const a2 = await mkNodeA(multi, "a-mid", false);
    await db.insert(schema.learningPathEdges).values([
      { pathId: pathA, fromNodeId: a1, toNodeId: a2, kind: "requires", dependency: "ALL" },
    ]);
    // Path B: multi sebagai start (titik masuk) — s1 tidak enroll.
    const [pbb] = await db.insert(schema.learningPaths).values({
      slug: "multi-uji-b",
      title: "Multi Uji B Cukup Panjang",
      description: "Path B multi konteks.",
      status: "published",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pathB = Number((pbb as unknown as { insertId: number }).insertId);
    await db.insert(schema.learningPathNodes).values({
      pathId: pathB,
      courseId: multi,
      nodeKey: "b-start",
      isStart: true,
      isRequired: true,
      position: 0,
    });
    const enrA = await api("POST", `/api/v1/paths/${pathA}/enroll`, tokens.s1, {});
    assert.equal(enrA.http, 201);
    // Terkunci di A tetapi awal di B -> boleh dibeli (tidak mengasumsikan satu konteks).
    const rMulti = await api("POST", `/api/v1/courses/${multi}/payments`, tokens.s1, {});
    assert.equal(rMulti.http, 201);
  });

  it("beli paket setelah punya individual: grant sisanya tanpa refund", async () => {
    const r = await api("POST", `/api/v1/paths/${ids.path}/payments`, tokens.s2, {});
    assert.equal(r.http, 201);
    const my = await api<{ id: number }>("GET", `/api/v1/me/payments?pathId=${ids.path}`, tokens.s2);
    const pid = (my.json.data as unknown as { id: number }).id;
    const v = await api("POST", `/api/v1/admin/payments/${pid}/verify`, tokens.admin, {
      decision: "terima",
      amountPaid: 250000,
    });
    assert.equal(v.http, 200);
    const enr = await api<Array<{ courseId: number }>>("GET", "/api/v1/me/enrollments", tokens.s2);
    const got = new Set(enr.json.data.map((e) => e.courseId));
    assert.ok(got.has(ids.html) && got.has(ids.css) && got.has(ids.js));
  });
});
