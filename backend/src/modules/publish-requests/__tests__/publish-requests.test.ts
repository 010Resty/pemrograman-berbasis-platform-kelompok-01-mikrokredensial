import "./test-env-publish";
import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { once } from "node:events";
import path from "node:path";
import type { AddressInfo } from "node:net";
import type { Server } from "node:http";
import mysql from "mysql2/promise";
import bcrypt from "bcryptjs";
import { migrate } from "drizzle-orm/mysql2/migrator";
import { db, pool } from "../../../db/index";
import * as schema from "../../../db/schema";
import app from "../../../app";

/**
 * Pengajuan penerbitan kursus: instruktur meminta, admin menyetujui/menolak.
 * Uji integrasi HTTP penuh melawan database tes TERPISAH
 * (`aristoteles_test_pub_req`), TIDAK PERNAH menyentuh database live.
 *
 * Jalankan dari folder backend/: npx tsx --test <file-ini>
 */

const TEST_PASSWORD = "Katasandi123";

interface Envelope<T> {
  status: "success" | "error";
  message: string;
  code?: string;
  data: T;
  errors?: Array<{ field: string; message: string }> | null;
}

let base = "";
let server: Server | null = null;
const tokens: Record<string, string> = {};
const ids: Record<string, number> = {};

async function api<T>(
  method: string,
  url: string,
  token?: string,
  body?: unknown
): Promise<{ http: number; json: Envelope<T> }> {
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
  const { http, json } = await api<{ accessToken: string }>(
    "POST",
    "/api/v1/auth/login",
    undefined,
    { email, password: TEST_PASSWORD }
  );
  assert.equal(http, 200, `login ${email}: ${JSON.stringify(json)}`);
  return json.data.accessToken;
}

before(async () => {
  const admin = await mysql.createConnection({
    host: "localhost",
    port: 3306,
    user: "root",
    password: "",
  });
  try {
    await admin.query("CREATE DATABASE IF NOT EXISTS aristoteles_test_pub_req");
  } finally {
    await admin.end();
  }
  await migrate(db, { migrationsFolder: path.resolve("drizzle") });

  const hash = await bcrypt.hash(TEST_PASSWORD, 4);
  const mkUser = async (name: string, email: string, role: "admin" | "teacher" | "student") => {
    const [h] = await db.insert(schema.users).values({ name, username: email.split("@")[0] + "-pr", email, passwordHash: hash, role, emailVerifiedAt: new Date() });
    return Number((h as unknown as { insertId: number }).insertId);
  };
  ids.admin = await mkUser("Admin Terbit", "admin@terbit.io", "admin");
  ids.teacherA = await mkUser("Guru Terbit A", "gurua@terbit.io", "teacher");
  ids.teacherB = await mkUser("Guru Terbit B", "gurub@terbit.io", "teacher");
  ids.student = await mkUser("Siswa Terbit", "siswa@terbit.io", "student");

  const mkCourse = async (
    title: string,
    ownerId: number,
    status: "draft" | "published" | "archived" = "draft"
  ) => {
    const [h] = await db.insert(schema.courses).values({
      title,
      description: `Deskripsi ${title} yang cukup panjang untuk validasi.`,
      category: "Pengembangan Web",
      duration: "4 Bulan",
      status,
      priceLabel: "GRATIS",
      priceNominal: 0,
      period: "ongoing",
      outcomes: ["Hasil belajar pertama yang cukup panjang"],
      tools: ["Laptop"],
      createdBy: ownerId,
    });
    return Number((h as unknown as { insertId: number }).insertId);
  };
  ids.draftA = await mkCourse("Kursus Draft Milik Guru A Untuk Terbit", ids.teacherA);
  ids.draftB = await mkCourse("Kursus Draft Milik Guru B Untuk Terbit", ids.teacherB);
  ids.liveA = await mkCourse("Kursus Sudah Terbit Milik Guru A Panjang", ids.teacherA, "published");
  // Guru B diampu ke draftA via penugasan aktif (jalur pengampu, bukan pembuat).
  ids.draftAmpu = await mkCourse("Kursus Draft Diampu Guru B Untuk Terbit", ids.teacherA);
  await db.insert(schema.courseInstructors).values({ courseId: ids.draftAmpu, userId: ids.teacherB, isActive: true });

  const srv = app.listen(0);
  await once(srv, "listening");
  server = srv;
  const addr = srv.address() as AddressInfo;
  base = `http://127.0.0.1:${addr.port}`;
  tokens.admin = await login("admin@terbit.io");
  tokens.teacherA = await login("gurua@terbit.io");
  tokens.teacherB = await login("gurub@terbit.io");
  tokens.student = await login("siswa@terbit.io");
});

after(async () => {
  if (server) await new Promise<void>((r) => server?.close(() => r()));
  await pool.end();
  const admin = await mysql.createConnection({
    host: "localhost",
    port: 3306,
    user: "root",
    password: "",
  });
  try {
    await admin.query("DROP DATABASE aristoteles_test_pub_req");
  } finally {
    await admin.end();
  }
});

