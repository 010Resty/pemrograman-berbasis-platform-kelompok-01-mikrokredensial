import "./test-env-stages";
import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import path from "node:path";
import mysql from "mysql2/promise";
import bcrypt from "bcryptjs";
import { migrate } from "drizzle-orm/mysql2/migrator";
import { and, eq } from "drizzle-orm";
import { db, pool } from "../../../db/index";
import * as schema from "../../../db/schema";

/**
 * Tahap 1 model staged (skema + migrasi 0041).
 * - learning_paths.builder_mode default legacy; staged eksplisit.
 * - Tahap Wajib menempel kursus langsung (lane NULL); tahap Pilihan via jalur.
 * - Satu kursus hanya sekali per Path (unik path+course, lintas tahap dan jalur).
 * - Pilihan jalur: upsert (user,stage,lane); completions unik (user,stage) = sticky.
 * - Hapus Path meng-cascade seluruh struktur staged + progresnya.
 *
 * Uji level DB langsung (tanpa HTTP) — kontrak service menyusul tahap berikutnya.
 */

const isDup = (e: unknown) =>
  typeof e === "object" && e !== null && (e as { code?: string }).code === "ER_DUP_ENTRY";

let userId = 0;
const courseIds: number[] = [];
const pathIds: number[] = [];

async function mkCourse(title: string): Promise<number> {
  const [c] = await db.insert(schema.courses).values({
    title,
    description:
      "Deskripsi kursus valid yang cukup panjang untuk lolos validasi tiga puluh karakter.",
    level: "Pemula",
    status: "published",
    priceLabel: "GRATIS",
    priceNominal: 0,
    period: "ongoing",
    outcomes: [],
    tools: [],
    createdBy: userId,
  });
  return Number((c as unknown as { insertId: number }).insertId);
}

async function mkPath(slug: string, builderMode: "legacy" | "staged"): Promise<number> {
  const [p] = await db.insert(schema.learningPaths).values({
    slug,
    title: `Path Uji Staged Cukup Panjang ${slug}`,
    description: "Path uji skema staged.",
    status: "draft",
    priceLabel: "GRATIS",
    priceNominal: 0,
    builderMode,
    createdBy: userId,
  });
  return Number((p as unknown as { insertId: number }).insertId);
}

async function mkStage(pathId: number, kind: "wajib" | "pilihan", title: string, position: number) {
  const [s] = await db
    .insert(schema.pathStages)
    .values({ pathId, kind, title, position });
  return Number((s as unknown as { insertId: number }).insertId);
}

async function mkLane(stageId: number, title: string, position: number) {
  const [l] = await db
    .insert(schema.pathStageLanes)
    .values({ stageId, title, position });
  return Number((l as unknown as { insertId: number }).insertId);
}

async function mkStageCourse(
  pathId: number,
  stageId: number,
  laneId: number | null,
  courseId: number,
  position: number
) {
  const [r] = await db.insert(schema.pathStageCourses).values({
    pathId,
    stageId,
    laneId,
    courseId,
    position,
  });
  return Number((r as unknown as { insertId: number }).insertId);
}

before(async () => {
  const admin = await mysql.createConnection({
    host: "localhost",
    port: 3306,
    user: "root",
    password: "",
  });
  try {
    await admin.query("CREATE DATABASE IF NOT EXISTS aristoteles_test_stg");
  } finally {
    await admin.end();
  }
  await migrate(db, { migrationsFolder: path.resolve("drizzle") });

  const hash = await bcrypt.hash("Katasandi123", 4);
  const [u] = await db.insert(schema.users).values({
    name: "Siswa Staged",
    username: "siswa-stg",
    email: "siswa-stg@uji.io",
    passwordHash: hash,
    role: "student",
  });
  userId = Number((u as unknown as { insertId: number }).insertId);
  courseIds.push(await mkCourse("Course Staged Satu Panjang"));
  courseIds.push(await mkCourse("Course Staged Dua Panjang"));
  courseIds.push(await mkCourse("Course Staged Tiga Panjang"));
});

after(async () => {
  await pool.end();
  const admin = await mysql.createConnection({
    host: "localhost",
    port: 3306,
    user: "root",
    password: "",
  });
  try {
    await admin.query("DROP DATABASE aristoteles_test_stg");
  } finally {
    await admin.end();
  }
});

