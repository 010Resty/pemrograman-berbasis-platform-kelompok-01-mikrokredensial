/**
 * Backfill sertifikat kursus untuk era per-kursus.
 *
 * Untuk setiap pasangan (peserta, kursus) dengan enrollment aktif/completed:
 * bila seluruh modul bermateri tuntas (gate per tipe) dan belum ada
 * sertifikat kursus non-revoked → terbitkan sertifikat kursus.
 * Baris sertifikat modul lama TIDAK dihapus/diubah (riwayat).
 *
 * JALANKAN MANUAL (butuh persetujuan eksplisit, sekali saja):
 *   cd backend
 *   npx tsx src/scripts/backfill-course-certificates.ts        # dry-run (laporan saja)
 *   npx tsx src/scripts/backfill-course-certificates.ts --live # benar-benar menerbitkan
 */
import { inArray } from "drizzle-orm";
import { db, pool } from "../db/index";
import * as schema from "../db/schema";
import {
  getCourseEligibility,
  issueCourseCertificate,
} from "../modules/certificates/certificate.service";

const LIVE = process.argv.includes("--live");

async function main(): Promise<void> {
  const enrolls = await db
    .select({ userId: schema.enrollments.userId, courseId: schema.enrollments.courseId })
    .from(schema.enrollments)
    .where(inArray(schema.enrollments.status, ["active", "completed"]));
  const seen = new Set<string>();
  let eligible = 0;
  let issued = 0;
  let skipped = 0;
  for (const e of enrolls) {
    const key = `${e.userId}:${e.courseId}`;
    if (seen.has(key)) continue;
    seen.add(key);
    try {
      const eg = await getCourseEligibility(e.userId, "admin", e.courseId);
      if (!eg.eligible) continue;
      eligible += 1;
      if (eg.certificate && eg.certificate.status !== "revoked") {
        skipped += 1;
        continue;
      }
      if (!LIVE) continue;
      const out = await issueCourseCertificate(e.userId, "admin", e.courseId);
      if (out.created) issued += 1;
      else skipped += 1;
    } catch (err) {
      console.error(`[backfill] lewati user=${e.userId} course=${e.courseId}:`, err instanceof Error ? err.message : err);
    }
  }
  console.log(
    `[backfill] pasangan diperiksa=${seen.size} layak=${eligible} ${LIVE ? `terbit=${issued}` : "(dry-run, tanpa tulis)"} dilewati=${skipped}`
  );
}

main()
  .catch((e) => {
    console.error("[backfill] gagal:", e);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
