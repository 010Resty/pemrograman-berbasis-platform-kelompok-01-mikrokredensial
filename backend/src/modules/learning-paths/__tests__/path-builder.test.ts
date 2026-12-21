import "./test-env-builder";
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
 * Tahap 2: Builder Learning Path-first.
 * - addNode membolehkan Course draft di Path draft; menolak archived.
 * - publish menolak bila ada Course tanpa Instruktur (422 PATH_COURSE_NO_INSTRUCTOR).
 * - updateNode mendukung position (urutan tampil).
 * - addNode ke Path non-draft tetap 409 PATH_NOT_DRAFT.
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
    await admin.query("CREATE DATABASE IF NOT EXISTS aristoteles_test_pathbuild");
  } finally {
    await admin.end();
  }
  await migrate(db, { migrationsFolder: path.resolve("drizzle") });

  const hash = await bcrypt.hash(TEST_PASSWORD, 4);
  const mkUser = async (name: string, email: string, role: "admin" | "teacher" | "student") => {
    const [h] = await db.insert(schema.users).values({
      name,
      username: email.split("@")[0] + "-pb",
      email,
      passwordHash: hash,
      role,
      emailVerifiedAt: new Date(),
    });
    return Number((h as unknown as { insertId: number }).insertId);
  };
  ids.admin = await mkUser("Admin Path Build", "admin-pb@uji.io", "admin");
  ids.teacher = await mkUser("Guru Path Build", "guru-pb@uji.io", "teacher");

  const mkCourseDirect = async (title: string, status: "draft" | "published" | "archived") => {
    const [c] = await db.insert(schema.courses).values({
      title,
      description: `Deskripsi ${title} yang cukup panjang untuk validasi minimal tiga puluh karakter.`,
      status,
      priceLabel: "GRATIS",
      priceNominal: 0,
      period: "ongoing",
      outcomes: [],
      tools: [],
      createdBy: ids.admin,
    });
    return Number((c as unknown as { insertId: number }).insertId);
  };
  // Tanpa baris course_instructors (uji guard instruktur) — insert langsung, bukan via service.
  ids.draftNoTeacher = await mkCourseDirect("Draft Tanpa Instruktur Uji Panjang", "draft");
  ids.publishedNoTeacher = await mkCourseDirect("Published Tanpa Instruktur Uji Panjang", "published");
  ids.archived = await mkCourseDirect("Arsip Uji Builder Panjang Judul", "archived");

  // Course published + instruktur (jalur normal) tidak diperlukan di berkas ini;
  // tiap uji membuat datanya sendiri agar terisolasi.
  const srv = app.listen(0);
  await once(srv, "listening");
  server = srv;
  const addr = srv.address() as AddressInfo;
  base = `http://127.0.0.1:${addr.port}`;
  tokens.admin = await login("admin-pb@uji.io");

  const [p] = await db.insert(schema.learningPaths).values({
    slug: "builder-uji-path",
    title: "Builder Uji Path Cukup Panjang",
    description: "Path uji builder.",
    status: "draft",
    priceLabel: "GRATIS",
    priceNominal: 0,
    createdBy: ids.admin,
  });
  ids.path = Number((p as unknown as { insertId: number }).insertId);
});

after(async () => {
  if (server) await new Promise<void>((r) => server!.close(() => r()));
  await pool.end();
  const admin = await mysql.createConnection({ host: "localhost", port: 3306, user: "root", password: "" });
  try {
    await admin.query("DROP DATABASE aristoteles_test_pathbuild");
  } finally {
    await admin.end();
  }
});

