/**
 * Insights Controller
 *
 * Exposes REST endpoints for:
 *   GET /api/insights/risk-report      → coordinator: at-risk students list
 *   GET /api/insights/anomalies        → coordinator: event anomaly list
 *   POST /api/insights/run-risk-job    → coordinator: trigger risk scan manually
 *   POST /api/insights/run-anomaly-job → coordinator: trigger anomaly scan manually
 */

import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";
import { computeRiskReport, runRiskJob } from "../services/attendanceRiskService.js";
import {
  detectAnomalies,
  runAnomalyJob,
  detectStudentAnomalies,
} from "../services/anomalyDetectionService.js";
import AttendanceSummary from "../models/AttendanceSummary.js";
import User from "../models/User.js";
import {
  getEffectiveRoles,
  isAdmin,
  hasRole,
  coordinatorGroupIds,
} from "../services/rbacService.js";
import { resolveTerm } from "../utils/term.js";

// ── GET /api/insights/risk-report ─────────────────────────────────────────────
// Returns full risk report. Filters out "safe" entries unless ?all=true
export const getRiskReport = asyncHandler(async (req, res) => {
  const showAll = req.query.all === "true";
  const report = await computeRiskReport();

  const filtered = showAll
    ? report
    : report.filter((e) => e.overallRiskLevel !== "safe");

  // Sort: critical first, then warning, then caution
  const rank = { critical: 3, warning: 2, caution: 1, safe: 0 };
  filtered.sort((a, b) => (rank[b.overallRiskLevel] ?? 0) - (rank[a.overallRiskLevel] ?? 0));

  return successResponse(res, 200, "Risk report fetched.", {
    students: filtered,
    summary: {
      total: report.length,
      critical: report.filter((e) => e.overallRiskLevel === "critical").length,
      warning:  report.filter((e) => e.overallRiskLevel === "warning").length,
      caution:  report.filter((e) => e.overallRiskLevel === "caution").length,
      safe:     report.filter((e) => e.overallRiskLevel === "safe").length,
    },
  });
});

// ── GET /api/insights/anomalies ───────────────────────────────────────────────
export const getAnomalies = asyncHandler(async (req, res) => {
  const result = await detectAnomalies();
  return successResponse(res, 200, "Anomaly detection complete.", result);
});

// ── POST /api/insights/run-risk-job ──────────────────────────────────────────
export const triggerRiskJob = asyncHandler(async (req, res) => {
  const io = req.app.get("io");
  const count = await runRiskJob(io);
  return successResponse(res, 200, `Risk job complete. ${count} notifications sent.`, { notified: count });
});

// ── POST /api/insights/run-anomaly-job ───────────────────────────────────────
export const triggerAnomalyJob = asyncHandler(async (req, res) => {
  const io = req.app.get("io");
  const count = await runAnomalyJob(io);
  return successResponse(res, 200, `Anomaly job complete. ${count} notifications sent.`, { notified: count });
});

// ── GET /api/insights/threshold/:studentId ───────────────────────────────────
// Feature 2 — Threshold Tracker. Single indexed read of the precomputed
// AttendanceSummary (no live aggregation). A student may read their own; a
// faculty/coordinator may read students they are authorized for.
export const getThreshold = asyncHandler(async (req, res) => {
  const { studentId } = req.params;
  const term = resolveTerm(req.query.term);
  const isSelf = String(studentId) === String(req.user._id);

  if (!isSelf) {
    const roles = await getEffectiveRoles(req.user);
    let ok = isAdmin(roles) || hasRole(roles, "faculty");
    if (!ok && hasRole(roles, "class_coordinator")) {
      const target = await User.findById(studentId)
        .select("student.groupId")
        .lean();
      const gid = target?.student?.groupId
        ? String(target.student.groupId)
        : null;
      ok = !!gid && coordinatorGroupIds(roles).includes(gid);
    }
    if (!ok) return errorResponse(res, 403, "Not authorized to view this student.");
  }

  const subjects = await AttendanceSummary.find({
    studentId,
    term,
    scope: "subject",
  })
    .populate("subjectId", "name code")
    .sort({ pct: 1 })
    .lean();

  const overall = await AttendanceSummary.findOne({
    studentId,
    term,
    scope: "overall",
  }).lean();

  const items = subjects.map((s) => ({
    subjectId: s.subjectId?._id || s.subjectId,
    subject: s.subjectId?.name || "Unknown",
    code: s.subjectId?.code || null,
    component: s.component,
    held: s.held,
    attended: s.attended,
    pct: s.pct,
    belowThreshold: s.pct < 75,
    mustAttend: s.consecutiveToReach75, // attend N consecutive to reach 75%
    canMiss: s.canMissWhileAbove75, // can skip N while staying >= 75%
  }));

  return successResponse(res, 200, "Threshold tracker.", {
    term,
    studentId,
    subjects: items,
    overall: overall
      ? {
          classPct: overall.classPct,
          activityPct: overall.activityPct,
          overallPct: overall.overallPct,
          isDefaulter: overall.isDefaulter,
          isAnomaly: overall.isAnomaly,
        }
      : null,
  });
});

// ── GET /api/insights/student-anomalies?groupId=&sectionId= ───────────────────
// Feature 3 — Anomaly Detection over the new AttendanceSummary model.
export const getStudentAnomalies = asyncHandler(async (req, res) => {
  const { groupId, sectionId, term } = req.query;

  // Coordinators are restricted to the groups they own (admins/faculty: any).
  const roles = await getEffectiveRoles(req.user);
  let scopedGroupId = groupId || null;
  if (!isAdmin(roles) && !hasRole(roles, "faculty")) {
    const owned = coordinatorGroupIds(roles);
    if (owned.length === 0) {
      return errorResponse(res, 403, "No coordinator scope.");
    }
    if (scopedGroupId && !owned.includes(String(scopedGroupId))) {
      return errorResponse(res, 403, "Group outside your scope.");
    }
    if (!scopedGroupId && owned.length === 1) scopedGroupId = owned[0];
  }

  const anomalies = await detectStudentAnomalies({
    groupId: scopedGroupId,
    sectionId,
    term,
  });
  return successResponse(res, 200, "Student anomalies.", {
    count: anomalies.length,
    anomalies,
  });
});
