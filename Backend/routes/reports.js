import { Router } from "express";
import {
  getMyReport,
  getStudentReport,
  exportMyReport,
  exportStudentReport,
  createReportJob,
  getReportJob,
  getMyReportGroups,
  downloadReportJob,
} from "../controllers/reportController.js";
import { protect } from "../middleware/auth.js";
import { authorize, requireRole, loadRoles } from "../middleware/rbac.js";

const router = Router();

router.use(protect);

// Student — own report
router.get("/student/me", getMyReport);
router.get("/student/me/export", exportMyReport);

// Faculty / Coordinator — any student's report
router.get("/student/:studentId", authorize("eventfaculty", "coordinator"), getStudentReport);
router.get(
  "/student/:studentId/export",
  authorize("eventfaculty", "coordinator"),
  exportStudentReport
);

// ── Feature 4 — async section/group CSV report jobs ───────────────────────────
// NOTE: keep the static "/my-groups" route BEFORE the "/:jobId" param route,
// otherwise Express captures "my-groups" as a jobId.
router.get("/my-groups", loadRoles, requireRole("faculty", "class_coordinator"), getMyReportGroups);
router.post("/", loadRoles, requireRole("faculty", "class_coordinator"), createReportJob);
router.get("/:jobId/download", loadRoles, downloadReportJob);
router.get("/:jobId", loadRoles, getReportJob);

export default router;
