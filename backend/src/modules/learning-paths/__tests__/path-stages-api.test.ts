import "./test-env-stages-api";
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
 * Tahap 2 (parsial backend): endpoint staged Tahap/Jalur/Kursus + tree + guard publish.
 * - CRUD tahap, jalur, kursus-tahap (validasi 400/403/404/409).
 * - Larangan: non-admin 403/401, path non-draft 409, kursus duplikat 409.
 * - Path staged belum bisa dipublish (422 PATH_STAGED_PUBLISH_UNSUPPORTED).
 */

const PASSWORD = "Katasandi123";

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
  const r = await api<{ accessToken: string }>("POST", "/api/v1/auth/login", undefined, {
    email,
    password: PASSWORD,
  });
  assert.equal(r.http, 200);
  return r.json.data.accessToken;
}

async function mkUser(name: string, email: string, role: "admin" | "teacher" | "student") {
  const hash = await bcrypt.hash(PASSWORD, 4);
  const [h] = await db.insert(schema.users).values({
    name,
    username: email.split("@")[0] + "-sa",
    email,
    passwordHash: hash,
    role,
    emailVerifiedAt: new Date(),
  });
  return Number((h as unknown as { insertId: number }).insertId);
}

async function mkCourse(title: string) {
  const [c] = await db.insert(schema.courses).values({
    title,
    description:
      "Deskripsi kursus valid yang cukup panjang untuk lolos validasi tiga puluh karakter.",
    status: "published",
    priceLabel: "GRATIS",
    priceNominal: 0,
    period: "ongoing",
    outcomes: [],
    tools: [],
    createdBy: ids.admin,
  });
  return Number((c as unknown as { insertId: number }).insertId);
}

async function mkPath(slug: string, builderMode?: string) {
  const r = await api<{ id: number }>("POST", "/api/v1/admin/paths", tokens.admin, {
    slug,
    title: `Path Uji Staged API Cukup Panjang ${slug}`,
    ...(builderMode === undefined ? {} : { builderMode }),
  });
  assert.equal(r.http, 201);
  return (r.json.data as unknown as { id: number }).id;
}

async function mkStage(pathId: number, title: string, kind: "wajib" | "pilihan") {
  const r = await api<{ id: number }>(
    "POST",
    `/api/v1/admin/paths/${pathId}/stages`,
    tokens.admin,
    { title, kind }
  );
  assert.equal(r.http, 201);
  return (r.json.data as unknown as { id: number }).id;
}

async function mkLane(pathId: number, stageId: number, title: string) {
  const r = await api<{ id: number }>(
    "POST",
    `/api/v1/admin/paths/${pathId}/stages/${stageId}/lanes`,
    tokens.admin,
    { title }
  );
  assert.equal(r.http, 201);
  return (r.json.data as unknown as { id: number }).id;
}

before(async () => {
  const admin = await mysql.createConnection({ host: "localhost", port: 3306, user: "root", password: "" });
  try {
    await admin.query("CREATE DATABASE IF NOT EXISTS aristoteles_test_stapi");
  } finally {
    await admin.end();
  }
  await migrate(db, { migrationsFolder: path.resolve("drizzle") });

  ids.admin = await mkUser("Admin Staged API", "admin-stg-api@uji.io", "admin");
  ids.teacher = await mkUser("Guru Staged API", "guru-stg-api@uji.io", "teacher");
  ids.student = await mkUser("Siswa Staged API", "siswa-stg-api@uji.io", "student");

  const srv = app.listen(0);
  await once(srv, "listening");
  server = srv;
  const addr = srv.address() as AddressInfo;
  base = `http://127.0.0.1:${addr.port}`;
  tokens.admin = await login("admin-stg-api@uji.io");
  tokens.student = await login("siswa-stg-api@uji.io");

  ids.c1 = await mkCourse("Staged API Course Satu Panjang");
  ids.c2 = await mkCourse("Staged API Course Dua Panjang");
  ids.c3 = await mkCourse("Staged API Course Tiga Panjang");
  // Satu kursus diampu aktif (untuk kolom instructorName di tree).
  await db.insert(schema.courseInstructors).values({ courseId: ids.c1, userId: ids.teacher });
});

