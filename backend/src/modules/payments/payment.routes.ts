import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  paymentCreationLimiter,
  sensitiveUserLimiter,
  webhookLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  attachProofHandler,
  cancelHandler,
  createHandler,
  createPathHandler,
  listHandler,
  markPaymentsSeenHandler,
  myPaymentHandler,
  notifyHandler,
  qrHandler,
  refreshHandler,
  verifyHandler,
} from "./payment.controller";

const router = Router();
const adminRead = [authenticate, requireRole("admin"), authenticatedReadLimiter()];
const adminWrite = [authenticate, requireRole("admin"), authenticatedWriteLimiter()];

// Pembayaran QRIS: manual lawas (bukti + verifikasi admin) + DOKU dinamis.
// Pembuatan antrean dibatasi per pengguna (di atas idempotency antrean menunggu
// yang sudah ada), aksi sensitif lain per pengguna, status baca per pengguna.
router.post("/courses/:id/payments", authenticate, paymentCreationLimiter(), createHandler);
router.post("/paths/:id/payments", authenticate, paymentCreationLimiter(), createPathHandler);
router.patch("/payments/:id/proof", authenticate, sensitiveUserLimiter(), attachProofHandler);
router.delete("/payments/:id", authenticate, sensitiveUserLimiter(), cancelHandler);
router.get("/payments/:id/qr", authenticate, authenticatedReadLimiter(), qrHandler);
router.post("/payments/:id/doku/refresh", authenticate, sensitiveUserLimiter(), refreshHandler);
router.get("/me/payments", authenticate, authenticatedReadLimiter(), myPaymentHandler);
router.post("/me/payments/seen", authenticate, authenticatedWriteLimiter(), markPaymentsSeenHandler);
// Webhook DOKU: publik (tanpa JWT) + verifikasi signature RSA di handler.
// Sengaja BUKAN limiter OTP/payment — retry provider tidak boleh terblokirnya.
router.post("/payments/doku/notify", webhookLimiter(), notifyHandler);

// Antrean + verifikasi (admin).
router.get("/admin/payments", ...adminRead, listHandler);
router.post("/admin/payments/:id/verify", ...adminWrite, verifyHandler);

export default router;