describe("skema staged + migrasi 0041", () => {
  it("builder_mode default legacy; staged eksplisit tersimpan", async () => {
    const legacyId = await mkPath("stg-legacy", "legacy");
    const stagedId = await mkPath("stg-baru", "staged");
    pathIds.push(legacyId, stagedId);
    const rows = await db
      .select({ id: schema.learningPaths.id, builderMode: schema.learningPaths.builderMode })
      .from(schema.learningPaths)
      .where(eq(schema.learningPaths.id, stagedId));
    assert.equal(rows[0]?.builderMode, "staged");
    const legacyRows = await db
      .select({ builderMode: schema.learningPaths.builderMode })
      .from(schema.learningPaths)
      .where(eq(schema.learningPaths.id, legacyId));
    assert.equal(legacyRows[0]?.builderMode, "legacy");
  });

  it("tahap wajib menempel kursus langsung; tahap pilihan via 2 jalur", async () => {
    const pathId = pathIds[1]!;
    const s1 = await mkStage(pathId, "wajib", "Dasar Web", 0);
    await mkStageCourse(pathId, s1, null, courseIds[0]!, 0);
    const s2 = await mkStage(pathId, "pilihan", "Frontend", 1);
    const lA = await mkLane(s2, "React", 0);
    const lB = await mkLane(s2, "Vue", 1);
    await mkStageCourse(pathId, s2, lA, courseIds[1]!, 0);
    await mkStageCourse(pathId, s2, lB, courseIds[2]!, 0);
    const direct = await db
      .select()
      .from(schema.pathStageCourses)
      .where(
        and(
          eq(schema.pathStageCourses.stageId, s1),
          eq(schema.pathStageCourses.courseId, courseIds[0]!)
        )
      );
    assert.equal(direct.length, 1);
    assert.equal(direct[0]?.laneId, null);
  });

  it("kursus yang sama ditolak bila masuk dua kali di satu Path, boleh di Path lain", async () => {
    const pathId = pathIds[1]!;
    const stages = await db
      .select()
      .from(schema.pathStages)
      .where(eq(schema.pathStages.pathId, pathId));
    assert.ok(stages.length >= 2);
    await assert.rejects(
      mkStageCourse(pathId, stages[1]!.id, null, courseIds[0]!, 1),
      (e: unknown) => isDup(e),
      "duplikat (path,course) wajib ditolak DB"
    );
    const otherPath = await mkPath("stg-lain", "staged");
    pathIds.push(otherPath);
    const s = await mkStage(otherPath, "wajib", "Dasar Lagi", 0);
    const rowId = await mkStageCourse(otherPath, s, null, courseIds[0]!, 0);
    assert.ok(rowId > 0);
  });

  it("pilihan jalur mendukung upsert aktif; completions unik per (user,stage)", async () => {
    const pathId = pathIds[1]!;
    const lanes = await db
      .select()
      .from(schema.pathStageLanes)
      .where(
        eq(
          schema.pathStageLanes.stageId,
          (
            await db
              .select()
              .from(schema.pathStages)
              .where(
                and(
                  eq(schema.pathStages.pathId, pathId),
                  eq(schema.pathStages.kind, "pilihan")
                )
              )
          )[0]!.id
        )
      );
    assert.equal(lanes.length, 2);
    const stageId = lanes[0]!.stageId;
    // Pilih jalur A aktif.
    await db.insert(schema.pathLaneSelections).values({
      userId,
      stageId,
      laneId: lanes[0]!.id,
    });
    // Jalur B juga aktif di level DB (service tahap berikutnya yang menegakkan satu aktif).
    await db.insert(schema.pathLaneSelections).values({
      userId,
      stageId,
      laneId: lanes[1]!.id,
    });
    // Duplikat (user,stage,lane) ditolak → pola upsert aman dipakai service.
    await assert.rejects(
      db.insert(schema.pathLaneSelections).values({
        userId,
        stageId,
        laneId: lanes[0]!.id,
      }),
      (e: unknown) => isDup(e)
    );
    // Upsert: pilih ulang jalur A = aktifkan kembali tanpa baris baru.
    await db
      .insert(schema.pathLaneSelections)
      .values({ userId, stageId, laneId: lanes[0]!.id, status: "active" })
      .onDuplicateKeyUpdate({ set: { status: "active", leftAt: null } });
    const selRows = await db
      .select()
      .from(schema.pathLaneSelections)
      .where(
        and(
          eq(schema.pathLaneSelections.userId, userId),
          eq(schema.pathLaneSelections.stageId, stageId)
        )
      );
    assert.equal(selRows.length, 2);
    // Tandai tahap selesai; duplikat (user,stage) ditolak (sticky).
    await db.insert(schema.pathStageCompletions).values({ userId, stageId });
    await assert.rejects(
      db.insert(schema.pathStageCompletions).values({ userId, stageId }),
      (e: unknown) => isDup(e)
    );
    const compRows = await db
      .select()
      .from(schema.pathStageCompletions)
      .where(
        and(
          eq(schema.pathStageCompletions.userId, userId),
          eq(schema.pathStageCompletions.stageId, stageId)
        )
      );
    assert.equal(compRows.length, 1);
  });

  it("hapus Path meng-cascade seluruh struktur staged + progresnya", async () => {
    const victim = await mkPath("stg-hapus", "staged");
    const s = await mkStage(victim, "wajib", "Hapus Saya", 0);
    await mkStageCourse(victim, s, null, courseIds[1]!, 0);
    const l = await mkLane(s, "Jalur Hapus", 0);
    await db.insert(schema.pathLaneSelections).values({
      userId,
      stageId: s,
      laneId: l,
    });
    await db.insert(schema.pathStageCompletions).values({ userId, stageId: s });
    await db.delete(schema.learningPaths).where(eq(schema.learningPaths.id, victim));
    for (const [tbl, col] of [
      [schema.pathStages, schema.pathStages.pathId],
      [schema.pathStageCourses, schema.pathStageCourses.pathId],
    ] as const) {
      const rows = await db.select().from(tbl).where(eq(col, victim));
      assert.equal(rows.length, 0);
    }
    const lanesLeft = await db
      .select()
      .from(schema.pathStageLanes)
      .where(eq(schema.pathStageLanes.stageId, s));
    assert.equal(lanesLeft.length, 0);
    const selLeft = await db
      .select()
      .from(schema.pathLaneSelections)
      .where(eq(schema.pathLaneSelections.stageId, s));
    assert.equal(selLeft.length, 0);
    const compLeft = await db
      .select()
      .from(schema.pathStageCompletions)
      .where(eq(schema.pathStageCompletions.stageId, s));
    assert.equal(compLeft.length, 0);
  });
});