after(async () => {
  if (server) await new Promise<void>((r) => server!.close(() => r()));
  await pool.end();
  const admin = await mysql.createConnection({ host: "localhost", port: 3306, user: "root", password: "" });
  try {
    await admin.query("DROP DATABASE aristoteles_test_stapi");
  } finally {
    await admin.end();
  }
});

describe("staged API: tahap", () => {
  it("buat Path staged via API; default legacy bila tanpa builderMode", async () => {
    const stagedId = await mkPath("stg-api-baru", "staged");
    const d = await api<{ path: { builderMode: string } }>(
      "GET",
      `/api/v1/learning-paths/${stagedId}`,
      tokens.admin
    );
    assert.equal(d.http, 200);
    assert.equal(d.json.data.path.builderMode, "staged");
    ids.path = stagedId;

    const legacyId = await mkPath("stg-api-lama");
    const d2 = await api<{ path: { builderMode: string } }>(
      "GET",
      `/api/v1/learning-paths/${legacyId}`,
      tokens.admin
    );
    assert.equal(d2.http, 200);
    assert.equal(d2.json.data.path.builderMode, "legacy");
    ids.legacyPath = legacyId;
  });

  it("tambah tahap wajib + pilihan; validasi 400; non-admin 403; anon 401", async () => {
    const ok = await api<{ id: number }>(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages`,
      tokens.admin,
      { title: "Dasar Web Panjang", kind: "wajib" }
    );
    assert.equal(ok.http, 201);
    ids.wajib = (ok.json.data as unknown as { id: number }).id;

    const bad1 = await api("POST", `/api/v1/admin/paths/${ids.path}/stages`, tokens.admin, {
      title: "x",
      kind: "wajib",
    });
    assert.equal(bad1.http, 400);
    const bad2 = await api("POST", `/api/v1/admin/paths/${ids.path}/stages`, tokens.admin, {
      title: "Tanpa Kind Panjang",
    });
    assert.equal(bad2.http, 400);

    const forbidden = await api(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages`,
      tokens.student,
      { title: "Coba Siswa Panjang", kind: "wajib" }
    );
    assert.equal(forbidden.http, 403);
    const anon = await api("POST", `/api/v1/admin/paths/${ids.path}/stages`, undefined, {
      title: "Coba Anon Panjang",
      kind: "wajib",
    });
    assert.equal(anon.http, 401);

    const pil = await mkStage(ids.path, "Frontend Panjang", "pilihan");
    ids.pilihan = pil;
  });

  it("tambah tahap ke Path non-draft ditolak 409", async () => {
    const [p] = await db.insert(schema.learningPaths).values({
      slug: "stg-api-pub",
      title: "Path Publish Uji Staged Panjang",
      description: "Path uji guard draft.",
      status: "published",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pubId = Number((p as unknown as { insertId: number }).insertId);
    const r = await api("POST", `/api/v1/admin/paths/${pubId}/stages`, tokens.admin, {
      title: "Tidak Bisa Panjang",
      kind: "wajib",
    });
    assert.equal(r.http, 409);
    assert.equal((r.json as unknown as { code?: string }).code, "PATH_NOT_DRAFT");
  });

  it("ubah tahap: judul+posisi ok; body kosong 400; tahap asing 404", async () => {
    const r = await api(
      "PATCH",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.wajib}`,
      tokens.admin,
      { title: "Dasar Web Revisi Panjang", position: 0 }
    );
    assert.equal(r.http, 200);
    const empty = await api(
      "PATCH",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.wajib}`,
      tokens.admin,
      {}
    );
    assert.equal(empty.http, 400);
    const miss = await api(
      "PATCH",
      `/api/v1/admin/paths/${ids.path}/stages/999999`,
      tokens.admin,
      { title: "Tidak Ada Panjang" }
    );
    assert.equal(miss.http, 404);
    assert.equal((miss.json as unknown as { code?: string }).code, "STAGE_NOT_FOUND");
    // Stage milik Path lain ikut 404.
    const other = await mkPath("stg-api-asing", "staged");
    const otherStage = await mkStage(other, "Tahap Asing Panjang", "wajib");
    const cross = await api(
      "PATCH",
      `/api/v1/admin/paths/${ids.path}/stages/${otherStage}`,
      tokens.admin,
      { title: "Coba Lintas Panjang" }
    );
    assert.equal(cross.http, 404);
  });
});

describe("staged API: jalur", () => {
  it("tambah jalur ke tahap Pilihan; wajib ditolak; hapus cascade link", async () => {
    const l1 = await mkLane(ids.path, ids.pilihan, "React Panjang");
    const l2 = await mkLane(ids.path, ids.pilihan, "Vue Panjang");
    ids.laneA = l1;
    assert.ok(l2 > 0);
    const bad = await api(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.wajib}/lanes`,
      tokens.admin,
      { title: "Jalur Salah Tempat Panjang" }
    );
    assert.equal(bad.http, 400);
    assert.equal((bad.json as unknown as { code?: string }).code, "LANE_NOT_ALLOWED");

    // Tempel kursus ke jalur B lalu hapus jalurnya: link ikut hilang, kursus utuh.
    const add = await api<{ id: number }>(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.pilihan}/courses`,
      tokens.admin,
      { courseId: ids.c2, laneId: l2 }
    );
    assert.equal(add.http, 201);
    const del = await api(
      "DELETE",
      `/api/v1/admin/paths/${ids.path}/lanes/${l2}`,
      tokens.admin
    );
    assert.equal(del.http, 200);
    const tree = await api<{
      stages: Array<{ lanes: Array<{ id: number; courses: unknown[] }> }>;
    }>("GET", `/api/v1/admin/paths/${ids.path}/stages`, tokens.admin);
    assert.equal(tree.http, 200);
    const grp = tree.json.data.stages.flatMap((s) => s.lanes);
    assert.ok(grp.every((l) => l.id !== l2));
    // Kursus master tidak ikut terhapus.
    const still = await db
      .select({ id: schema.courses.id })
      .from(schema.courses)
      .where(eq(schema.courses.id, ids.c2));
    assert.equal(still.length, 1);
    ids.laneB = await mkLane(ids.path, ids.pilihan, "Vue Ulang Panjang");
  });

  it("ubah judul jalur; jalur asing 404; non-admin 403", async () => {
    const r = await api(
      "PATCH",
      `/api/v1/admin/paths/${ids.path}/lanes/${ids.laneA}`,
      tokens.admin,
      { title: "React Revisi Panjang" }
    );
    assert.equal(r.http, 200);
    const miss = await api(
      "PATCH",
      `/api/v1/admin/paths/${ids.path}/lanes/999999`,
      tokens.admin,
      { title: "Tidak Ada Panjang" }
    );
    assert.equal(miss.http, 404);
    const forbidden = await api(
      "PATCH",
      `/api/v1/admin/paths/${ids.path}/lanes/${ids.laneA}`,
      tokens.student,
      { title: "Siswa Ubah Panjang" }
    );
    assert.equal(forbidden.http, 403);
  });
});

