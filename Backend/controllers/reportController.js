/**
 * Student Report Generation Module
 *
 * Produces a single consolidated attendance report for a student that unifies
 * every SAISA feature:
 *   • Profile
 *   • Class attendance (subject-wise, theory + practical) with 75% threshold
 *     tracking (canMiss / mustAttend / risk level)
 *   • Activity (event) attendance with per-event breakdown
 *   • Overall combined attendance
 *   • Anomaly flag (low in-class attendance but high activity attendance)
 *   • Attendance-issue / verification request history (class + event)
 *
 * Routes (mounted under /api/reports):
 *   GET /student/me                 (student)            → own report JSON
 *   GET /student/me/export          (student)            → own report CSV
 *   GET /student/:studentId         (eventfaculty/coord) → report JSON
 *   GET /student/:studentId/export  (eventfaculty/coord) → report CSV
 */

import fs from "fs";
import mongoose from "mongoose";
import Attendance from "../models/Attendance.js";
import EventAttendance from "../models/EventAttendance.js";
import VerificationRequest from "../models/VerificationRequest.js";
import Event from "../models/Event.js"; // ensure "Event" model is registered for populate
import User from "../models/User.js";
import ReportJob from "../models/ReportJob.js";
import StudentGroup from "../models/StudentGroup.js";
import ActivityLog from "../models/ActivityLog.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";
import { computeSubjectRisk } from "../services/attendanceRiskService.js";
import { processReportJob, reportFilePath } from "../services/reportWorker.js";
import { resolveTerm } from "../utils/term.js";
import {
  getEffectiveRoles,
  isAdmin,
  hasRole,
  coordinatorGroupIds,
} from "../services/rbacService.js";

// ── Anomaly tuning (low in-class attendance vs high activity attendance) ───────
const CLASS_LOW_THRESHOLD = 75; // in-class % considered "low"
const ACTIVITY_HIGH_THRESHOLD = 75; // activity % considered "high"
const ANOMALY_GAP = 20; // activity must exceed class by at least this many points

function getBranchFromEnrollment(enrollmentNumber) {
  if (!enrollmentNumber) return null;
  const e = enrollmentNumber.toUpperCase();
  if (e.includes("CL") || e.includes("AL")) return "AIML";
  if (e.includes("CS")) return "CS";
  if (e.includes("CD")) return "DS";
  if (e.includes("EC")) return "EC";
  if (e.includes("IT")) return "IT";
  return null;
}

const pct = (present, total) =>
  total > 0 ? Math.round((present / total) * 100) : 0;

// ── Core builder ──────────────────────────────────────────────────────────────

