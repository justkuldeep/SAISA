/**
 * Public API Controller
 *
 * These endpoints are the "SAISA as a Service" offering.
 * Authenticated via X-API-Key header (not JWT).
 *
 * All responses follow the same schema:
 *   { success, message, data, meta: { plan, usageToday, limitPerDay } }
 */

import Attendance   from "../models/Attendance.js";
import User         from "../models/User.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";
import { parseAttendanceWithGemini } from "../services/geminiService.js";
import { PLANS } from "../models/ApiClient.js";

// ── Helper: attach usage meta to every response ───────────────────────────────

function withMeta(client, data) {
  const limits = PLANS[client.plan] || PLANS.demo;
  return {
    ...data,
    _meta: {
      plan:         client.plan,
      institution:  client.institutionName,
      usageToday:   client.usageToday,
      limitPerDay:  limits.requestsPerDay,
      remainingToday: Math.max(0, limits.requestsPerDay - client.usageToday),
    },
  };
}

// ── GET /api/public/students ──────────────────────────────────────────────────
// List students filtered by semester and/or branch.
export const publicGetStudents = asyncHandler(async (req, res) => {
  const { semester, branch, page = 1, limit = 50 } = req.query;

  const filter = { role: "student", isActive: true };
  if (semester) filter.semester = Number(semester);

  if (branch) {
    const BRANCH_ENROLL = {
      AIML: ["CL", "AL"], CS: ["CS"], DS: ["CD"], EC: ["EC"], IT: ["IT"],
    };
    const codes = BRANCH_ENROLL[branch.toUpperCase()];
    if (codes) {
      filter.enrollmentNumber = {
        $regex: codes.map((c) => `(${c})`).join("|"),
        $options: "i",
      };
    }
  }

  const skip  = (Number(page) - 1) * Number(limit);
  const [students, total] = await Promise.all([
    User.find(filter)
      .select("name enrollmentNumber department semester")
      .sort({ enrollmentNumber: 1 })
      .skip(skip)
      .limit(Number(limit))
      .lean(),
    User.countDocuments(filter),
  ]);

  return successResponse(res, 200, "Students fetched.", withMeta(req.apiClient, {
    students,
    pagination: { page: Number(page), limit: Number(limit), total },
  }));
});

// ── GET /api/public/attendance ────────────────────────────────────────────────
// Get attendance records. Filter by studentId, subject, date range.
export const publicGetAttendance = asyncHandler(async (req, res) => {
  const { studentId, subject, from, to, classType, semester, page = 1, limit = 100 } = req.query;

  const filter = { type: "class" };
  if (studentId)  filter.student   = studentId;
  if (subject)    filter.subject   = subject;
  if (classType)  filter.classType = classType;
  if (semester)   filter.semester  = Number(semester);
  if (from || to) {
    filter.date = {};
    if (from) filter.date.$gte = new Date(from);
    if (to)   filter.date.$lte = new Date(to);
  }

  const skip = (Number(page) - 1) * Number(limit);
  const [records, total] = await Promise.all([
    Attendance.find(filter)
      .populate("student", "name enrollmentNumber department semester")
      .select("student subject classType date status semester")
      .sort({ date: -1 })
      .skip(skip)
      .limit(Number(limit))
      .lean(),
    Attendance.countDocuments(filter),
  ]);

  return successResponse(res, 200, "Attendance fetched.", withMeta(req.apiClient, {
    records,
    pagination: { page: Number(page), limit: Number(limit), total },
  }));
});

// ── GET /api/public/attendance/summary ───────────────────────────────────────
// Per-student attendance summary. Useful for ERP dashboards.
export const publicGetAttendanceSummary = asyncHandler(async (req, res) => {
  const { semester, branch, subject } = req.query;

  if (!semester) {
    return errorResponse(res, 400, "semester is required.");
  }

  const studentFilter = { role: "student", isActive: true, semester: Number(semester) };
  if (branch) {
    const BRANCH_ENROLL = {
      AIML: ["CL", "AL"], CS: ["CS"], DS: ["CD"], EC: ["EC"], IT: ["IT"],
    };
    const codes = BRANCH_ENROLL[branch.toUpperCase()];
    if (codes) {
      studentFilter.enrollmentNumber = {
        $regex: codes.map((c) => `(${c})`).join("|"),
        $options: "i",
      };
    }
  }

  const students = await User.find(studentFilter)
    .select("_id name enrollmentNumber department")
    .lean();

  const studentIds = students.map((s) => s._id);

  const attFilter = {
    type: "class",
    student: { $in: studentIds },
    semester: Number(semester),
  };
  if (subject) attFilter.subject = subject;

  const stats = await Attendance.aggregate([
    { $match: attFilter },
    {
      $group: {
        _id:     "$student",
        total:   { $sum: 1 },
        present: { $sum: { $cond: [{ $in: ["$status", ["present", "late"]] }, 1, 0] } },
        absent:  { $sum: { $cond: [{ $eq: ["$status", "absent"] }, 1, 0] } },
        late:    { $sum: { $cond: [{ $eq: ["$status", "late"] }, 1, 0] } },
      },
    },
  ]);

  const statsMap = {};
  for (const s of stats) statsMap[s._id.toString()] = s;

  const summary = students.map((s) => {
    const st = statsMap[s._id.toString()] || { total: 0, present: 0, absent: 0, late: 0 };
    const pct = st.total > 0 ? Math.round((st.present / st.total) * 100) : 0;
    return {
      student:         { id: s._id, name: s.name, enrollmentNumber: s.enrollmentNumber },
      total:           st.total,
      present:         st.present,
      absent:          st.absent,
      late:            st.late,
      percentage:      pct,
      atRisk:          pct < 75 && st.total > 0,
    };
  }).sort((a, b) => a.percentage - b.percentage);

  const atRiskCount = summary.filter((s) => s.atRisk).length;

  return successResponse(res, 200, "Attendance summary fetched.", withMeta(req.apiClient, {
    summary,
    aggregate: {
      totalStudents: students.length,
      atRiskStudents: atRiskCount,
      semester: Number(semester),
      subject: subject || "all subjects",
    },
  }));
});