describe("staged API: kursus tahap", () => {
  it("tambah kursus: wajib langsung, pilihan wajib via jalur; duplikat 409", async () => {
    const a = await api<{ id: number }>(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.wajib}/courses`,
      tokens.admin,
      { courseId: ids.c1 }
    );
    assert.equal(a.http, 201);

    const wajibLane = await api(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.wajib}/courses`,
      tokens.admin,
      { courseId: ids.c2, laneId: ids.laneA }
    );
    assert.equal(wajibLane.http, 400);
    assert.equal((wajibLane.json as unknown as { code?: string }).code, "LANE_NOT_ALLOWED");

    const noLane = await api(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.pilihan}/courses`,
      tokens.admin,
      { courseId: ids.c2 }
    );
    assert.equal(noLane.http, 400);
    assert.equal((noLane.json as unknown as { code?: string }).code, "LANE_REQUIRED");

    const b = await api<{ id: number }>(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.pilihan}/courses`,
      tokens.admin,
      { courseId: ids.c2, laneId: ids.laneA }
    );
    assert.equal(b.http, 201);

    const dup = await api(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.pilihan}/courses`,
      tokens.admin,
      { courseId: ids.c1, laneId: ids.laneA }
    );
    assert.equal(dup.http, 409);
    assert.equal((dup.json as unknown as { code?: string }).code, "COURSE_ALREADY_IN_PATH");

    const missCourse = await api(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.pilihan}/courses`,
      tokens.admin,
      { courseId: 999999, laneId: ids.laneA }
    );
    assert.equal(missCourse.http, 404);
  });

  it("kursus yang sama boleh di Path lain; unauth ditolak", async () => {
    const other = await mkPath("stg-api-duplikat-ok", "staged");
    const s = await mkStage(other, "Tahap Duplikat Panjang", "wajib");
    const r = await api(
      "POST",
      `/api/v1/admin/paths/${other}/stages/${s}/courses`,
      tokens.admin,
      { courseId: ids.c1 }
    );
    assert.equal(r.http, 201);
    const anon = await api(
      "POST",
      `/api/v1/admin/paths/${other}/stages/${s}/courses`,
      undefined,
      { courseId: ids.c2 }
    );
    assert.equal(anon.http, 401);
  });

  it("geser urutan kursus; lepas kursus tanpa hapus master", async () => {
    const add = await api<{ id: number }>(
      "POST",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.wajib}/courses`,
      tokens.admin,
      { courseId: ids.c3 }
    );
    assert.equal(add.http, 201);
    const itemId = (add.json.data as unknown as { id: number }).id;
    const upd = await api(
      "PATCH",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.wajib}/courses/${itemId}`,
      tokens.admin,
      { position: 0 }
    );
    assert.equal(upd.http, 200);
    const badItem = await api(
      "PATCH",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.wajib}/courses/999999`,
      tokens.admin,
      { position: 0 }
    );
    assert.equal(badItem.http, 404);
    assert.equal((badItem.json as unknown as { code?: string }).code, "STAGE_COURSE_NOT_FOUND");

    const rm = await api(
      "DELETE",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.wajib}/courses/${itemId}`,
      tokens.admin
    );
    assert.equal(rm.http, 200);
    const again = await api(
      "DELETE",
      `/api/v1/admin/paths/${ids.path}/stages/${ids.wajib}/courses/${itemId}`,
      tokens.admin
    );
    assert.equal(again.http, 404);
    const master = await db
      .select({ id: schema.courses.id })
      .from(schema.courses)
      .where(eq(schema.courses.id, ids.c3));
    assert.equal(master.length, 1);
  });

  it("GET tree: nested tahap-jalur-kursus + nama instruktur", async () => {
    const tree = await api<{
      stages: Array<{
        id: number;
        kind: string;
        title: string;
        courses: Array<{ courseId: number; instructorName: string | null }>;
        lanes: Array<{
          id: number;
          title: string;
          courses: Array<{ courseId: number; instructorName: string | null }>;
        }>;
      }>;
    }>("GET", `/api/v1/admin/paths/${ids.path}/stages`, tokens.admin);
    assert.equal(tree.http, 200);
    const wajib = tree.json.data.stages.find((s) => s.kind === "wajib");
    assert.ok(wajib);
    assert.ok(wajib.courses.some((c) => c.courseId === ids.c1));
    const c1 = wajib.courses.find((c) => c.courseId === ids.c1)!;
    assert.equal(c1.instructorName, "Guru Staged API");
    const pilihan = tree.json.data.stages.find((s) => s.kind === "pilihan");
    assert.ok(pilihan);
    assert.ok(pilihan.lanes.some((l) => l.courses.some((c) => c.courseId === ids.c2)));
    const anon = await api("GET", `/api/v1/admin/paths/${ids.path}/stages`, undefined);
    assert.equal(anon.http, 401);
    const forbidden = await api(
      "GET",
      `/api/v1/admin/paths/${ids.path}/stages`,
      tokens.student
    );
    assert.equal(forbidden.http, 403);
  });

  it("hapus tahap meng-cascade jalur + kursus tahap", async () => {
    const p = await mkPath("stg-api-hapus", "staged");
    const s = await mkStage(p, "Tahap Hapus Panjang", "pilihan");
    const l = await mkLane(p, s, "Jalur Hapus Panjang");
    const a = await api(
      "POST",
      `/api/v1/admin/paths/${p}/stages/${s}/courses`,
      tokens.admin,
      { courseId: ids.c1, laneId: l }
    );
    assert.equal(a.http, 201);
    const del = await api("DELETE", `/api/v1/admin/paths/${p}/stages/${s}`, tokens.admin);
    assert.equal(del.http, 200);
    const tree = await api<{ stages: unknown[] }>(
      "GET",
      `/api/v1/admin/paths/${p}/stages`,
      tokens.admin
    );
    assert.equal(tree.http, 200);
    assert.deepEqual(tree.json.data.stages, []);
    const orphan = await db
      .select({ id: schema.pathStageCourses.id })
      .from(schema.pathStageCourses)
      .where(eq(schema.pathStageCourses.pathId, p));
    assert.equal(orphan.length, 0);
  });

  it("tahap Pilihan langsung dibuatkan Jalur A dan B; tahap Wajib tanpa jalur", async () => {
    const p = await mkPath("stg-api-autolane", "staged");
    const w = await mkStage(p, "Dasar Auto Panjang", "wajib");
    const c = await mkStage(p, "Pilihan Auto Panjang", "pilihan");
    const tree = await api<{
      stages: Array<{
        id: number;
        kind: string;
        lanes: Array<{ id: number; title: string }>;
      }>;
    }>("GET", `/api/v1/admin/paths/${p}/stages`, tokens.admin);
    assert.equal(tree.http, 200);
    const wajib = tree.json.data.stages.find((s) => s.id === w)!;
    const pilihan = tree.json.data.stages.find((s) => s.id === c)!;
    assert.deepEqual(wajib.lanes, []);
    assert.deepEqual(
      pilihan.lanes.map((l) => l.title),
      ["Jalur A", "Jalur B"]
    );
  });

  it("hapus tahap/jalur saat ada enrollment aktif ditolak 409", async () => {
    const p = await mkPath("stg-api-inuse", "staged");
    const s = await mkStage(p, "Tahap Inuse Panjang", "pilihan");
    await db.insert(schema.pathEnrollments).values({ pathId: p, userId: ids.student });
    const delStage = await api(
      "DELETE",
      `/api/v1/admin/paths/${p}/stages/${s}`,
      tokens.admin
    );
    assert.equal(delStage.http, 409);
    assert.equal((delStage.json as unknown as { code?: string }).code, "PATH_IN_USE");
    const lanes = await api<{
      stages: Array<{ lanes: Array<{ id: number }> }>;
    }>("GET", `/api/v1/admin/paths/${p}/stages`, tokens.admin);
    const laneId = lanes.json.data.stages[0]!.lanes[0]!.id;
    const delLane = await api(
      "DELETE",
      `/api/v1/admin/paths/${p}/lanes/${laneId}`,
      tokens.admin
    );
    assert.equal(delLane.http, 409);
    assert.equal((delLane.json as unknown as { code?: string }).code, "PATH_IN_USE");
  });

  it("Path staged belum bisa dipublish sampai validasi tahap ada", async () => {
    const p = await mkPath("stg-api-publish-lock", "staged");
    const r = await api("POST", `/api/v1/admin/paths/${p}/publish`, tokens.admin, {});
    assert.equal(r.http, 422);
    assert.equal(
      (r.json as unknown as { code?: string }).code,
      "PATH_STAGED_PUBLISH_UNSUPPORTED"
    );
    // Legacy tanpa node tetap gagal dengan kode legacy (bukan kode staged).
    const leg = await mkPath("stg-api-legacy-cmp");
    const r2 = await api("POST", `/api/v1/admin/paths/${leg}/publish`, tokens.admin, {});
    assert.equal(r2.http, 422);
    assert.equal((r2.json as unknown as { code?: string }).code, "PATH_EMPTY");
  });
});