async function buildStudentReport(student) {
  const studentId = student._id;

  // 1) Class attendance grouped by subject + classType
  const classRecords = await Attendance.find({
    student: studentId,
    type: "class",
  }).lean();

  const subjectMap = {};
  for (const rec of classRecords) {
    const key = `${rec.subject || "Unknown"}__${rec.classType || "theory"}`;
    if (!subjectMap[key]) {
      subjectMap[key] = {
        subject: rec.subject || "Unknown",
        classType: rec.classType || "theory",
        total: 0,
        present: 0,
        absent: 0,
        late: 0,
      };
    }
    const e = subjectMap[key];
    e.total++;
    if (rec.status === "present") e.present++;
    else if (rec.status === "absent") e.absent++;
    else if (rec.status === "late") e.late++;
  }

  const theory = [];
  const practical = [];
  for (const e of Object.values(subjectMap)) {
    const presentEff = e.present + e.late; // late counts as attended
    const risk = computeSubjectRisk({ present: presentEff, total: e.total });
    const entry = {
      subject: e.subject,
      classType: e.classType,
      total: e.total,
      present: e.present,
      absent: e.absent,
      late: e.late,
      percentage: pct(presentEff, e.total),
      canMiss: risk.canMiss,
      mustAttend: risk.mustAttend,
      riskLevel: risk.riskLevel,
    };
    (e.classType === "practical" ? practical : theory).push(entry);
  }
  theory.sort((a, b) => a.subject.localeCompare(b.subject));
  practical.sort((a, b) => a.subject.localeCompare(b.subject));

  const sumBy = (arr, f) => arr.reduce((s, x) => s + f(x), 0);
  const theoryTotal = sumBy(theory, (x) => x.total);
  const theoryPresent = sumBy(theory, (x) => x.present + x.late);
  const practicalTotal = sumBy(practical, (x) => x.total);
  const practicalPresent = sumBy(practical, (x) => x.present + x.late);
  const classTotal = theoryTotal + practicalTotal;
  const classPresent = theoryPresent + practicalPresent;

  // 2) Activity (event) attendance with per-event breakdown
  const eventRecords = await EventAttendance.find({ student: studentId })
    .populate("event", "title date durationDays")
    .lean();

  const eventMap = {};
  for (const r of eventRecords) {
    const ev = r.event;
    if (!ev) continue;
    const id = ev._id.toString();
    if (!eventMap[id]) {
      eventMap[id] = {
        title: ev.title,
        date: ev.date,
        durationDays: ev.durationDays || 1,
        marked: 0,
        present: 0,
      };
    }
    eventMap[id].marked++;
    if (r.status === "present") eventMap[id].present++;
  }
  const activities = Object.values(eventMap)
    .map((a) => ({
      ...a,
      percentage: pct(a.present, a.durationDays),
    }))
    .sort((a, b) => new Date(b.date) - new Date(a.date));

  const activityTotal = activities.length; // events participated
  const activityPresent = activities.filter((a) => a.present > 0).length;
  // Day-level percentage (present days / total possible days)
  const activityDayTotal = sumBy(activities, (a) => a.durationDays);
  const activityDayPresent = sumBy(activities, (a) => a.present);
  const activityPct = pct(activityDayPresent, activityDayTotal);

  // 3) Overall combined (class days + activity days)
  const grandTotal = classTotal + activityDayTotal;
  const grandPresent = classPresent + activityDayPresent;

  const classPct = pct(classPresent, classTotal);

  // 4) Anomaly: in-class low but activity high
  const isAnomaly =
    classTotal > 0 &&
    activityDayTotal > 0 &&
    classPct < CLASS_LOW_THRESHOLD &&
    activityPct >= ACTIVITY_HIGH_THRESHOLD &&
    activityPct - classPct >= ANOMALY_GAP;

  // 5) Verification / issue request history (class + event)
  const requests = await VerificationRequest.find({ student: studentId })
    .populate("event", "title")
    .sort({ createdAt: -1 })
    .lean();

  const issueSummary = { pending: 0, approved: 0, rejected: 0, total: requests.length };
  const issues = requests.map((r) => {
    issueSummary[r.status] = (issueSummary[r.status] || 0) + 1;
    return {
      kind: r.kind,
      subject: r.kind === "class" ? r.subject : r.event?.title || "Event",
      classType: r.classType || null,
      date: r.kind === "class" ? r.attendanceDate : null,
      day: r.kind === "event" ? r.day : null,
      reason: r.reason,
      status: r.status,
      facultyNote: r.facultyNote,
      createdAt: r.createdAt,
    };
  });

  // At-risk subjects shortlist
  const atRiskSubjects = [...theory, ...practical]
    .filter((s) => s.riskLevel !== "safe")
    .sort((a, b) => a.percentage - b.percentage);

  return {
    generatedAt: new Date(),
    student: {
      _id: student._id,
      name: student.name,
      email: student.email,
      enrollmentNumber: student.enrollmentNumber,
      semester: student.semester,
      department: student.department,
      branch: getBranchFromEnrollment(student.enrollmentNumber),
    },
    class: {
      theory,
      practical,
      overallTheory: {
        total: theoryTotal,
        present: theoryPresent,
        percentage: pct(theoryPresent, theoryTotal),
      },
      overallPractical: {
        total: practicalTotal,
        present: practicalPresent,
        percentage: pct(practicalPresent, practicalTotal),
      },
      overall: {
        total: classTotal,
        present: classPresent,
        percentage: classPct,
      },
    },
    activity: {
      events: activities,
      eventsParticipated: activityTotal,
      eventsAttended: activityPresent,
      overall: {
        totalDays: activityDayTotal,
        presentDays: activityDayPresent,
        percentage: activityPct,
      },
    },
    overall: {
      total: grandTotal,
      present: grandPresent,
      percentage: pct(grandPresent, grandTotal),
    },
    anomaly: {
      isAnomaly,
      classPct,
      activityPct,
      explanation: isAnomaly
        ? `In-class attendance (${classPct}%) is below ${CLASS_LOW_THRESHOLD}% while activity attendance (${activityPct}%) is high — possible over-reliance on activity attendance.`
        : null,
    },
    atRiskSubjects,
    issues: { summary: issueSummary, items: issues },
  };
}

