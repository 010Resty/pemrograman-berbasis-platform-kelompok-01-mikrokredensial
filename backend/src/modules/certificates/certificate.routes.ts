import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  publicReadLimiter,
  sensitiveIpLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  claimCourseHandler,
  downloadHandler,
  eligibilityHandler,
  globalEligibilityDetailHandler,
  globalEligibilityHandler,
  instructorDetailHandler,
  instructorListHandler,
  instructorSummaryHandler,
  courseCertificateStatusHandler,
  myCertificatesHandler,
  mySignatureHandler,
  myStatusHandler,
  removeSignatureHandler,
  revokeHandler,
  setSignatureHandler,
  verifyHandler,
  verifyQrHandler,
} from "./certificate.controller";

const router = Router();
const manageRead = [authenticate, requireRole("teacher", "admin"), authenticatedReadLimiter()];
const manageWrite = [authenticate, requireRole("teacher", "admin"), authenticatedWriteLimiter()];

// Penerbitan + milik sendiri (peserta berhak akses).
// Sertifikat hanya level kursus: terbit otomatis saat kursus tuntas,
// klaim manual bila auto-issue terlewat.
router.post("/courses/:id/certificate", authenticate, authenticatedWriteLimiter(), claimCourseHandler);
router.get("/me/certificates", authenticate, authenticatedReadLimiter(), myCertificatesHandler);
router.get("/me/certificates/:id/download", authenticate, authenticatedReadLimiter(), downloadHandler);
router.get("/me/courses/:id/certificate-status", authenticate, authenticatedReadLimiter(), myStatusHandler);

// Verifikasi publik via kode (tanpa auth, minimal aman).
// Dibatasi: kode 8-hex bisa dienumerasi tanpa throttle.
router.get("/certificates/verify/:code", sensitiveIpLimiter(), verifyHandler);
// QR dimuat tiap kartu tampil (bisa banyak per halaman) → limiter baca publik.
// Tanpa PII; enumerasi tak lebih dari verify.
router.get("/certificates/verify/:code/qr", publicReadLimiter(), verifyQrHandler);

// Kelola instruktur/admin (terbatas kursus tanggung jawab).
// Urutan penting: /summary sebelum /:certId agar tidak tertelan param.
router.get("/instructor/certificates/summary", ...manageRead, instructorSummaryHandler);
router.get("/instructor/certificates", ...manageRead, instructorListHandler);
router.get("/instructor/certificates/:certId", ...manageRead, instructorDetailHandler);
router.post("/instructor/certificates/:certId/revoke", ...manageWrite, revokeHandler);
// Tanda tangan milik sendiri (instruktur/admin).
router.get("/instructor/signature", ...manageRead, mySignatureHandler);
router.post("/instructor/signature", ...manageWrite, setSignatureHandler);
router.delete("/instructor/signature", ...manageWrite, removeSignatureHandler);
router.get("/instructor/eligibility", ...manageRead, globalEligibilityHandler);
router.get("/instructor/eligibility/:id", ...manageRead, globalEligibilityDetailHandler);
router.get("/instructor/courses/:id/certificate-status", ...manageRead, courseCertificateStatusHandler);
router.get("/instructor/courses/:id/eligibility", ...manageRead, eligibilityHandler);

export default router;