// ── POST /api/public/attendance/ai-mark ──────────────────────────────────────
// AI-powered attendance marking via natural language.
// The FLAGSHIP endpoint — what makes SAISA unique.
export const publicAiMarkAttendance = asyncHandler(async (req, res) => {
  const { prompt, semester, branch, subject, classType = "theory", date } = req.body;

  if (!prompt)   return errorResponse(res, 400, "prompt is required.");
  if (!semester) return errorResponse(res, 400, "semester is required.");
  if (!subject)  return errorResponse(res, 400, "subject is required.");

  // Fetch student roster
  const studentFilter = { role: "student", isActive: true, semester: Number(semester) };
  if (branch) {
    const BRANCH_ENROLL = {
      AIML: ["CL", "AL"], CS: ["CS"], DS: ["CD"], EC: ["EC"], IT: ["IT"],
    };
    const codes = BRANCH_ENROLL[branch?.toUpperCase()];
    if (codes) {
      studentFilter.enrollmentNumber = {
        $regex: codes.map((c) => `(${c})`).join("|"),
        $options: "i",
      };
    }
  }

  const students = await User.find(studentFilter)
    .select("_id name enrollmentNumber")
    .sort({ enrollmentNumber: 1 })
    .lean();

  if (students.length === 0) {
    return errorResponse(res, 404, "No students found for given semester/branch.");
  }

  // Call Gemini AI
  const geminiResult = await parseAttendanceWithGemini(students, prompt);

  // Map enrollment numbers back to student IDs
  const byEnroll = {};
  for (const s of students) {
    if (s.enrollmentNumber) byEnroll[s.enrollmentNumber.toUpperCase()] = s._id.toString();
  }

  const toIds = (list) =>
    (list || []).map((e) => byEnroll[e.toUpperCase()]).filter(Boolean);

  const presentIds = new Set(toIds(geminiResult.present));
  const absentIds  = new Set(toIds(geminiResult.absent));
  const lateIds    = new Set(toIds(geminiResult.late));
  const mode       = geminiResult.mode;

  const statusMap = {};
  for (const s of students) {
    const id = s._id.toString();
    if (mode === "present_list") {
      statusMap[id] = presentIds.has(id) ? "present" : "absent";
    } else if (mode === "absent_list") {
      statusMap[id] = absentIds.has(id) ? "absent" : "present";
    } else if (mode === "late_list") {
      statusMap[id] = lateIds.has(id) ? "late" : "present";
    } else {
      if (presentIds.has(id))      statusMap[id] = "present";
      else if (absentIds.has(id))  statusMap[id] = "absent";
      else if (lateIds.has(id))    statusMap[id] = "late";
      else                         statusMap[id] = "absent";
    }
  }

  // Build preview (don't save — external clients save on their own system)
  const preview = students.map((s) => ({
    studentId:        s._id,
    name:             s.name,
    enrollmentNumber: s.enrollmentNumber,
    status:           statusMap[s._id.toString()] || "present",
  }));

  const counts = { present: 0, absent: 0, late: 0 };
  Object.values(statusMap).forEach((v) => counts[v]++);

  return successResponse(res, 200, "AI attendance parsed successfully.", withMeta(req.apiClient, {
    aiResult: {
      mode:        geminiResult.mode,
      reasoning:   geminiResult.reasoning,
      unresolved:  geminiResult.unresolved || [],
    },
    attendance: preview,
    counts,
    subject,
    classType,
    date:   date || new Date().toISOString().split("T")[0],
    semester: Number(semester),
    branch: branch || null,
  }));
});

// ── GET /api/public/usage ─────────────────────────────────────────────────────
// Usage stats for the calling client's own API key.
export const publicGetUsage = asyncHandler(async (req, res) => {
  const client = req.apiClient;
  const limits = PLANS[client.plan] || PLANS.demo;

  return successResponse(res, 200, "Usage stats.", {
    institution:    client.institutionName,
    plan:           client.plan,
    keyPrefix:      client.keyPrefix,
    usageToday:     client.usageToday,
    usageTotal:     client.usageTotal,
    limitPerDay:    limits.requestsPerDay,
    limitPerMinute: limits.requestsPerMin,
    remainingToday: Math.max(0, limits.requestsPerDay - client.usageToday),
    resetAt:        client.usageResetAt,
    lastUsedAt:     client.lastUsedAt,
    isActive:       client.isActive,
    memberSince:    client.createdAt,
  });
});
