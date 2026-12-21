import { Router } from "express";
import { authenticate, optionalAuthenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  learningPathCatalogLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  accessHandler,
  addEdgeHandler,
  addNodeHandler,
  addStageCourseHandler,
  archiveHandler,
  assignTeacherHandler,
  claimCertHandler,
  courseAccessHandler,
  createGroupHandler,
  createHandler,
  createOptionHandler,
  createStageHandler,
  createStageLaneHandler,
  detailHandler,
  enrollHandler,
  historyHandler,
  leaveHandler,
  listHandler,
  myEnrollmentsHandler,
  patchHandler,
  patchNodeHandler,
  progressHandler,
  publishHandler,
  removeEdgeHandler,
  removeGroupHandler,
  removeNodeHandler,
  removeStageCourseHandler,
  removeStageHandler,
  removeStageLaneHandler,
  selectHandler,
  selectionsHandler,
  stagedTreeHandler,
  unarchiveHandler,
  deleteHandler,
  unassignTeacherHandler,
  updateGroupHandler,
  updateStageCourseHandler,
  updateStageHandler,
  updateStageLaneHandler,
} from "./learning-path.controller";

const router = Router();
const adminRead = [authenticate, requireRole("admin"), authenticatedReadLimiter()];
const adminWrite = [authenticate, requireRole("admin"), authenticatedWriteLimiter()];

// Katalog publik (hanya published untuk anonim; admin/wali lihat semua via token opsional)
router.get("/learning-paths", optionalAuthenticate, learningPathCatalogLimiter(), listHandler);
router.get("/learning-paths/:id", optionalAuthenticate, learningPathCatalogLimiter(), detailHandler);

// Kelola Admin (publish langsung, tanpa approval)
router.post("/admin/paths", ...adminWrite, createHandler);
router.patch("/admin/paths/:id", ...adminWrite, patchHandler);
router.post("/admin/paths/:id/publish", ...adminWrite, publishHandler);
router.post("/admin/paths/:id/archive", ...adminWrite, archiveHandler);
router.post("/admin/paths/:id/unarchive", ...adminWrite, unarchiveHandler);
router.delete("/admin/paths/:id", ...adminWrite, deleteHandler);
router.post("/admin/paths/:id/courses", ...adminWrite, addNodeHandler);
router.patch("/admin/paths/:id/nodes/:nodeId", ...adminWrite, patchNodeHandler);
router.delete("/admin/paths/:id/nodes/:nodeId", ...adminWrite, removeNodeHandler);
router.post("/admin/paths/:id/graph/edges", ...adminWrite, addEdgeHandler);
router.delete("/admin/paths/:id/graph/edges/:edgeId", ...adminWrite, removeEdgeHandler);
router.post("/admin/paths/:id/branches/groups", ...adminWrite, createGroupHandler);
router.post("/admin/paths/:id/branches/groups/:groupId/options", ...adminWrite, createOptionHandler);
router.delete("/admin/paths/:id/branches/groups/:groupId", ...adminWrite, removeGroupHandler);
router.patch("/admin/paths/:id/branches/groups/:groupId", ...adminWrite, updateGroupHandler);

// Tahap (model staged; builder vertikal)
router.post("/admin/paths/:id/stages", ...adminWrite, createStageHandler);
router.get("/admin/paths/:id/stages", ...adminRead, stagedTreeHandler);
router.patch("/admin/paths/:id/stages/:stageId", ...adminWrite, updateStageHandler);
router.delete("/admin/paths/:id/stages/:stageId", ...adminWrite, removeStageHandler);
router.post("/admin/paths/:id/stages/:stageId/lanes", ...adminWrite, createStageLaneHandler);
router.patch("/admin/paths/:id/lanes/:laneId", ...adminWrite, updateStageLaneHandler);
router.delete("/admin/paths/:id/lanes/:laneId", ...adminWrite, removeStageLaneHandler);
router.post("/admin/paths/:id/stages/:stageId/courses", ...adminWrite, addStageCourseHandler);
router.patch("/admin/paths/:id/stages/:stageId/courses/:itemId", ...adminWrite, updateStageCourseHandler);
router.delete("/admin/paths/:id/stages/:stageId/courses/:itemId", ...adminWrite, removeStageCourseHandler);
router.post("/admin/paths/:id/teachers", ...adminWrite, assignTeacherHandler);
router.delete("/admin/paths/:id/teachers/:userId", ...adminWrite, unassignTeacherHandler);

// Peserta: enroll + akses + progres (backend sumber kebenaran)
router.post("/paths/:id/enroll", authenticate, authenticatedWriteLimiter(), enrollHandler);
router.get("/me/path-enrollments", authenticate, authenticatedReadLimiter(), myEnrollmentsHandler);
router.get("/paths/:id/access", authenticate, authenticatedReadLimiter(), accessHandler);
router.get("/paths/:id/progress", authenticate, authenticatedReadLimiter(), progressHandler);
router.get("/paths/:id/enrollments/:enrollmentId/courses/:courseId/access", authenticate, authenticatedReadLimiter(), courseAccessHandler);
router.post("/paths/:id/enrollments/:enrollmentId/courses/:courseId/certificate", authenticate, authenticatedWriteLimiter(), claimCertHandler);

// Cabang: pilih banyak, tinggalkan (ditolak bila sudah ada Course completed), riwayat append-only
router.post("/paths/:id/enrollments/:enrollmentId/branches/select", authenticate, authenticatedWriteLimiter(), selectHandler);
router.post("/paths/:id/enrollments/:enrollmentId/branches/leave", authenticate, authenticatedWriteLimiter(), leaveHandler);
router.get("/paths/:id/enrollments/:enrollmentId/branches/selections", authenticate, authenticatedReadLimiter(), selectionsHandler);
router.get("/paths/:id/enrollments/:enrollmentId/branches/history", authenticate, authenticatedReadLimiter(), historyHandler);

export default router;
