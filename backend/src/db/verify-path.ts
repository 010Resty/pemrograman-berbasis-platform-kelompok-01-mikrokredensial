import dotenv from "dotenv";
import path from "node:path";

dotenv.config({ path: path.resolve(__dirname, "../../.env") });

import { sql } from "drizzle-orm";
import { db, pool } from "./index";
import * as s from "./schema";

/** Verifikasi read-only hasil migrate + seed Path. Tidak mengubah data. */
async function main(): Promise<void> {
  const mig = await db.execute(
    sql`SELECT id FROM __drizzle_migrations ORDER BY id DESC LIMIT 3`
  );
  console.log("migrations_tail_ids=" + JSON.stringify((mig[0] as unknown as Array<{ id: number }>).map((r) => r.id)));

  const tables: Array<[string, object]> = [
    ["learning_paths", s.learningPaths],
    ["nodes", s.learningPathNodes],
    ["edges", s.learningPathEdges],
    ["groups", s.learningPathBranchGroups],
    ["options", s.learningPathBranchOptions],
  ];
  for (const [name, tbl] of tables) {
    const r = await db.select({ n: sql<number>`count(*)` }).from(tbl as never);
    console.log(`${name}=${(r[0] as { n: number }).n}`);
  }

  const cols = await db.execute(
    sql`SHOW COLUMNS FROM certificates LIKE 'path_enrollment_id'`
  );
  console.log("cert_path_col_present=" + ((cols[0] as unknown as unknown[]).length > 0));

  const paths = await db
    .select({ id: s.learningPaths.id, slug: s.learningPaths.slug, status: s.learningPaths.status })
    .from(s.learningPaths);
  console.log("paths=" + JSON.stringify(paths));
}

main()
  .catch((e) => {
    console.error("verify gagal:", e);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
