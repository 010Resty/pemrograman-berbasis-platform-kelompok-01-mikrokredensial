import "./test-env";
import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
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
 * Batas peran unggahan: aset kursus (image/audio/pdf/cover) hanya
 * teacher/admin; tugas boleh semua peran terautentikasi; anonim 401.
 * Byte minimal lolos magic-bytes (header PNG 8 byte, header PDF).
 * Uji integrasi HTTP penuh melawan database tes TERPISAH
 * (`aristoteles_test_upl`), TIDAK PERNAH menyentuh database live.
 *
 * Jalankan dari folder backend/: npx tsx --test <file-ini>
 */

const TEST_PASSWORD = "Katasandi123";
const stamp = Date.now().toString(36);
// Header PNG valid (cukup untuk detectMime); PDF minimal "%PDF";
// Ogg minimal "OggS" (cukup untuk detectMime audio/ogg).
const PNG_B64 = Buffer.from([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
]).toString("base64");
const PDF_B64 = Buffer.from("%PDF-1.4 uji").toString("base64");
const OGG_B64 = Buffer.from([0x4f, 0x67, 0x67, 0x53, 0x00, 0x00, 0x00, 0x00]).toString("base64");

const KIND_FIXTURE: Record<string, { mimeType: string; filename: string; data: string }> = {
  cover: { mimeType: "image/png", filename: "siswa.png", data: PNG_B64 },
  image: { mimeType: "image/png", filename: "siswa.png", data: PNG_B64 },
  pdf: { mimeType: "application/pdf", filename: "siswa.pdf", data: PDF_B64 },
  audio: { mimeType: "audio/ogg", filename: "siswa.ogg", data: OGG_B64 },
};

interface Envelope<T> {
  status: "success" | "error";
  message: string;
  code?: string;
  data: T;
}

let base = "";
let server: Server | null = null;
const tokens: Record<string, string> = {};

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

before(async () => {
  const admin = await mysql.createConnection({
    host: "localhost",
    port: 3306,
    user: "root",
    password: "",
  });
  try {
    await admin.query("CREATE DATABASE IF NOT EXISTS aristoteles_test_upl");
  } finally {
    await admin.end();
  }
  await migrate(db, { migrationsFolder: path.resolve("drizzle") });

  const hash = await bcrypt.hash(TEST_PASSWORD, 4);
  const mkUser = async (name: string, email: string, role: "admin" | "teacher" | "student") => {
    await db.insert(schema.users).values({
      name,
      username: email.split("@")[0] + "-t",
      email,
      passwordHash: hash,
      role,
      emailVerifiedAt: new Date(),
    });
  };
  await mkUser("Admin Unggah", `admin-upl-${stamp}@uji.io`, "admin");
  await mkUser("Guru Unggah", `guru-upl-${stamp}@uji.io`, "teacher");
  await mkUser("Siswa Unggah", `siswa-upl-${stamp}@uji.io`, "student");

  const srv = app.listen(0);
  server = srv;
  await new Promise<void>((r) => srv.once("listening", () => r()));
  const addr = srv.address() as AddressInfo;
  base = `http://127.0.0.1:${addr.port}`;

  for (const [key, email] of [
    ["admin", `admin-upl-${stamp}@uji.io`],
    ["teacher", `guru-upl-${stamp}@uji.io`],
    ["student", `siswa-upl-${stamp}@uji.io`],
  ] as const) {
    const login = await api<{ accessToken: string }>(
      "POST",
      "/api/v1/auth/login",
      undefined,
      { email, password: TEST_PASSWORD }
    );
    assert.equal(login.http, 200);
    tokens[key] = login.json.data.accessToken;
  }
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
    await admin.query("DROP DATABASE aristoteles_test_upl");
  } finally {
    await admin.end();
  }
});

describe("POST /uploads — batas peran aset kursus", () => {
  it("401 tanpa token", async () => {
    const { http } = await api("POST", "/api/v1/uploads", undefined, {
      filename: "x.png",
      mimeType: "image/png",
      kind: "image",
      data: PNG_B64,
    });
    assert.equal(http, 401);
  });

  it("403 siswa mengunggah cover/aset kursus (byte sudah valid)", async () => {
    // Byte valid semua kind → penolakan hanya bisa dari gerbang peran
    // (controller memeriksa peran SEBELUM validasi isi).
    for (const kind of ["cover", "image", "pdf", "audio"]) {
      const fix = KIND_FIXTURE[kind];
      const { http, json } = await api("POST", "/api/v1/uploads", tokens.student, {
        filename: fix.filename,
        mimeType: fix.mimeType,
        kind,
        data: fix.data,
      });
      assert.equal(http, 403, `${kind}: ${json.message}`);
    }
  });

  it("201 siswa mengunggah tugas (PDF) + teacher mengunggah gambar", async () => {
    const tugas = await api<{ id: number; url: string }>(
      "POST",
      "/api/v1/uploads",
      tokens.student,
      { filename: "tugas.pdf", mimeType: "application/pdf", kind: "assignment", data: PDF_B64 }
    );
    assert.equal(tugas.http, 201);
    assert.ok(tugas.json.data.url.includes("/api/v1/files/"));

    const gambar = await api<{ id: number; url: string }>(
      "POST",
      "/api/v1/uploads",
      tokens.teacher,
      { filename: "materi.png", mimeType: "image/png", kind: "image", data: PNG_B64 }
    );
    assert.equal(gambar.http, 201);
  });

  it("rantai instruktur→peserta: berkas guru terbaca publik", async () => {
    const gambar = await api<{ id: number; url: string }>(
      "POST",
      "/api/v1/uploads",
      tokens.teacher,
      { filename: "lihat.png", mimeType: "image/png", kind: "image", data: PNG_B64 }
    );
    assert.equal(gambar.http, 201);
    const res = await fetch(base + gambar.json.data.url, {
      headers: { authorization: `Bearer ${tokens.student}` },
    });
    assert.equal(res.status, 200);
    assert.equal(res.headers.get("content-type"), "image/png");
    await res.arrayBuffer();
  });
});
