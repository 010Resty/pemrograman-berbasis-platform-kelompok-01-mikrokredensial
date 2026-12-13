import "./test-env-instructor";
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
 * Satu Course satu Instruktur aktif.
 * - createCourse TIDAK otomatis menjadikan pembuat sebagai Instruktur.
 * - assign menggantikan (deaktivasi baris lama, bukan hapus).
 * - unassign menonaktifkan (riwayat dipertahankan) + 404 bila sudah nonaktif.
 * - publishPath: 0 aktif -> PATH_COURSE_NO_INSTRUCTOR; >1 aktif -> PATH_COURSE_MULTIPLE_INSTRUCTORS.
 * - Student tidak bisa ditugaskan (NOT_TEACHER).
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

const validCourse = (title: string) => ({
  title,
  description: "Deskripsi kursus valid yang cukup panjang untuk lolos validasi tiga puluh karakter.",
});

before(async () => {
  const admin = await mysql.createConnection({ host: "localhost", port: 3306, user: "root", password: "" });
  try {
    await admin.query("CREATE DATABASE IF NOT EXISTS aristoteles_test_ins");
  } finally {
    await admin.end();
  }
  await migrate(db, { migrationsFolder: path.resolve("drizzle") });

  const hash = await bcrypt.hash(PASSWORD, 4);
  const mkUser = async (name: string, email: string, role: "admin" | "teacher" | "student") => {
    const [h] = await db.insert(schema.users).values({
      name,
      username: email.split("@")[0] + "-si",
      email,
      passwordHash: hash,
      role,
      emailVerifiedAt: new Date(),
    });
    return Number((h as unknown as { insertId: number }).insertId);
  };
  ids.admin = await mkUser("Admin Instruktur", "admin-ins@uji.io", "admin");
  ids.teacherA = await mkUser("Guru A", "guru-a-ins@uji.io", "teacher");
  ids.teacherB = await mkUser("Guru B", "guru-b-ins@uji.io", "teacher");
  ids.student = await mkUser("Siswa Ins", "siswa-ins@uji.io", "student");

  const srv = app.listen(0);
  await once(srv, "listening");
  server = srv;
  const addr = srv.address() as AddressInfo;
  base = `http://127.0.0.1:${addr.port}`;
  tokens.admin = await login("admin-ins@uji.io");
});

after(async () => {
  if (server) await new Promise<void>((r) => server!.close(() => r()));
  await pool.end();
  const admin = await mysql.createConnection({ host: "localhost", port: 3306, user: "root", password: "" });
  try {
    await admin.query("DROP DATABASE aristoteles_test_ins");
  } finally {
    await admin.end();
  }
});

async function activeInstructors(courseId: number) {
  return db
    .select()
    .from(schema.courseInstructors)
    .where(eq(schema.courseInstructors.courseId, courseId));
}

