import "./test-env-opt";
import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import path from "node:path";
import type { AddressInfo } from "node:net";
import type { Server } from "node:http";
import { promises as fs } from "node:fs";
import mysql from "mysql2/promise";
import bcrypt from "bcryptjs";
import sharp from "sharp";
import { eq, sql } from "drizzle-orm";
import { migrate } from "drizzle-orm/mysql2/migrator";
import { db, pool } from "../../../db/index";
import * as schema from "../../../db/schema";
import app from "../../../app";

/**
 * Image Optimization Engine: unggah → validasi → optimasi WebP → varian.
 * Uji integrasi HTTP penuh melawan database tes TERPISAH
 * (`aristoteles_test_uplopt`), TIDAK PERNAH menyentuh database live.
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

interface SavedFile {
  id: number;
  url: string;
  mimeType: string;
  sizeBytes: number;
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

/** Pola piksel deterministik agar JPEG foto-terlihat (tidak solid). */
function photoPattern(width: number, height: number): Buffer {
  const buf = Buffer.alloc(width * height * 3);
  let p = 0;
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      buf[p++] = (x * 7 + y * 13) & 0xff;
      buf[p++] = (x * 3 + y * 29) & 0xff;
      buf[p++] = (x * 11 + y * 5) & 0xff;
    }
  }
  return buf;
}

async function upload(
  kind: string,
  mimeType: string,
  filename: string,
  data: Buffer,
  token?: string
): Promise<{ http: number; json: Envelope<SavedFile> }> {
  return api<SavedFile>("POST", "/api/v1/uploads", token, {
    filename,
    mimeType,
    kind,
    data: data.toString("base64"),
  });
}

async function fetchBytes(
  url: string,
  token?: string
): Promise<{ http: number; buf: Buffer; mime: string | null }> {
  const headers: Record<string, string> = {};
  if (token) headers.authorization = `Bearer ${token}`;
  const res = await fetch(base + url, { headers });
  const buf = Buffer.from(await res.arrayBuffer());
  return {
    http: res.status,
    buf,
    mime: res.headers.get("content-type"),
  };
}

