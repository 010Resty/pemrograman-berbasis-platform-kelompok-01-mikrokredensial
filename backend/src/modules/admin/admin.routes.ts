import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  assignHandler,
  createTeacherHandler,
  listUsersHandler,
  overviewHandler,
  reportsHandler,
  unassignHandler,
  updateUserHandler,
  userDetailHandler,
} from "./admin.controller";

import { getRateLimitMetrics } from "../../middlewares/rate-limit.middleware";
import { DbRateLimitStore, getRateLimitStore } from "../../middlewares/rate-limit.store";

const router = Router();
const adminRead = [authenticate, requireRole("admin"), authenticatedReadLimiter()];
const adminWrite = [authenticate, requireRole("admin"), authenticatedWriteLimiter()];

// Metrik rate limiting agregat (tanpa IP/email/token mentah) untuk pemantauan 429.
router.get("/admin/rate-limit/metrics", ...adminRead, (_req, res) => {
  res.status(200).json({
    status: "success",
    message: "Metrik rate limit",
    data: {
      store: getRateLimitStore() instanceof DbRateLimitStore ? "db" : "in-memory",
      counts: getRateLimitMetrics(),
    },
  });
});

// Ringkasan badge sidebar (4 agregat ringan, tanpa daftar).
router.get("/admin/overview", ...adminRead, overviewHandler);

// Laporan agregat read-only (ringkasan + per kursus + filter tanggal).
router.get("/admin/reports", ...adminRead, reportsHandler);

// Manajemen pengguna.
router.get("/admin/users", ...adminRead, listUsersHandler);
router.get("/admin/users/:id", ...adminRead, userDetailHandler);
router.post("/admin/users", ...adminWrite, createTeacherHandler);
router.patch("/admin/users/:id", ...adminWrite, updateUserHandler);

// Penugasan instruktur ke kursus.
router.post("/admin/courses/:id/instructors", ...adminWrite, assignHandler);
router.delete("/admin/courses/:id/instructors/:userId", ...adminWrite, unassignHandler);

export default router;
