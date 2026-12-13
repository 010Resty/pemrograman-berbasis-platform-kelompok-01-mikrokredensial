import dotenv from "dotenv";
import path from "node:path";

dotenv.config({ path: path.resolve(__dirname, "../../.env") });

import { eq, sql } from "drizzle-orm";
import { db, pool } from "./index";
import {
  courseInstructors,
  courses,
  enrollments,
  learningPathBranchGroups,
  learningPathBranchOptions,
  learningPathEdges,
  learningPathNodes,
  learningPathTeachers,
  learningPaths,
  materials,
  modules,
  pathBranchHistory,
  pathBranchSelections,
  pathCourseProgress,
  pathEnrollments,
  payments,
  patunganGroupMembers,
  patunganGroups,
  progress,
  promoCourseProposals,
  promoCourses,
  quizAttempts,
  quizOptions,
  quizQuestions,
  revenueLedger,
  subModules,
  submissions,
  users,
  voucherRedemptions,
  vouchers,
  certificates,
  courseCategories,
} from "./schema";

/**
 * Seeder FRESH untuk database baru (Learning Path branching DAG).
 *
 * 1. WIPE: hapus seluruh data domain kursus dengan urutan aman-FK
 *    (RESTRICT: learning_path_nodes→courses, vouchers→courses).
 *    Yang DIPERTAHANKAN: users, files, audit_logs, payouts, revenue_settings,
 *    promo_campaigns, instructor_applications/invitations, refresh_tokens.
 * 2. SEED: kategori + 8 Course (7 gratis untuk Path + 1 berbayar standalone)
 *    + modul & materi FLAT (tanpa Submodule) + bank kuis
 *    + Path fullstack-web published (HTML→CSS→(FE|BE)→Fullstack).
 *
 * JANGAN jalankan di production. Menimpa data dev.
 * Cara pakai: npx tsx src/db/seed-fresh.ts
 */

const VALID_TIPTAP = (text: string) =>
  JSON.stringify({
    type: "doc",
    content: [{ type: "paragraph", content: [{ type: "text", text }] }],
  });

const PATH_SLUG = "fullstack-web";

const COURSE_DEFS = [
  { key: "html", title: "HTML Fundamentals" },
  { key: "css", title: "CSS Responsive Design" },
  { key: "js", title: "JavaScript" },
  { key: "svelte", title: "Svelte" },
  { key: "db", title: "Database" },
  { key: "api", title: "API Development" },
  { key: "fullstack", title: "Fullstack Development" },
] as const;

async function count(tbl: object): Promise<number> {
  const r = await db.select({ n: sql<number>`count(*)` }).from(tbl as never);
  return Number((r[0] as { n: number }).n);
}

async function wipe(): Promise<void> {
  // Urutan penting: anak dulu (CASCADE membantu, tapi RESTRICT wajib manual).
  const order: Array<[string, object]> = [
    ["path_branch_selections", pathBranchSelections],
    ["path_branch_history", pathBranchHistory],
    ["path_course_progress", pathCourseProgress],
    ["learning_path_branch_options", learningPathBranchOptions],
    ["learning_path_edges", learningPathEdges],
    ["learning_path_nodes", learningPathNodes],
    ["learning_path_branch_groups", learningPathBranchGroups],
    ["path_enrollments", pathEnrollments],
    ["learning_path_teachers", learningPathTeachers],
    ["learning_paths", learningPaths],
    ["certificates", certificates],
    ["voucher_redemptions", voucherRedemptions],
    ["vouchers", vouchers],
    ["payments", payments],
    ["revenue_ledger", revenueLedger],
    ["promo_courses", promoCourses],
    ["promo_course_proposals", promoCourseProposals],
    ["patungan_group_members", patunganGroupMembers],
    ["patungan_groups", patunganGroups],
    ["submissions", submissions],
    ["quiz_attempts", quizAttempts],
    ["quiz_options", quizOptions],
    ["quiz_questions", quizQuestions],
    ["progress", progress],
    ["enrollments", enrollments],
    ["materials", materials],
    ["sub_modules", subModules],
    ["modules", modules],
    ["course_instructors", courseInstructors],
    ["courses", courses],
  ];
  for (const [name, tbl] of order) {
    const before = await count(tbl);
    if (before > 0) {
      await db.delete(tbl as never);
      console.log(`[wipe] ${name}: ${before} baris dihapus`);
    }
  }
}

