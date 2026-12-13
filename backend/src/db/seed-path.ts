import dotenv from "dotenv";
import path from "node:path";

dotenv.config({ path: path.resolve(__dirname, "../../.env") });

import { eq } from "drizzle-orm";
import { db, pool } from "./index";
import {
  courses,
  learningPathBranchGroups,
  learningPathBranchOptions,
  learningPathEdges,
  learningPathNodes,
  learningPaths,
  materials,
  modules,
  users,
} from "./schema";

/**
 * Seeder contoh Learning Path (idempoten).
 * Membuat Path "fullstack-web": HTML → CSS → (FE: JS→Svelte | BE: DB→API) → Fullstack,
 * memakai 7 Course demo gratis + 1 modul + 1 materi per Course.
 * Bila slug sudah ada, berhenti tanpa mengubah apa pun.
 * Cara pakai: npx tsx src/db/seed-path.ts
 */

const SLUG = "fullstack-web";
const VALID_TIPTAP = JSON.stringify({
  type: "doc",
  content: [{ type: "paragraph", content: [{ type: "text", text: "Halo" }] }],
});

const COURSE_DEFS = [
  { key: "html", title: "[Path Demo] HTML Fundamentals" },
  { key: "css", title: "[Path Demo] CSS Responsive Design" },
  { key: "js", title: "[Path Demo] JavaScript" },
  { key: "svelte", title: "[Path Demo] Svelte" },
  { key: "db", title: "[Path Demo] Database" },
  { key: "api", title: "[Path Demo] API Development" },
  { key: "fullstack", title: "[Path Demo] Fullstack Development" },
] as const;

async function main(): Promise<void> {
  const existing = await db
    .select({ id: learningPaths.id, status: learningPaths.status })
    .from(learningPaths)
    .where(eq(learningPaths.slug, SLUG))
    .limit(1);
  if (existing[0]) {
    console.log(`[seed-path] lewati "${SLUG}" (sudah ada, id ${existing[0].id}, ${existing[0].status})`);
    return;
  }

  const [admin] = await db
    .select({ id: users.id })
    .from(users)
    .where(eq(users.role, "admin"))
    .limit(1);

  // 1) Courses (find-or-create by title) — gratis + published agar enroll langsung jalan.
  const courseIdByKey = new Map<string, number>();
  for (const def of COURSE_DEFS) {
    const found = await db
      .select({ id: courses.id })
      .from(courses)
      .where(eq(courses.title, def.title))
      .limit(1);
    if (found[0]) {
      courseIdByKey.set(def.key, found[0].id);
      continue;
    }
    const [h] = await db.insert(courses).values({
      title: def.title,
      description: `Course demo untuk Learning Path ${SLUG} (node ${def.key}).`,
      category: "Pengembangan Web",
      level: "Pemula",
      priceLabel: "GRATIS",
      priceNominal: 0,
      period: "ongoing",
      status: "published",
      createdBy: admin?.id ?? null,
    });
    courseIdByKey.set(def.key, Number((h as unknown as { insertId: number }).insertId));
  }

  // 2) Path draft.
  const [ph] = await db.insert(learningPaths).values({
    slug: SLUG,
    title: "Fullstack Web (Demo Branching)",
    description: "HTML → CSS → pilih FE (JS→Svelte) dan/atau BE (DB→API) → Fullstack.",
    status: "draft",
    version: 1,
    createdBy: admin?.id ?? null,
  });
  const pathId = Number((ph as unknown as { insertId: number }).insertId);

  // 3) Nodes.
  const nodeIdByKey = new Map<string, number>();
  for (const def of COURSE_DEFS) {
    const [nh] = await db.insert(learningPathNodes).values({
      pathId,
      courseId: courseIdByKey.get(def.key)!,
      nodeKey: def.key,
      isStart: def.key === "html",
      isRequired: true,
      position: COURSE_DEFS.findIndex((d) => d.key === def.key),
    });
    nodeIdByKey.set(def.key, Number((nh as unknown as { insertId: number }).insertId));
  }

  // 4) Grup cabang + opsi.
  const [gh] = await db.insert(learningPathBranchGroups).values({
    pathId,
    key: "minat",
    title: "Pilih Minat",
    description: "Peserta boleh pilih FE saja, BE saja, atau dua-duanya.",
  });
  const groupId = Number((gh as unknown as { insertId: number }).insertId);
  await db.insert(learningPathBranchOptions).values([
    {
      groupId,
      fromNodeId: nodeIdByKey.get("css")!,
      entryNodeId: nodeIdByKey.get("js")!,
      title: "Frontend Development",
      position: 0,
    },
    {
      groupId,
      fromNodeId: nodeIdByKey.get("css")!,
      entryNodeId: nodeIdByKey.get("db")!,
      title: "Backend Development",
      position: 1,
    },
  ]);

  // 5) Edges (DAG, tanpa cycle).
  const N = (k: string) => nodeIdByKey.get(k)!;
  await db.insert(learningPathEdges).values([
    { pathId, fromNodeId: N("html"), toNodeId: N("css"), kind: "requires", dependency: "ALL" },
    { pathId, fromNodeId: N("css"), toNodeId: N("js"), kind: "branch", dependency: "ALL", branchGroupId: groupId },
    { pathId, fromNodeId: N("css"), toNodeId: N("db"), kind: "branch", dependency: "ALL", branchGroupId: groupId },
    { pathId, fromNodeId: N("js"), toNodeId: N("svelte"), kind: "requires", dependency: "ALL" },
    { pathId, fromNodeId: N("db"), toNodeId: N("api"), kind: "requires", dependency: "ALL" },
    { pathId, fromNodeId: N("svelte"), toNodeId: N("fullstack"), kind: "converge", dependency: "ANY" },
    { pathId, fromNodeId: N("api"), toNodeId: N("fullstack"), kind: "converge", dependency: "ANY" },
  ]);

  // 6) 1 modul + 1 materi per Course agar completion/sertifikat bisa diuji.
  for (const def of COURSE_DEFS) {
    const courseId = courseIdByKey.get(def.key)!;
    const [mh] = await db.insert(modules).values({
      courseId,
      title: `Modul ${def.key}`,
      type: "materi",
      position: 1,
    });
    const moduleId = Number((mh as unknown as { insertId: number }).insertId);
    await db.insert(materials).values({
      moduleId,
      subModuleId: null,
      title: `Materi ${def.key}`,
      type: "materi",
      content: VALID_TIPTAP,
      contentSchemaVersion: 1,
      passScore: 70,
      position: 1,
    });
  }

  // 7) Publish langsung (tanpa approval, sesuai keputusan).
  await db
    .update(learningPaths)
    .set({ status: "published", publishedAt: new Date() })
    .where(eq(learningPaths.id, pathId));

  console.log(`[seed-path] selesai: path ${pathId} (${SLUG}) published, 7 nodes, 7 edges, 1 grup + 2 opsi`);
}

main()
  .catch((e) => {
    console.error("[seed-path] gagal:", e);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
