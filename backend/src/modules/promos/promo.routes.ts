import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  publicReadLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  addCourseHandler,
  adminDetailHandler,
  adminListHandler,
  adminProposalsHandler,
  approveProposalHandler,
  courseQuoteHandler,
  createHandler,
  detailHandler,
  listHandler,
  markSeenHandler,
  myPromosHandler,
  myProposalsHandler,
  patchHandler,
  proposeHandler,
  rejectProposalHandler,
  removeCourseHandler,
  removeHandler,
} from "./promo.controller";

const router = Router();
const adminRead = [authenticate, requireRole("admin"), authenticatedReadLimiter()];
const adminWrite = [authenticate, requireRole("admin"), authenticatedWriteLimiter()];
const instructorRead = [authenticate, requireRole("teacher", "admin"), authenticatedReadLimiter()];
const instructorWrite = [authenticate, requireRole("teacher", "admin"), authenticatedWriteLimiter()];

// Baca publik (landing + katalog): hanya kampanye aktif dalam jendela waktu,
// kursus published saja. Rute spesifik didaftarkan sebelum :slug.
router.get("/promos/course/:courseId", publicReadLimiter(), courseQuoteHandler);
router.get("/promos", publicReadLimiter(), listHandler);
router.get("/promos/:slug", publicReadLimiter(), detailHandler);

// Instruktur: ajukan kursus ke promo + lihat miliknya.
// Didaftarkan sebelum /promos/:slug agar tidak tertangkap rute publik.
router.post("/instructor/promos/:slug/proposals", ...instructorWrite, proposeHandler);
router.get("/instructor/promo-proposals", ...instructorRead, myProposalsHandler);
router.post("/instructor/promo-proposals/seen", ...instructorWrite, markSeenHandler);
router.get("/instructor/promos", ...instructorRead, myPromosHandler);

// Kelola (admin-only): CRUD kampanye + keanggotaan kursus per promo.
router.post("/admin/promos", ...adminWrite, createHandler);
router.get("/admin/promos", ...adminRead, adminListHandler);
router.get("/admin/promos/:slug", ...adminRead, adminDetailHandler);
router.patch("/admin/promos/:slug", ...adminWrite, patchHandler);
router.delete("/admin/promos/:slug", ...adminWrite, removeHandler);
router.post("/admin/promos/:slug/courses", ...adminWrite, addCourseHandler);
router.delete("/admin/promos/:slug/courses/:courseId", ...adminWrite, removeCourseHandler);
// Antrean pengajuan instruktur (approve = kursus masuk promo).
router.get("/admin/promo-proposals", ...adminRead, adminProposalsHandler);
router.post("/admin/promo-proposals/:id/approve", ...adminWrite, approveProposalHandler);
router.post("/admin/promo-proposals/:id/reject", ...adminWrite, rejectProposalHandler);

export default router;
