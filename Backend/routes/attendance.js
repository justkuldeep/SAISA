import { Router } from "express";
import {
  markAttendance,
  bulkMarkAttendance,
  getMyAttendance,
  getMySubjectAttendance,
  getStudentAttendance,
  getClassAttendanceSummary,
  verifyBatch,
  exportReport,
  getDashboardSummary,
} from "../controllers/attendanceController.js";
import {
  submitClassVerificationRequest,
  getClassVerificationRequests,
  approveClassVerificationRequest,
  rejectClassVerificationRequest,
} from "../controllers/classVerificationController.js";
import { protect } from "../middleware/auth.js";
import { authorize } from "../middleware/rbac.js";

const router = Router();

router.use(protect);

router.get("/my", getMyAttendance);
router.get("/my/subjects", getMySubjectAttendance);   // ← subject-wise hierarchy
router.get("/dashboard-summary", getDashboardSummary);

// ── Class attendance issue solver ─────────────────────────────────────────────
router.post("/class-verify-request", authorize("student"), submitClassVerificationRequest);
router.get("/class-verification-requests", authorize("eventfaculty"), getClassVerificationRequests);
router.put("/class-verification-requests/:id/approve", authorize("eventfaculty"), approveClassVerificationRequest);
router.put("/class-verification-requests/:id/reject", authorize("eventfaculty"), rejectClassVerificationRequest);
router.post("/mark", authorize("coordinator", "eventfaculty"), markAttendance);
router.post("/bulk", authorize("coordinator", "eventfaculty"), bulkMarkAttendance);
router.put("/verify-batch", authorize("coordinator", "eventfaculty"), verifyBatch);
router.get("/summary", authorize("coordinator", "eventfaculty"), getClassAttendanceSummary);
router.get("/export", authorize("coordinator", "eventfaculty"), exportReport);
router.get("/student/:studentId", authorize("coordinator", "eventfaculty"), getStudentAttendance);

export default router;