// ── CSV serialisation ──────────────────────────────────────────────────────────

function buildCsv(report) {
  const lines = [];
  const esc = (v) => `"${String(v ?? "").replace(/"/g, '""')}"`;
  const row = (...cols) => lines.push(cols.map(esc).join(","));

  row("SAISA Student Attendance Report");
  row("Generated", new Date(report.generatedAt).toLocaleString());
  row();
  row("Name", report.student.name);
  row("Enrollment", report.student.enrollmentNumber);
  row("Semester", report.student.semester);
  row("Branch", report.student.branch);
  row();

  row("OVERALL");
  row("Overall %", `${report.overall.percentage}%`, `${report.overall.present}/${report.overall.total}`);
  row("Class %", `${report.class.overall.percentage}%`, `${report.class.overall.present}/${report.class.overall.total}`);
  row("Activity %", `${report.activity.overall.percentage}%`, `${report.activity.overall.presentDays}/${report.activity.overall.totalDays}`);
  row("Anomaly Student", report.anomaly.isAnomaly ? "YES" : "No", report.anomaly.explanation || "");
  row();

  row("CLASS ATTENDANCE (SUBJECT-WISE)");
  row("Subject", "Type", "Present", "Absent", "Total", "%", "Risk", "Can Miss", "Must Attend");
  for (const s of [...report.class.theory, ...report.class.practical]) {
    row(s.subject, s.classType, s.present, s.absent, s.total, `${s.percentage}%`, s.riskLevel, s.canMiss, s.mustAttend);
  }
  row();

  row("ACTIVITY ATTENDANCE");
  row("Event", "Date", "Present Days", "Total Days", "%");
  for (const a of report.activity.events) {
    row(a.title, new Date(a.date).toLocaleDateString(), a.present, a.durationDays, `${a.percentage}%`);
  }
  row();

  row("ATTENDANCE ISSUES / VERIFICATION REQUESTS");
  row("Type", "Subject/Event", "Date", "Status", "Reason");
  for (const i of report.issues.items) {
    row(
      i.kind,
      i.subject,
      i.date ? new Date(i.date).toLocaleDateString() : i.day ? `Day ${i.day}` : "",
      i.status,
      i.reason
    );
  }

  return lines.join("\n");
}

// ── Resolve + authorise the target student ─────────────────────────────────────

async function resolveStudent(req) {
  const targetId = req.params.studentId || req.user._id;
  const student = await User.findOne({ _id: targetId, role: "student" }).lean();
  return student;
}

// ── Handlers ───────────────────────────────────────────────────────────────────

export const getMyReport = asyncHandler(async (req, res) => {
  const report = await buildStudentReport(req.user);
  return successResponse(res, 200, "Report generated.", { report });
});

export const getStudentReport = asyncHandler(async (req, res) => {
  const student = await resolveStudent(req);
  if (!student) return errorResponse(res, 404, "Student not found.");
  const report = await buildStudentReport(student);
  return successResponse(res, 200, "Report generated.", { report });
});

export const exportMyReport = asyncHandler(async (req, res) => {
  const report = await buildStudentReport(req.user);
  sendCsv(res, report);
});

export const exportStudentReport = asyncHandler(async (req, res) => {
  const student = await resolveStudent(req);
  if (!student) return errorResponse(res, 404, "Student not found.");
  const report = await buildStudentReport(student);
  sendCsv(res, report);
});

function sendCsv(res, report) {
  const csv = buildCsv(report);
  const safeName = (report.student.enrollmentNumber || report.student.name || "student")
    .toString()
    .replace(/[^a-z0-9]/gi, "_");
  res.setHeader("Content-Type", "text/csv");
  res.setHeader(
    "Content-Disposition",
    `attachment; filename="report-${safeName}-${Date.now()}.csv"`
  );
  res.send(csv);
}

// ═══════════════════════════════════════════════════════════════════════════════
// Feature 4 — Async section/group CSV reports (ReportJob queue)
// ═══════════════════════════════════════════════════════════════════════════════

