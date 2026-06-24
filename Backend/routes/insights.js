import { Router } from "express";
import {
  getRiskReport,
  getAnomalies,
  triggerRiskJob,
  triggerAnomalyJob,
  getThreshold,
  getStudentAnomalies,
} from "../controllers/insightsController.js";
import { protect } from "../middleware/auth.js";
import { authorize, requireRole, loadRoles } from "../middleware/rbac.js";

const router = Router();

router.use(protect);

// ── New RBAC-aware endpoints (Features 2 & 3) ─────────────────────────────────
router.use(loadRoles);
// Threshold tracker: student (own) or faculty/coordinator (authorized students).
// Per-student authorization is enforced inside the controller.
router.get("/threshold/:studentId", getThreshold);
// New-model student anomalies (activity-high / class-low), group-scoped.
router.get(
  "/student-anomalies",
  requireRole("faculty", "class_coordinator"),
  getStudentAnomalies
);

// ── Legacy coordinator endpoints (event-based risk + anomaly) ─────────────────
// eventfaculty also acts as coordinator — both legacy roles can access.
router.get("/risk-report", authorize("coordinator", "eventfaculty"), getRiskReport);
router.get("/anomalies", authorize("coordinator", "eventfaculty"), getAnomalies);
router.post("/run-risk-job", authorize("coordinator", "eventfaculty"), triggerRiskJob);
router.post("/run-anomaly-job", authorize("coordinator", "eventfaculty"), triggerAnomalyJob);

export default router;