describe("builder learning path-first", () => {
  it("addNode membolehkan Course draft di Path draft", async () => {
    const r = await api<{ id: number }>("POST", `/api/v1/admin/paths/${ids.path}/courses`, tokens.admin, {
      courseId: ids.draftNoTeacher,
      nodeKey: "draft1",
      isStart: true,
    });
    assert.equal(r.http, 201);
    ids.nodeDraft = (r.json.data as unknown as { id: number }).id;
  });

  it("addNode menolak Course archived", async () => {
    const r = await api("POST", `/api/v1/admin/paths/${ids.path}/courses`, tokens.admin, {
      courseId: ids.archived,
      nodeKey: "arsip1",
    });
    assert.equal(r.http, 422);
    assert.equal((r.json as unknown as { code?: string }).code, "PATH_COURSE_ARCHIVED");
  });

  it("publish menolak bila ada Course tanpa Instruktur", async () => {
    // Path terpisah: satu node published-tanpa-instruktur sebagai start
    // (graph valid, semua published) agar yang gagal hanya guard instruktur.
    const [p] = await db.insert(schema.learningPaths).values({
      slug: "builder-uji-noins",
      title: "Builder Uji Noins Cukup Panjang",
      description: "Path uji guard instruktur.",
      status: "draft",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pathId = Number((p as unknown as { insertId: number }).insertId);
    const r = await api<{ id: number }>(`POST`, `/api/v1/admin/paths/${pathId}/courses`, tokens.admin, {
      courseId: ids.publishedNoTeacher,
      nodeKey: "pub-no-ins",
      isStart: true,
    });
    assert.equal(r.http, 201);
    const pub = await api("POST", `/api/v1/admin/paths/${pathId}/publish`, tokens.admin, {});
    assert.equal(pub.http, 422);
    assert.equal((pub.json as unknown as { code?: string }).code, "PATH_COURSE_NO_INSTRUCTOR");
  });

  it("updateNode mendukung position", async () => {
    const r = await api("PATCH", `/api/v1/admin/paths/${ids.path}/nodes/${ids.nodeDraft}`, tokens.admin, {
      position: 5,
    });
    assert.equal(r.http, 200);
  });

  it("addNode ke Path non-draft tetap ditolak", async () => {
    // Publish dulu sebuah path lengkap di sini tidak diperlukan;
    // cukup pastikan guard PATH_NOT_DRAFT ada dengan mengarsipkan salinan path.
    const [p] = await db.insert(schema.learningPaths).values({
      slug: "builder-uji-pub",
      title: "Builder Uji Pub Cukup Panjang",
      description: "Path uji guard draft.",
      status: "published",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pubPath = Number((p as unknown as { insertId: number }).insertId);
    const r = await api("POST", `/api/v1/admin/paths/${pubPath}/courses`, tokens.admin, {
      courseId: ids.publishedNoTeacher,
      nodeKey: "x",
    });
    assert.equal(r.http, 409);
    assert.equal((r.json as unknown as { code?: string }).code, "PATH_NOT_DRAFT");
  });

  it("hapus grup cabang beserta opsinya; grup asing 404", async () => {
    const [p] = await db.insert(schema.learningPaths).values({
      slug: "builder-uji-grup",
      title: "Builder Uji Grup Cukup Panjang",
      description: "Path uji hapus grup.",
      status: "draft",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pathId = Number((p as unknown as { insertId: number }).insertId);
    const n = await api<{ id: number }>("POST", `/api/v1/admin/paths/${pathId}/courses`, tokens.admin, {
      courseId: ids.publishedNoTeacher,
      nodeKey: "g-start",
      isStart: true,
    });
    assert.equal(n.http, 201);
    const nodeId = (n.json.data as unknown as { id: number }).id;
    const g = await api<{ id: number }>("POST", `/api/v1/admin/paths/${pathId}/branches/groups`, tokens.admin, {
      key: "uji-grup",
      title: "Uji Grup Panjang",
    });
    assert.equal(g.http, 201);
    const groupId = (g.json.data as unknown as { id: number }).id;
    const o = await api("POST", `/api/v1/admin/paths/${pathId}/branches/groups/${groupId}/options`, tokens.admin, {
      fromNodeId: nodeId,
      entryNodeId: nodeId,
      title: "Opsi Uji Cukup Panjang",
    });
    assert.equal(o.http, 201);

    const del = await api("DELETE", `/api/v1/admin/paths/${pathId}/branches/groups/${groupId}`, tokens.admin);
    assert.equal(del.http, 200);
    const detail = await api<{ groups: unknown[]; options: unknown[] }>(
      "GET",
      `/api/v1/learning-paths/${pathId}`,
      tokens.admin
    );
    assert.equal(detail.http, 200);
    assert.deepEqual(detail.json.data.groups, []);
    assert.deepEqual(detail.json.data.options, []);
    // Node anggota tetap ada (hapus node urusan klien per node).
    const nodes = await db
      .select()
      .from(schema.learningPathNodes)
      .where(eq(schema.learningPathNodes.pathId, pathId));
    assert.equal(nodes.length, 1);

    const miss = await api("DELETE", `/api/v1/admin/paths/${pathId}/branches/groups/999999`, tokens.admin);
    assert.equal(miss.http, 404);
    assert.equal((miss.json as unknown as { code?: string }).code, "BRANCH_GROUP_NOT_FOUND");
  });

  it("ubah nama grup; grup asing/non-draft ditolak", async () => {
    const [p] = await db.insert(schema.learningPaths).values({
      slug: "builder-uji-rename",
      title: "Builder Uji Rename Cukup Panjang",
      description: "Path uji ubah nama grup.",
      status: "draft",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pathId = Number((p as unknown as { insertId: number }).insertId);
    const g = await api<{ id: number }>("POST", `/api/v1/admin/paths/${pathId}/branches/groups`, tokens.admin, {
      key: "uji-rename",
      title: "Nama Lama Grup Panjang",
    });
    assert.equal(g.http, 201);
    const groupId = (g.json.data as unknown as { id: number }).id;

    const bad = await api("PATCH", `/api/v1/admin/paths/${pathId}/branches/groups/${groupId}`, tokens.admin, {
      title: "x",
    });
    assert.equal(bad.http, 400);

    const ok = await api("PATCH", `/api/v1/admin/paths/${pathId}/branches/groups/${groupId}`, tokens.admin, {
      title: "Nama Baru Grup Panjang",
    });
    assert.equal(ok.http, 200);
    const detail = await api<{ groups: Array<{ id: number; title: string }> }>(
      "GET",
      `/api/v1/learning-paths/${pathId}`,
      tokens.admin
    );
    assert.equal(detail.http, 200);
    assert.equal(detail.json.data.groups.find((x) => x.id === groupId)?.title, "Nama Baru Grup Panjang");

    const miss = await api("PATCH", `/api/v1/admin/paths/${pathId}/branches/groups/999999`, tokens.admin, {
      title: "Tetap Gagal Panjang",
    });
    assert.equal(miss.http, 404);
    assert.equal((miss.json as unknown as { code?: string }).code, "BRANCH_GROUP_NOT_FOUND");
  });

  it("unarchive: Path arsip kembali ke draft + audit; non-arsip 409; bukan admin 403", async () => {
    const [p] = await db.insert(schema.learningPaths).values({
      slug: "builder-uji-unarchive",
      title: "Builder Uji Unarchive Panjang",
      description: "Path uji pulihkan dari arsip.",
      status: "archived",
      archivedAt: new Date(),
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pathId = Number((p as unknown as { insertId: number }).insertId);

    const ok = await api("POST", `/api/v1/admin/paths/${pathId}/unarchive`, tokens.admin, {});
    assert.equal(ok.http, 200);
    const [row] = await db
      .select()
      .from(schema.learningPaths)
      .where(eq(schema.learningPaths.id, pathId));
    assert.equal(row?.status, "draft");
    assert.equal(row?.archivedAt ?? null, null);
    const audits = await db
      .select()
      .from(schema.auditLogs)
      .where(eq(schema.auditLogs.action, "path.unarchive"));
    assert.ok(audits.some((a) => a.targetIdInt === pathId));

    // Sudah draft -> pulihkan lagi ditolak.
    const again = await api("POST", `/api/v1/admin/paths/${pathId}/unarchive`, tokens.admin, {});
    assert.equal(again.http, 409);
    assert.equal((again.json as unknown as { code?: string }).code, "PATH_NOT_ARCHIVED");

    // Published juga ditolak (hanya arsip yang bisa dipulihkan).
    const [pp] = await db.insert(schema.learningPaths).values({
      slug: "builder-uji-unarch-pub",
      title: "Builder Uji Unarchive Pub Panjang",
      description: "Path published uji unarchive.",
      status: "published",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pubId = Number((pp as unknown as { insertId: number }).insertId);
    const pub = await api("POST", `/api/v1/admin/paths/${pubId}/unarchive`, tokens.admin, {});
    assert.equal(pub.http, 409);
    assert.equal((pub.json as unknown as { code?: string }).code, "PATH_NOT_ARCHIVED");

    const miss = await api("POST", `/api/v1/admin/paths/999999/unarchive`, tokens.admin, {});
    assert.equal(miss.http, 404);
    assert.equal((miss.json as unknown as { code?: string }).code, "PATH_NOT_FOUND");

    tokens.teacher ??= await login("guru-pb@uji.io");
    const forbidden = await api("POST", `/api/v1/admin/paths/${pathId}/unarchive`, tokens.teacher, {});
    assert.equal(forbidden.http, 403);

    const anon = await api("POST", `/api/v1/admin/paths/${pathId}/unarchive`, undefined, {});
    assert.equal(anon.http, 401);
  });

  it("delete: draft tanpa peserta terhapus permanen + audit; published/ber-enrollment 409", async () => {
    const [p] = await db.insert(schema.learningPaths).values({
      slug: "builder-uji-delete",
      title: "Builder Uji Delete Cukup Panjang",
      description: "Path uji hapus permanen.",
      status: "draft",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pathId = Number((p as unknown as { insertId: number }).insertId);

    const ok = await api("DELETE", `/api/v1/admin/paths/${pathId}`, tokens.admin);
    assert.equal(ok.http, 200);
    const [gone] = await db
      .select()
      .from(schema.learningPaths)
      .where(eq(schema.learningPaths.id, pathId));
    assert.equal(gone, undefined);
    const audits = await db
      .select()
      .from(schema.auditLogs)
      .where(eq(schema.auditLogs.action, "path.delete"));
    assert.ok(audits.some((a) => a.targetIdInt === pathId));

    // Published tidak boleh dihapus langsung (arsipkan dulu).
    const [pp] = await db.insert(schema.learningPaths).values({
      slug: "builder-uji-delete-pub",
      title: "Builder Uji Delete Pub Panjang",
      description: "Path published uji delete.",
      status: "published",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pubId = Number((pp as unknown as { insertId: number }).insertId);
    const pub = await api("DELETE", `/api/v1/admin/paths/${pubId}`, tokens.admin);
    assert.equal(pub.http, 409);
    assert.equal((pub.json as unknown as { code?: string }).code, "PATH_PUBLISHED_CANNOT_DELETE");

    // Archived dengan peserta terdaftar juga ditolak (cascade akan menghapus progres).
    await db.insert(schema.pathEnrollments).values({
      pathId: pubId,
      userId: ids.teacher,
      status: "active",
    });
    await db
      .update(schema.learningPaths)
      .set({ status: "archived", archivedAt: new Date() })
      .where(eq(schema.learningPaths.id, pubId));
    const blocked = await api("DELETE", `/api/v1/admin/paths/${pubId}`, tokens.admin);
    assert.equal(blocked.http, 409);
    assert.equal((blocked.json as unknown as { code?: string }).code, "PATH_HAS_ENROLLMENTS");

    const miss = await api("DELETE", `/api/v1/admin/paths/999999`, tokens.admin);
    assert.equal(miss.http, 404);
    assert.equal((miss.json as unknown as { code?: string }).code, "PATH_NOT_FOUND");

    const forbidden = await api("DELETE", `/api/v1/admin/paths/${pubId}`, tokens.teacher);
    assert.equal(forbidden.http, 403);

    const anon = await api("DELETE", `/api/v1/admin/paths/${pubId}`, undefined);
    assert.equal(anon.http, 401);
  });
});