// ── POST /api/reports  (faculty / coordinator) ────────────────────────────────
// Enqueues a ReportJob and kicks the worker off-thread. Returns the job id;
// the client polls GET /api/reports/:jobId until status === "completed".
export const createReportJob = asyncHandler(async (req, res) => {
  const { groupId, sectionId } = req.body;
  const term = resolveTerm(req.body.term);

  if (!groupId && !sectionId) {
    return errorResponse(res, 400, "Provide groupId or sectionId.");
  }
  if (groupId && !mongoose.isValidObjectId(groupId)) {
    return errorResponse(res, 400, "Invalid groupId.");
  }
  if (sectionId && !mongoose.isValidObjectId(sectionId)) {
    return errorResponse(res, 400, "Invalid sectionId.");
  }

  // Coordinators may only report on groups they own.
  const roles = await getEffectiveRoles(req.user);
  if (!isAdmin(roles) && !hasRole(roles, "faculty")) {
    const owned = coordinatorGroupIds(roles);
    if (!groupId || !owned.includes(String(groupId))) {
      return errorResponse(res, 403, "You can only report on your own group.");
    }
  }

  const job = await ReportJob.create({
    requestedBy: req.user._id,
    scope: { groupId: groupId || null, sectionId: sectionId || null, term },
    status: "queued",
  });

  await ActivityLog.create({
    performedBy: req.user._id,
    action: "report.enqueue",
    targetType: "ReportJob",
    targetId: job._id,
    metadata: { groupId: groupId || null, sectionId: sectionId || null, term },
    ipAddress: req.ip || "",
  });

  // Fire-and-forget; do not block the response on generation.
  setImmediate(() => {
    processReportJob(job._id).catch((e) =>
      console.error("[reportWorker] job failed:", e.message)
    );
  });

  return successResponse(res, 202, "Report job queued.", { jobId: job._id, status: job.status });
});

// ── GET /api/reports/my-groups  (faculty / coordinator) ───────────────────────
// Returns the groups the caller may run a section/group CSV report on. A
// coordinator sees only the groups they own; faculty/admin see all active
// groups. Used by the app to populate the "generate report" picker.
export const getMyReportGroups = asyncHandler(async (req, res) => {
  const roles = await getEffectiveRoles(req.user);

  let filter = { isActive: true };
  if (!isAdmin(roles) && !hasRole(roles, "faculty")) {
    const owned = coordinatorGroupIds(roles);
    if (owned.length === 0) {
      return successResponse(res, 200, "No groups in your scope.", { groups: [] });
    }
    filter = { _id: { $in: owned }, isActive: true };
  }

  const groups = await StudentGroup.find(filter)
    .select("label memberCount sectionId")
    .sort({ label: 1 })
    .lean();

  return successResponse(res, 200, "Report groups.", {
    groups: groups.map((g) => ({
      groupId: g._id,
      label: g.label,
      memberCount: g.memberCount,
      sectionId: g.sectionId,
    })),
  });
});

// ── GET /api/reports/:jobId  (owner / faculty / coordinator) ──────────────────
export const getReportJob = asyncHandler(async (req, res) => {
  const { jobId } = req.params;
  if (!mongoose.isValidObjectId(jobId)) return errorResponse(res, 400, "Invalid jobId.");
  const job = await ReportJob.findById(jobId).lean();
  if (!job) return errorResponse(res, 404, "Job not found.");
  return successResponse(res, 200, "Report job status.", { job });
});

// ── GET /api/reports/:jobId/download  ─────────────────────────────────────────
export const downloadReportJob = asyncHandler(async (req, res) => {
  const { jobId } = req.params;
  if (!mongoose.isValidObjectId(jobId)) return errorResponse(res, 400, "Invalid jobId.");
  const job = await ReportJob.findById(jobId).lean();
  if (!job) return errorResponse(res, 404, "Job not found.");
  if (job.status !== "completed") {
    return errorResponse(res, 409, `Report not ready (status: ${job.status}).`);
  }
  const filePath = reportFilePath(jobId);
  if (!fs.existsSync(filePath)) return errorResponse(res, 410, "Report file missing.");

  res.setHeader("Content-Type", "text/csv");
  res.setHeader("Content-Disposition", `attachment; filename="report-${jobId}.csv"`);
  fs.createReadStream(filePath).pipe(res);
});
