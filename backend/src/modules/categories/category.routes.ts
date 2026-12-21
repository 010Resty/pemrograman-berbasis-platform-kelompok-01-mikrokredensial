import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  publicReadLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  adminListHandler,
  createHandler,
  detailHandler,
  listHandler,
  removeHandler,
  updateHandler,
} from "./category.controller";

const router = Router();
const adminRead = [authenticate, requireRole("admin"), authenticatedReadLimiter()];
const adminWrite = [authenticate, requireRole("admin"), authenticatedWriteLimiter()];

// Daftar aktif untuk dropdown/filter (publik, tanpa data nonaktif).
router.get("/categories", publicReadLimiter(), listHandler);

// Kelola (admin-only): daftar semua + tambah + ubah + hapus.
router.get("/admin/categories", ...adminRead, adminListHandler);
router.get("/admin/categories/:id", ...adminRead, detailHandler);
router.post("/admin/categories", ...adminWrite, createHandler);
router.patch("/admin/categories/:id", ...adminWrite, updateHandler);
router.delete("/admin/categories/:id", ...adminWrite, removeHandler);

export default router;