describe("satu instruktur aktif per course", () => {
  it("admin membuat course tidak otomatis menjadi instruktur (createdBy tetap tercatat)", async () => {
    const r = await api<{ id: number; createdBy: number | null }>(
      "POST",
      "/api/v1/courses",
      tokens.admin,
      validCourse("Course Tanpa Auto Assign Instruktur")
    );
    assert.equal(r.http, 201);
    ids.course = r.json.data.id;
    const rows = await activeInstructors(ids.course);
    assert.equal(rows.length, 0);
    const [c] = await db.select().from(schema.courses).where(eq(schema.courses.id, ids.course)).limit(1);
    assert.equal(c!.createdBy, ids.admin);
  });

  it("course draft tanpa instruktur tetap bisa disimpan (status draft)", async () => {
    const [c] = await db.select().from(schema.courses).where(eq(schema.courses.id, ids.course)).limit(1);
    assert.equal(c!.status, "draft");
  });

  it("menetapkan instruktur pertama; penugasan ulang menggantikan tanpa sisa aktif ganda", async () => {
    const a1 = await api("POST", `/api/v1/admin/courses/${ids.course}/instructors`, tokens.admin, {
      userId: ids.teacherA,
    });
    assert.equal(a1.http, 201);
    let rows = await activeInstructors(ids.course);
    assert.deepEqual(
      rows.filter((r) => r.isActive).map((r) => r.userId),
      [ids.teacherA]
    );

    const a2 = await api("POST", `/api/v1/admin/courses/${ids.course}/instructors`, tokens.admin, {
      userId: ids.teacherB,
    });
    assert.equal(a2.http, 201);
    rows = await activeInstructors(ids.course);
    const active = rows.filter((r) => r.isActive).map((r) => r.userId);
    assert.deepEqual(active, [ids.teacherB]);
    // Riwayat dipertahankan: baris A masih ada tapi nonaktif.
    assert.equal(rows.length, 2);

    const detail = await api<{ instructors: Array<{ id: number }> }>(
      "GET",
      `/api/v1/courses/${ids.course}`,
      tokens.admin
    );
    assert.deepEqual(
      detail.json.data.instructors.map((i) => i.id),
      [ids.teacherB]
    );
  });

  it("melepas instruktur menonaktifkan (bukan hapus); lepas ulang 404", async () => {
    const r = await api(
      "DELETE",
      `/api/v1/admin/courses/${ids.course}/instructors/${ids.teacherB}`,
      tokens.admin
    );
    assert.equal(r.http, 200);
    const rows = await activeInstructors(ids.course);
    assert.equal(rows.filter((x) => x.isActive).length, 0);
    assert.ok(rows.length >= 1, "baris riwayat tetap ada");
    const r2 = await api(
      "DELETE",
      `/api/v1/admin/courses/${ids.course}/instructors/${ids.teacherB}`,
      tokens.admin
    );
    assert.equal(r2.http, 404);
  });

  it("instruktur yang sama dapat mengampu banyak course", async () => {
    const r1 = await api<{ id: number }>("POST", "/api/v1/courses", tokens.admin, validCourse("Course Kedua Guru Sama Panjang"));
    const r2 = await api<{ id: number }>("POST", "/api/v1/courses", tokens.admin, validCourse("Course Ketiga Guru Sama Panjang"));
    assert.equal(r1.http, 201);
    assert.equal(r2.http, 201);
    ids.course2 = r1.json.data.id;
    ids.course3 = r2.json.data.id;
    for (const cid of [ids.course2, ids.course3]) {
      const a = await api("POST", `/api/v1/admin/courses/${cid}/instructors`, tokens.admin, {
        userId: ids.teacherA,
      });
      assert.equal(a.http, 201);
    }
    for (const cid of [ids.course2, ids.course3]) {
      const rows = await activeInstructors(cid);
      assert.deepEqual(
        rows.filter((x) => x.isActive).map((x) => x.userId),
        [ids.teacherA]
      );
    }
  });

  it("user non-instruktur (student) tidak bisa ditugaskan", async () => {
    const r = await api("POST", `/api/v1/admin/courses/${ids.course2}/instructors`, tokens.admin, {
      userId: ids.student,
    });
    assert.equal(r.http, 400);
    assert.equal((r.json as unknown as { code?: string }).code, "NOT_TEACHER");
  });

  it("publish menolak course tanpa instruktur; lolos setelah tepat satu ditetapkan", async () => {
    const [p] = await db.insert(schema.learningPaths).values({
      slug: "ins-uji-publish",
      title: "Ins Uji Publish Cukup Panjang",
      description: "Path uji gate instruktur.",
      status: "draft",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pathId = Number((p as unknown as { insertId: number }).insertId);
    // Course khusus uji ini: published tapi tanpa instruktur sama sekali.
    const [cc] = await db.insert(schema.courses).values({
      title: "Course Tanpa Instruktur Uji Publish",
      description: "Deskripsi kursus valid yang cukup panjang untuk lolos validasi tiga puluh karakter.",
      level: "Pemula",
      status: "published",
      priceLabel: "GRATIS",
      priceNominal: 0,
      period: "ongoing",
      outcomes: [],
      tools: [],
      createdBy: ids.admin,
    });
    const noInsCourse = Number((cc as unknown as { insertId: number }).insertId);
    const n = await api<{ id: number }>("POST", `/api/v1/admin/paths/${pathId}/courses`, tokens.admin, {
      courseId: noInsCourse,
      nodeKey: "c-noins",
      isStart: true,
    });
    assert.equal(n.http, 201);
    const pub1 = await api("POST", `/api/v1/admin/paths/${pathId}/publish`, tokens.admin, {});
    assert.equal(pub1.http, 422);
    assert.equal((pub1.json as unknown as { code?: string }).code, "PATH_COURSE_NO_INSTRUCTOR");

    await api("POST", `/api/v1/admin/courses/${noInsCourse}/instructors`, tokens.admin, {
      userId: ids.teacherA,
    });
    const pub2 = await api("POST", `/api/v1/admin/paths/${pathId}/publish`, tokens.admin, {});
    assert.equal(pub2.http, 200);
  });

  it("publish menolak course dengan lebih dari satu instruktur aktif", async () => {
    const [p] = await db.insert(schema.learningPaths).values({
      slug: "ins-uji-multi",
      title: "Ins Uji Multi Cukup Panjang",
      description: "Path uji multi instruktur.",
      status: "draft",
      priceLabel: "GRATIS",
      priceNominal: 0,
      createdBy: ids.admin,
    });
    const pathId = Number((p as unknown as { insertId: number }).insertId);
    // Simulasi data lama: dua baris aktif sekaligus (course2 sudah published di sini).
    await db.update(schema.courses).set({ status: "published" }).where(eq(schema.courses.id, ids.course2));
    await db.insert(schema.courseInstructors).values([
      { courseId: ids.course2, userId: ids.teacherA, isActive: true },
      { courseId: ids.course2, userId: ids.teacherB, isActive: true },
    ]).onDuplicateKeyUpdate({ set: { isActive: true } });
    const n = await api("POST", `/api/v1/admin/paths/${pathId}/courses`, tokens.admin, {
      courseId: ids.course2,
      nodeKey: "c2",
      isStart: true,
    });
    assert.equal(n.http, 201);
    const pub = await api("POST", `/api/v1/admin/paths/${pathId}/publish`, tokens.admin, {});
    assert.equal(pub.http, 422);
    assert.equal((pub.json as unknown as { code?: string }).code, "PATH_COURSE_MULTIPLE_INSTRUCTORS");

    // Admin menyelesaikan via Builder: tetapkan satu (menggantikan yang lain).
    await api("POST", `/api/v1/admin/courses/${ids.course2}/instructors`, tokens.admin, {
      userId: ids.teacherA,
    });
    const rows = await activeInstructors(ids.course2);
    assert.deepEqual(
      rows.filter((r) => r.isActive).map((r) => r.userId),
      [ids.teacherA]
    );
    const pub2 = await api("POST", `/api/v1/admin/paths/${pathId}/publish`, tokens.admin, {});
    assert.equal(pub2.http, 200);
  });
});