before(async () => {
  const admin = await mysql.createConnection({
    host: "localhost",
    port: 3306,
    user: "root",
    password: "",
  });
  try {
    await admin.query("CREATE DATABASE IF NOT EXISTS aristoteles_test_uplopt");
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
  await mkUser("Admin Opt", "admin-opt@uji.io", "admin");
  await mkUser("Guru Opt", "guru-opt@uji.io", "teacher");
  await mkUser("Siswa Opt", "siswa-opt@uji.io", "student");

  const srv = app.listen(0);
  server = srv;
  await new Promise<void>((r) => srv.once("listening", () => r()));
  const addr = srv.address() as AddressInfo;
  base = `http://127.0.0.1:${addr.port}`;

  for (const [key, email] of [
    ["admin", "admin-opt@uji.io"],
    ["teacher", "guru-opt@uji.io"],
    ["student", "siswa-opt@uji.io"],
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
  if (server) await new Promise<void>((r) => server!.close(() => r()));
  await pool.end();
  const admin = await mysql.createConnection({
    host: "localhost",
    port: 3306,
    user: "root",
    password: "",
  });
  try {
    await admin.query("DROP DATABASE aristoteles_test_uplopt");
  } finally {
    await admin.end();
  }
});

describe("optimasi gambar saat unggah", () => {
  it("1. JPG besar 2000px → WebP ≤1600px dan lebih kecil", async () => {
    const raw = photoPattern(2000, 1000);
    const jpg = await sharp(raw, { raw: { width: 2000, height: 1000, channels: 3 } })
      .jpeg({ quality: 92 })
      .toBuffer();
    const r = await upload("cover", "image/jpeg", "foto.jpg", jpg, tokens.teacher);
    assert.equal(r.http, 201, JSON.stringify(r.json));
    assert.equal(r.json.data.mimeType, "image/webp");
    assert.ok(r.json.data.sizeBytes < jpg.length, "hasil harus lebih kecil dari asli");

    const rows = await db
      .select({
        width: schema.files.width,
        height: schema.files.height,
        originalSizeBytes: schema.files.originalSizeBytes,
      })
      .from(schema.files)
      .where(eq(schema.files.id, r.json.data.id));
    assert.equal(rows[0]?.width, 1600);
    assert.equal(rows[0]?.height, 800);
    assert.equal(rows[0]?.originalSizeBytes, jpg.length);

    const got = await fetchBytes(r.json.data.url);
    assert.equal(got.http, 200);
    assert.equal(got.mime, "image/webp");
    const meta = await sharp(got.buf).metadata();
    assert.equal(meta.width, 1600);
  });

  it("2. PNG transparan → WebP tetap ber-alfa", async () => {
    const png = await sharp({
      create: { width: 800, height: 600, channels: 4, background: { r: 255, g: 0, b: 0, alpha: 0.5 } },
    })
      .png()
      .toBuffer();
    const r = await upload("image", "image/png", "logo.png", png, tokens.teacher);
    assert.equal(r.http, 201, JSON.stringify(r.json));
    assert.equal(r.json.data.mimeType, "image/webp");
    const got = await fetchBytes(r.json.data.url);
    assert.equal(got.http, 200);
    const meta = await sharp(got.buf).metadata();
    assert.equal(meta.hasAlpha, true);
  });

  it("3. Gambar raksasa ditolak sebelum decode penuh (anti decompression-bomb)", async () => {
    // Header PNG 9000x9000 valid tanpa puluhan MB byte (cukup IDAT kosong).
    const big = await sharp({
      create: { width: 9000, height: 9000, channels: 3, background: { r: 1, g: 2, b: 3 } },
    })
      .png()
      .toBuffer();
    assert.ok(big.length <= 4 * 1024 * 1024, "fixture harus lolos batas byte agar sampai cek dimensi");
    const r = await upload("cover", "image/png", "raksasa.png", big, tokens.teacher);
    assert.equal(r.http, 400);
    assert.equal(r.json.code, "IMAGE_DIMENSIONS_TOO_LARGE");
  });

  it("4. Gambar kecil tidak diperbesar (tanpa upscale)", async () => {
    const png = await sharp({
      create: { width: 100, height: 100, channels: 3, background: { r: 10, g: 20, b: 30 } },
    })
      .png()
      .toBuffer();
    const r = await upload("avatar", "image/png", "kecil.png", png, tokens.student);
    assert.equal(r.http, 201, JSON.stringify(r.json));
    const got = await fetchBytes(r.json.data.url);
    const meta = await sharp(got.buf).metadata();
    assert.equal(meta.width, 100);
    assert.equal(meta.height, 100);
  });

  it("5. Format tak didukung ditolak + 6. klaim mime diabaikan, hasil deteksi yang dipakai", async () => {
    // File teks berekstensi .png: magic bytes tak dikenal → tolak.
    const txt = Buffer.from("ini bukan gambar sama sekali");
    const bad = await upload("cover", "image/png", "palsu.png", txt, tokens.teacher);
    assert.equal(bad.http, 400);
    assert.equal(bad.json.code, "MIME_MISMATCH");

    // Klaim image/jpeg padahal isi PNG: tetap diterima (keduanya diizinkan
    // untuk kind ini) TETAPI server memakai hasil deteksi, bukan klaim —
    // spoofing ekstensi tidak menular ke penyimpanan/serve.
    const png = await sharp({
      create: { width: 50, height: 50, channels: 3, background: { r: 1, g: 1, b: 1 } },
    })
      .png()
      .toBuffer();
    const lie = await upload("cover", "image/jpeg", "bohong.jpg", png, tokens.teacher);
    assert.equal(lie.http, 201);
    assert.equal(lie.json.data.mimeType, "image/webp");
    const served = await fetchBytes(lie.json.data.url);
    assert.equal(served.http, 200);
    assert.equal(served.mime, "image/webp");
  });

  it("7. GIF animasi tidak kehilangan animasi (dilewati utuh)", async () => {
    // GIF89a 2 frame 1x1 rakitan tangan (NETSCAPE + 2x GCE + image data).
    const gif = Buffer.from([
      0x47, 0x49, 0x46, 0x38, 0x39, 0x61, // GIF89a
      0x01, 0x00, 0x01, 0x00, 0x80, 0x00, 0x00, // LSD
      0xff, 0x00, 0x00, 0x00, 0xff, 0x00, // GCT: merah, hijau
      0x21, 0xff, 0x0b, 0x4e, 0x45, 0x54, 0x53, 0x43, 0x41, 0x50, 0x45, 0x32, 0x2e, 0x30, // NETSCAPE2.0
      0x03, 0x01, 0x00, 0x00, 0x00,
      0x21, 0xf9, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, // GCE frame 1
      0x2c, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, // descriptor
      0x02, 0x02, 0x44, 0x01, 0x00, // data
      0x21, 0xf9, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, // GCE frame 2
      0x2c, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
      0x02, 0x02, 0x44, 0x01, 0x00,
      0x3b, // trailer
    ]);
    const pages = (await sharp(gif).metadata()).pages;
    assert.equal(pages, 2, "fixture harus 2 frame agar uji valid");
    const r = await upload("image", "image/gif", "anim.gif", gif, tokens.teacher);
    assert.equal(r.http, 201, JSON.stringify(r.json));
    // Dilewati utuh: mime + byte identik dengan asli.
    assert.equal(r.json.data.mimeType, "image/gif");
    assert.equal(r.json.data.sizeBytes, gif.length);
    const got = await fetchBytes(r.json.data.url);
    assert.equal((await sharp(got.buf).metadata()).pages, 2);
  });

  it("8. Gambar privat (bukti bayar) dioptimasi tapi tetap privat", async () => {
    const raw = photoPattern(1200, 800);
    const jpg = await sharp(raw, { raw: { width: 1200, height: 800, channels: 3 } })
      .jpeg({ quality: 90 })
      .toBuffer();
    const r = await upload("payment_proof", "image/jpeg", "bukti.jpg", jpg, tokens.student);
    assert.equal(r.http, 201, JSON.stringify(r.json));
    assert.equal(r.json.data.mimeType, "image/webp");

    const anon = await fetchBytes(r.json.data.url);
    assert.equal(anon.http, 403);
    const owner = await fetchBytes(r.json.data.url, tokens.student);
    assert.equal(owner.http, 200);
    assert.equal(owner.mime, "image/webp");
  });

  it("9. Sampul publik + varian ?w= untuk srcset", async () => {
    const raw = photoPattern(2000, 1000);
    const png = await sharp(raw, { raw: { width: 2000, height: 1000, channels: 3 } })
      .png()
      .toBuffer();
    const r = await upload("cover", "image/png", "sampul.png", png, tokens.teacher);
    assert.equal(r.http, 201, JSON.stringify(r.json));

    const small = await fetchBytes(`${r.json.data.url}?w=480`);
    assert.equal(small.http, 200);
    assert.equal(small.mime, "image/webp");
    const meta = await sharp(small.buf).metadata();
    assert.equal(meta.width, 480);
    assert.ok(small.buf.length < r.json.data.sizeBytes);

    // ?w tak valid = jatuh ke berkas asli (200, bukan error).
    const weird = await fetchBytes(`${r.json.data.url}?w=abc`);
    assert.equal(weird.http, 200);

    const dbRows = await db
      .select()
      .from(schema.fileVariants)
      .where(eq(schema.fileVariants.fileId, r.json.data.id));
    assert.ok(dbRows.length >= 3, "diharapkan beberapa varian tersimpan");
  });

  it("10. Berkas rusak disimpan apa adanya (fallback) tanpa file yatim", async () => {
    // JPEG terpotong: lolos magic bytes tetapi gagal di-decode.
    // Kebijakan best-effort = simpan asli (kompatibel perilaku lama);
    // yang ditolak tegas hanya kegagalan VALIDASI (magic/dimensi).
    const before = await db.select({ n: sql<number>`count(*)` }).from(schema.files);
    const broken = Buffer.concat([
      Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01]),
      Buffer.from([0x00, 0x11, 0x22, 0x33]),
    ]);
    const r = await upload("cover", "image/jpeg", "rusak.jpg", broken, tokens.teacher);
    assert.equal(r.http, 201, JSON.stringify(r.json));
    assert.equal(r.json.data.sizeBytes, broken.length);

    // Tepat satu baris + satu file: tidak ada yatim/duplikat.
    const after = await db.select({ n: sql<number>`count(*)` }).from(schema.files);
    assert.equal(Number(after[0]?.n ?? -1), Number(before[0]?.n ?? -2) + 1);
    const row = await db
      .select()
      .from(schema.files)
      .where(eq(schema.files.id, r.json.data.id));
    assert.equal(row[0]?.width, null);
    assert.equal(row[0]?.mimeType, "image/jpeg");
    const got = await fetchBytes(r.json.data.url);
    assert.equal(got.http, 200);
    assert.deepEqual(got.buf, broken);
  });

  it("11. Berkas lama tanpa metadata dimensi tetap tersaji (kompatibel mundur)", async () => {
    // Tiru baris pra-optimasi: tanpa width/height/originalSizeBytes.
    const raw = photoPattern(400, 300);
    const png = await sharp(raw, { raw: { width: 400, height: 300, channels: 3 } })
      .png()
      .toBuffer();
    const storageKey = `legacy-${Date.now().toString(36)}.png`;
    const dir = path.resolve("uploads");
    await fs.mkdir(dir, { recursive: true }).catch(() => {});
    const { createHash } = await import("node:crypto");
    await fs.writeFile(path.join(dir, storageKey), png);
    const [h] = (await db.insert(schema.files).values({
      ownerUserId: null,
      kind: "cover",
      originalName: "legacy.png",
      mimeType: "image/png",
      sizeBytes: png.length,
      storageKey,
      url: "/api/v1/files/{id}/content",
      sha256: createHash("sha256").update(png).digest("hex"),
    })) as unknown as [{ insertId: number }];
    const legacyId = Number((h as unknown as { insertId: number }).insertId);
    await db
      .update(schema.files)
      .set({ url: `/api/v1/files/${legacyId}/content` })
      .where(eq(schema.files.id, legacyId));
    // ?w= pada berkas tanpa varian = jatuh ke asli.
    const got = await fetchBytes(`/api/v1/files/${legacyId}/content?w=480`);
    assert.equal(got.http, 200);
    assert.equal(got.mime, "image/png");
    assert.equal(got.buf.length, png.length);
    await fs.unlink(path.join(dir, storageKey)).catch(() => {});
    await db.delete(schema.files).where(eq(schema.files.id, legacyId));
  });
});