describe("publish-request: instruktur meminta, admin menyetujui", () => {
  it("pengampu/pembuat boleh mengajukan draft; bukan pengampu, student, dan kursus terbit ditolak", async () => {
    // Pembuat mengajukan draft miliknya.
    const ok = await api("POST", `/api/v1/instructor/courses/${ids.draftA}/publish-request`, tokens.teacherA, {
      note: "Materi 5 modul sudah lengkap.",
    });
    assert.equal(ok.http, 201, JSON.stringify(ok.json));

    // Duplikat pending ditolak.
    const dup = await api("POST", `/api/v1/instructor/courses/${ids.draftA}/publish-request`, tokens.teacherA, {});
    assert.equal(dup.http, 409);
    assert.equal(dup.json.code, "REQUEST_EXISTS");

    // Bukan pengampu/pembuat ditolak 403.
    const other = await api("POST", `/api/v1/instructor/courses/${ids.draftA}/publish-request`, tokens.teacherB, {});
    assert.equal(other.http, 403);
    assert.equal(other.json.code, "NOT_YOUR_COURSE");

    // Student ditolak (bukan teacher).
    const student = await api("POST", `/api/v1/instructor/courses/${ids.draftA}/publish-request`, tokens.student, {});
    assert.equal(student.http, 403);

    // Kursus yang sudah terbit tidak bisa diminta.
    const live = await api("POST", `/api/v1/instructor/courses/${ids.liveA}/publish-request`, tokens.teacherA, {});
    assert.equal(live.http, 409);
    assert.equal(live.json.code, "COURSE_NOT_DRAFT");

    // Pengampu (bukan pembuat) boleh mengajukan.
    const ampu = await api("POST", `/api/v1/instructor/courses/${ids.draftAmpu}/publish-request`, tokens.teacherB, {});
    assert.equal(ampu.http, 201, JSON.stringify(ampu.json));
  });

  it("approve admin menerbitkan kursus; approve ganda ditolak", async () => {
    const list = await api<Array<{ id: number; courseId: number }>>(
      "GET",
      "/api/v1/admin/publish-requests?status=pending",
      tokens.admin
    );
    assert.equal(list.http, 200);
    const req = list.json.data.find((r) => r.courseId === ids.draftA);
    assert.ok(req, "pengajuan draftA harus ada di antrean admin");

    const approve = await api("POST", `/api/v1/admin/publish-requests/${req!.id}/approve`, tokens.admin, {});
    assert.equal(approve.http, 200, JSON.stringify(approve.json));

    // Status kursus dicek lewat endpoint admin (instructor courses milik admin scope=all).
    const mine = await api<Array<{ id: number; status: string }>>(
      "GET",
      "/api/v1/instructor/courses?scope=all&status=published",
      tokens.admin
    );
    assert.equal(mine.http, 200);
    assert.ok(mine.json.data.some((c) => c.id === ids.draftA), "draftA harus sudah published");

    const again = await api("POST", `/api/v1/admin/publish-requests/${req!.id}/approve`, tokens.admin, {});
    assert.equal(again.http, 409);
    assert.equal(again.json.code, "REQUEST_DECIDED");
  });

  it("reject wajib alasan; instruktur baca keputusan lalu boleh ajukan ulang", async () => {
    const list = await api<Array<{ id: number; courseId: number }>>(
      "GET",
      "/api/v1/admin/publish-requests?status=pending",
      tokens.admin
    );
    const req = list.json.data.find((r) => r.courseId === ids.draftAmpu);
    assert.ok(req, "pengajuan draftAmpu harus ada di antrean admin");

    // Tanpa alasan ditolak 400.
    const noNote = await api("POST", `/api/v1/admin/publish-requests/${req!.id}/reject`, tokens.admin, {});
    assert.equal(noNote.http, 400);

    const reject = await api("POST", `/api/v1/admin/publish-requests/${req!.id}/reject`, tokens.admin, {
      note: "Modul 3 belum ada kuis penutup, lengkapi dulu.",
    });
    assert.equal(reject.http, 200, JSON.stringify(reject.json));

    // Instruktur melihat riwayat + keputusan; badge = belum dibaca.
    const mine = await api<Array<{ id: number; status: string; seenAt: string | null; decidedNote: string | null }>>(
      "GET",
      "/api/v1/instructor/publish-requests",
      tokens.teacherB
    );
    assert.equal(mine.http, 200);
    const row = mine.json.data.find((r) => r.id === req!.id);
    assert.ok(row && row.status === "rejected");
    assert.ok(!row!.seenAt, "keputusan baru harus belum dibaca");
    assert.match(row!.decidedNote ?? "", /kuis penutup/);

    const seen = await api("POST", "/api/v1/instructor/publish-requests/seen", tokens.teacherB, {});
    assert.equal(seen.http, 200);
    assert.equal((seen.json.data as { seen: number }).seen, 1);

    // Setelah ditolak boleh ajukan ulang (pending baru).
    const reReq = await api("POST", `/api/v1/instructor/courses/${ids.draftAmpu}/publish-request`, tokens.teacherB, {
      note: "Kuis penutup modul 3 sudah ditambahkan.",
    });
    assert.equal(reReq.http, 201, JSON.stringify(reReq.json));

    // Kursus yang ditolak tetap draft.
    const check = await api<Array<{ id: number; status: string }>>(
      "GET",
      "/api/v1/instructor/courses?scope=all&status=draft",
      tokens.admin
    );
    assert.ok(check.json.data.some((c) => c.id === ids.draftAmpu));
  });
});