async function seed(): Promise<void> {
  const [admin] = await db
    .select({ id: users.id })
    .from(users)
    .where(eq(users.role, "admin"))
    .limit(1);
  const [teacher] = await db
    .select({ id: users.id })
    .from(users)
    .where(eq(users.role, "teacher"))
    .limit(1);

  // 1) Kategori (find-or-create).
  for (const [slug, name] of [
    ["pengembangan-web", "Pengembangan Web"],
    ["basis-data", "Basis Data"],
  ] as Array<[string, string]>) {
    const found = await db
      .select({ id: courseCategories.id })
      .from(courseCategories)
      .where(eq(courseCategories.slug, slug))
      .limit(1);
    if (!found[0]) {
      await db.insert(courseCategories).values({ slug, name, isActive: true, sortOrder: 0 });
      console.log(`[seed] kategori baru: ${slug}`);
    }
  }

  // 2) Courses: 7 gratis (Path) + 1 berbayar standalone (demo payment guard).
  const courseIdByKey = new Map<string, number>();
  for (const def of COURSE_DEFS) {
    const [h] = await db.insert(courses).values({
      title: def.title,
      description: `Course ${def.title} — bagian dari Learning Path Fullstack Web.`,
      category: def.key === "db" ? "Basis Data" : "Pengembangan Web",
      level: "Pemula",
      priceLabel: "GRATIS",
      priceNominal: 0,
      period: "ongoing",
      status: "published",
      outcomes: ["Memahami konsep dasar", "Menyelesaikan latihan"],
      requirements: ["Kemauan belajar"],
      tools: ["Browser", "Editor"],
      createdBy: admin?.id ?? null,
    });
    courseIdByKey.set(def.key, Number((h as unknown as { insertId: number }).insertId));
  }
  const [paidH] = await db.insert(courses).values({
    title: "Kelas Berbayar Demo",
    description: "Course berbayar di luar Path — untuk demo payment guard (402 bila belum bayar).",
    category: "Pengembangan Web",
    level: "Menengah",
    priceLabel: "Rp50.000",
    priceNominal: 50000,
    period: "ongoing",
    status: "published",
    createdBy: admin?.id ?? null,
  });
  const paidCourseId = Number((paidH as unknown as { insertId: number }).insertId);

  if (teacher) {
    for (const id of [...courseIdByKey.values(), paidCourseId]) {
      await db.insert(courseInstructors).values({ courseId: id, userId: teacher.id, isActive: true });
    }
    console.log(`[seed] teacher ${teacher.id} ditugaskan ke 8 course`);
  }

  // 3) Modul + materi FLAT (subModuleId selalu NULL) + bank kuis.
  const QUIZ_BANK: Record<string, Array<{ q: string; options: string[]; correct: number }>> = {
    html: [
      { q: "Tag HTML untuk paragraf adalah?", options: ["<p>", "<div>", "<span>"], correct: 0 },
      { q: "Atribut untuk tautan adalah?", options: ["src", "href", "link"], correct: 1 },
      { q: "Elemen root dokumen HTML?", options: ["<body>", "<html>", "<head>"], correct: 1 },
    ],
    css: [
      { q: "Properti CSS untuk warna teks?", options: ["color", "background", "font"], correct: 0 },
      { q: "Satuan relatif terhadap font induk?", options: ["px", "em", "cm"], correct: 1 },
      { q: "Media query dipakai untuk?", options: ["Animasi", "Responsif", "Grid saja"], correct: 1 },
    ],
    js: [
      { q: "Keyword deklarasi variabel modern?", options: ["var saja", "let/const", "dim"], correct: 1 },
      { q: "Tipe data hasil typeof []?", options: ["array", "object", "list"], correct: 1 },
      { q: "JSON.parse dipakai untuk?", options: ["Stringify", "Parse string JSON", "Fetch"], correct: 1 },
    ],
    svelte: [
      { q: "Runes reaktivitas Svelte 5?", options: ["$state", "useState", "@observable"], correct: 0 },
      { q: "File komponen Svelte berakhiran?", options: [".jsx", ".svelte", ".vue"], correct: 1 },
      { q: "Derived value memakai?", options: ["$derived", "$effect", "$props"], correct: 0 },
    ],
    db: [
      { q: "Primary key berfungsi sebagai?", options: ["Index unik baris", "Foreign key", "View"], correct: 0 },
      { q: "Perintah mengambil data?", options: ["GET", "SELECT", "FETCH"], correct: 1 },
      { q: "Relasi N:M butuh?", options: ["View", "Tabel pivot", "Trigger"], correct: 1 },
    ],
    api: [
      { q: "Method HTTP untuk membuat resource?", options: ["GET", "POST", "DELETE"], correct: 1 },
      { q: "Status sukses pembuatan?", options: ["200", "201", "404"], correct: 1 },
      { q: "Auth umum REST API?", options: ["Cookies saja", "Bearer token", "FTP"], correct: 1 },
    ],
    fullstack: [
      { q: "Frontend berkomunikasi ke backend via?", options: ["SQL langsung", "HTTP API", "SSH"], correct: 1 },
      { q: "Convergence ANY artinya?", options: ["Wajib semua cabang", "Cukup satu cabang", "Tanpa cabang"], correct: 1 },
      { q: "DAG melarang?", options: ["Branch", "Circular dependency", "Converge"], correct: 1 },
    ],
  };

  for (const def of COURSE_DEFS) {
    const courseId = courseIdByKey.get(def.key)!;
    const [mh] = await db.insert(modules).values({
      courseId,
      title: `Modul Inti — ${def.title}`,
      type: "materi",
      position: 1,
    });
    const moduleId = Number((mh as unknown as { insertId: number }).insertId);

    await db.insert(materials).values({
      moduleId,
      subModuleId: null,
      title: `Pengenalan ${def.title}`,
      type: "materi",
      content: VALID_TIPTAP(`Selamat belajar ${def.title}.`),
      contentSchemaVersion: 1,
      passScore: 70,
      position: 1,
    });

    const [qh] = await db.insert(materials).values({
      moduleId,
      subModuleId: null,
      title: `Kuis ${def.title}`,
      type: "kuis",
      content: VALID_TIPTAP(`Kuis pemahaman ${def.title}.`),
      contentSchemaVersion: 1,
      passScore: 70,
      position: 2,
    });
    const quizMaterialId = Number((qh as unknown as { insertId: number }).insertId);

    let pos = 1;
    for (const item of QUIZ_BANK[def.key] ?? []) {
      const [qqh] = await db.insert(quizQuestions).values({
        materialId: quizMaterialId,
        position: pos,
        questionText: item.q,
      });
      const questionId = Number((qqh as unknown as { insertId: number }).insertId);
      let opos = 1;
      for (let i = 0; i < item.options.length; i++) {
        await db.insert(quizOptions).values({
          questionId,
          position: opos++,
          optionText: item.options[i]!,
          isCorrect: i === item.correct,
        });
      }
      pos++;
    }

    if (def.key === "fullstack") {
      await db.insert(materials).values({
        moduleId,
        subModuleId: null,
        title: "Tugas Akhir Fullstack",
        type: "tugas",
        content: VALID_TIPTAP("Kumpulkan tautan repositori proyek fullstack."),
        contentSchemaVersion: 1,
        passScore: 70,
        position: 3,
      });
    }
  }

  // Paid standalone: 1 modul + 1 materi.
  const [pmh] = await db.insert(modules).values({
    courseId: paidCourseId,
    title: "Modul Berbayar",
    type: "materi",
    position: 1,
  });
  await db.insert(materials).values({
    moduleId: Number((pmh as unknown as { insertId: number }).insertId),
    subModuleId: null,
    title: "Materi Premium",
    type: "materi",
    content: VALID_TIPTAP("Materi khusus peserta berbayar."),
    contentSchemaVersion: 1,
    passScore: 70,
    position: 1,
  });

  // 4) Path fullstack-web (reuse 7 course gratis) + publish langsung.
  const [ph] = await db.insert(learningPaths).values({
    slug: PATH_SLUG,
    title: "Fullstack Web",
    description: "HTML → CSS → pilih FE (JS→Svelte) dan/atau BE (DB→API) → Fullstack (ANY).",
    status: "draft",
    version: 1,
    createdBy: admin?.id ?? null,
  });
  const pathId = Number((ph as unknown as { insertId: number }).insertId);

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
  const N = (k: string) => nodeIdByKey.get(k)!;

  const [gh] = await db.insert(learningPathBranchGroups).values({
    pathId,
    key: "minat",
    title: "Pilih Minat",
    description: "Boleh FE saja, BE saja, atau dua-duanya.",
  });
  const groupId = Number((gh as unknown as { insertId: number }).insertId);
  await db.insert(learningPathBranchOptions).values([
    { groupId, fromNodeId: N("css"), entryNodeId: N("js"), title: "Frontend Development", position: 0 },
    { groupId, fromNodeId: N("css"), entryNodeId: N("db"), title: "Backend Development", position: 1 },
  ]);

  await db.insert(learningPathEdges).values([
    { pathId, fromNodeId: N("html"), toNodeId: N("css"), kind: "requires", dependency: "ALL" },
    { pathId, fromNodeId: N("css"), toNodeId: N("js"), kind: "branch", dependency: "ALL", branchGroupId: groupId },
    { pathId, fromNodeId: N("css"), toNodeId: N("db"), kind: "branch", dependency: "ALL", branchGroupId: groupId },
    { pathId, fromNodeId: N("js"), toNodeId: N("svelte"), kind: "requires", dependency: "ALL" },
    { pathId, fromNodeId: N("db"), toNodeId: N("api"), kind: "requires", dependency: "ALL" },
    { pathId, fromNodeId: N("svelte"), toNodeId: N("fullstack"), kind: "converge", dependency: "ANY" },
    { pathId, fromNodeId: N("api"), toNodeId: N("fullstack"), kind: "converge", dependency: "ANY" },
  ]);

  if (teacher) {
    await db.insert(learningPathTeachers).values({
      pathId,
      userId: teacher.id,
      assignedBy: admin?.id ?? null,
    });
  }

  await db
    .update(learningPaths)
    .set({ status: "published", publishedAt: new Date() })
    .where(eq(learningPaths.id, pathId));

  console.log(`[seed-fresh] selesai: 8 courses, path ${pathId} (${PATH_SLUG}) published`);
}

async function main(): Promise<void> {
  console.log("[seed-fresh] WIPE data domain kursus… (users/files/audit/payouts dipertahankan)");
  await wipe();
  console.log("[seed-fresh] SEED database baru…");
  await seed();
  console.log(
    `[seed-fresh] ringkasan: courses=${await count(courses)}, modules=${await count(modules)}, ` +
      `materials=${await count(materials)}, questions=${await count(quizQuestions)}, ` +
      `paths=${await count(learningPaths)}, nodes=${await count(learningPathNodes)}, edges=${await count(learningPathEdges)}`
  );
}

main()
  .catch((e) => {
    console.error("[seed-fresh] gagal:", e);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
