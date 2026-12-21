import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  sensitiveUserLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  createHandler,
  detailHandler,
  disableHandler,
  enableHandler,
  listHandler,
  redeemHandler,
  redemptionsHandler,
  statsHandler,
  validateDiscountHandler,
} from "./voucher.controller";

const router = Router();
const adminRead = [authenticate, requireRole("admin"), authenticatedReadLimiter()];
const adminWrite = [authenticate, requireRole("admin"), authenticatedWriteLimiter()];

// Penukaran oleh peserta (dibatasi per pengguna agar kode tidak bisa di-brute-force).
router.post("/vouchers/redeem", authenticate, sensitiveUserLimiter(), redeemHandler);
// Cek voucher diskon tanpa menghanguskan (untuk kalkulasi total checkout).
router.post("/vouchers/validate", authenticate, sensitiveUserLimiter(), validateDiscountHandler);

// Kelola voucher (admin). Daftarkan rute spesifik sebelum :code.
router.post("/admin/vouchers", ...adminWrite, createHandler);
router.get("/admin/vouchers", ...adminRead, listHandler);
router.get("/admin/vouchers/stats", ...adminRead, statsHandler);
router.get("/admin/vouchers/:code/redemptions", ...adminRead, redemptionsHandler);
router.post("/admin/vouchers/:code/disable", ...adminWrite, disableHandler);
router.post("/admin/vouchers/:code/enable", ...adminWrite, enableHandler);
router.get("/admin/vouchers/:code", ...adminRead, detailHandler);

export default router;
