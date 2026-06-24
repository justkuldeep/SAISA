/**
 * AI Attendance Controller
 *
 * POST /api/ai-attendance/parse
 *   Body: { prompt, subject, classType, date, semester }
 *   → Calls Gemini, maps enrollment numbers back to student _ids,
 *     returns a ready-to-apply status map + preview for the faculty to confirm.
 *
 * POST /api/ai-attendance/save
 *   Body: { prompt, subject, classType, date, semester }
 *   → Parse + immediately save the session in one shot.
 */

import User       from "../models/User.js";
import Attendance from "../models/Attendance.js";
import Notification from "../models/Notification.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";
import { parseAttendanceWithGemini } from "../services/geminiService.js";

// ── Shared helpers ────────────────────────────────────────────────────────────

/** Fetch all active students for a given semester. */
async function fetchStudents(semester) {
  return User.find({ role: "student", isActive: true, semester: Number(semester) })
    .select("_id name enrollmentNumber")
    .sort({ enrollmentNumber: 1 })
    .lean();
}

/**
 * Map Gemini's enrollment-number lists back to student _id strings.
 * Returns { present:[], absent:[], late:[] } keyed by _id.
 */
function buildStatusMapFromGemini(students, geminiResult) {
  // Lookup by enrollment number (case-insensitive)
  const byEnroll = {};
  for (const s of students) {
    if (s.enrollmentNumber) {
      byEnroll[s.enrollmentNumber.toUpperCase()] = s._id.toString();
    }
  }

  const toIds = (list) =>
    (list || [])
      .map((e) => byEnroll[e.toUpperCase()])
      .filter(Boolean);

  const presentIds = new Set(toIds(geminiResult.present));
  const absentIds  = new Set(toIds(geminiResult.absent));
  const lateIds    = new Set(toIds(geminiResult.late));

  // For present_list / absent_list / late_list modes, fill in the rest
  const mode = geminiResult.mode;
  const statusMap = {};

  for (const s of students) {
    const id = s._id.toString();

    if (mode === "full_list") {
      if (presentIds.has(id))     statusMap[id] = "present";
      else if (absentIds.has(id)) statusMap[id] = "absent";
      else if (lateIds.has(id))   statusMap[id] = "late";
      else                        statusMap[id] = "absent"; // default unspecified
    } else if (mode === "present_list") {
      statusMap[id] = presentIds.has(id) ? "present" : "absent";
    } else if (mode === "absent_list") {
      statusMap[id] = absentIds.has(id) ? "absent" : "present";
    } else if (mode === "late_list") {
      statusMap[id] = lateIds.has(id) ? "late" : "present";
    } else {
      statusMap[id] = "present"; // fallback
    }
  }

  return statusMap;
}

// ── POST /api/ai-attendance/parse ─────────────────────────────────────────────
// Returns the parsed decision for faculty to preview — does NOT save.
export const parseAttendance = asyncHandler(async (req, res) => {
  const { prompt, semester } = req.body;

  if (!prompt?.trim()) return errorResponse(res, 400, "prompt is required.");
  if (!semester)        return errorResponse(res, 400, "semester is required.");

  const students = await fetchStudents(semester);
  if (students.length === 0) {
    return errorResponse(res, 404, `No students found for semester ${semester}.`);
  }

  // Call Gemini
  const geminiResult = await parseAttendanceWithGemini(students, prompt.trim());

  // Build the status map
  const statusMap = buildStatusMapFromGemini(students, geminiResult);

  // Build a human-readable preview list
  const preview = students.map((s) => ({
    studentId:        s._id,
    name:             s.name,
    enrollmentNumber: s.enrollmentNumber,
    status:           statusMap[s._id.toString()] ?? "present",
  }));

  const counts = { present: 0, absent: 0, late: 0 };
  for (const v of Object.values(statusMap)) counts[v]++;

  return successResponse(res, 200, "Attendance parsed by AI.", {
    mode:        geminiResult.mode,
    reasoning:   geminiResult.reasoning,
    unresolved:  geminiResult.unresolved || [],
    statusMap,   // { studentId → status }
    preview,     // array for UI display
    counts,
  });
});

// ── POST /api/ai-attendance/save ─────────────────────────────────────────────
// Parse + save in one shot (faculty can skip the preview step).
export const parseAndSave = asyncHandler(async (req, res) => {
  const { prompt, subject, classType = "theory", date, semester } = req.body;

  if (!prompt?.trim()) return errorResponse(res, 400, "prompt is required.");
  if (!subject?.trim()) return errorResponse(res, 400, "subject is required.");
  if (!date)            return errorResponse(res, 400, "date is required.");
  if (!semester)        return errorResponse(res, 400, "semester is required.");

  const students = await fetchStudents(semester);
  if (students.length === 0) {
    return errorResponse(res, 404, `No students found for semester ${semester}.`);
  }

  // Call Gemini
  const geminiResult = await parseAttendanceWithGemini(students, prompt.trim());
  const statusMap    = buildStatusMapFromGemini(students, geminiResult);

  // Persist — upsert logic (delete own records for the session, then insert)
  const attendanceDate = new Date(date);
  const dayStart = new Date(new Date(date).setHours(0, 0, 0, 0));
  const dayEnd   = new Date(new Date(date).setHours(23, 59, 59, 999));

  // Check if another faculty already marked this session
  const conflict = await Attendance.findOne({
    subject,
    classType,
    semester: Number(semester),
    type: "class",
    date: { $gte: dayStart, $lte: dayEnd },
    markedBy: { $ne: req.user._id },
  }).lean();

  if (conflict) {
    return errorResponse(res, 409, "Session already marked by another faculty.");
  }

  // Delete existing own records for this session
  await Attendance.deleteMany({
    subject, classType,
    semester: Number(semester),
    type: "class",
    date: { $gte: dayStart, $lte: dayEnd },
    markedBy: req.user._id,
  });

  // Insert new records
  const io           = req.app.get("io");
  const notifications = [];
  const saved         = [];

  for (const s of students) {
    const id     = s._id.toString();
    const status = statusMap[id] ?? "present";

    const att = new Attendance({
      student:   s._id,
      markedBy:  req.user._id,
      type:      "class",
      subject,
      classType,
      date:      attendanceDate,
      status,
      semester:  Number(semester),
    });
    await att.save();
    saved.push(att);

    if (status === "absent" || status === "late") {
      notifications.push({
        recipient: s._id,
        title:     status === "absent" ? "Absent Marked" : "Late Marked",
        message:   `You were marked ${status} in ${subject} (${classType}) on ${attendanceDate.toLocaleDateString()}.`,
        type:      "attendance",
        relatedId: att._id,
        relatedModel: "Attendance",
      });
    }

    if (io && (status === "absent" || status === "late")) {
      io.to(`student_${s._id}`).emit("attendance:new", {
        subject, classType, date: attendanceDate, status,
      });
    }
  }

  if (notifications.length > 0) {
    await Notification.insertMany(notifications);
  }

  if (io) {
    io.to("role_coordinator").emit("attendance:bulk_marked", {
      count: saved.length, subject, classType,
      date: attendanceDate, markedBy: req.user.name,
    });
  }

  const counts = { present: 0, absent: 0, late: 0 };
  for (const v of Object.values(statusMap)) counts[v]++;

  return successResponse(res, 201, "AI attendance saved.", {
    mode:       geminiResult.mode,
    reasoning:  geminiResult.reasoning,
    unresolved: geminiResult.unresolved || [],
    counts,
    total:      saved.length,
  });
});
