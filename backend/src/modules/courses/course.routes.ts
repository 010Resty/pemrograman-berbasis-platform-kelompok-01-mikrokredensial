import { Router } from "express";
import { authenticate, optionalAuthenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  courseCatalogLimiter,
  courseDetailLimiter,
  courseListLimiter,
} from "../../middlewares/rate-limit.middleware";
import { create, listPublic, listRankingsPublic, listMine, detail, update, remove } from "./course.controller";

const router = Router();
const instructorRouter = Router();

// Katalog publik (hanya published). Kelas Course List / Search per query.
router.get("/", courseCatalogLimiter(), listPublic);

// Peringkat publik per jumlah peserta — SEBELUM "/:id" agar tidak tertelan.
router.get("/rankings", courseListLimiter(), listRankingsPublic);

// Daftar kursus instruktur/admin.
instructorRouter.get(
  "/",
  authenticate,
  requireRole("teacher", "admin"),
  authenticatedReadLimiter(),
  listMine
);

router.post("/", authenticate, requireRole("admin"), authenticatedWriteLimiter(), create);
router.get("/:id", optionalAuthenticate, courseDetailLimiter(), detail);
router.patch("/:id", authenticate, requireRole("admin"), authenticatedWriteLimiter(), update);
router.delete("/:id", authenticate, requireRole("admin"), authenticatedWriteLimiter(), remove);

export default router;
export { instructorRouter };
