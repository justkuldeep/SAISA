import Attendance from "../models/Attendance.js";
import EventAttendance from "../models/EventAttendance.js";
import VerificationRequest from "../models/VerificationRequest.js";
import User from "../models/User.js";
import Notification from "../models/Notification.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";

export const getDashboardSummary = asyncHandler(async (req, res) => {
  const studentId = req.user._id;

  // Aggregate theory, practical, overall class attendance
  const classStats = await Attendance.aggregate([
    { $match: { student: studentId, type: "class" } },
    {
      $group: {
        _id: "$classType",
        total: { $sum: 1 },
        present: {
          $sum: { $cond: [{ $in: ["$status", ["present", "late"]] }, 1, 0] },
        },
      },
    },
  ]);

  const byType = { theory: { total: 0, present: 0 }, practical: { total: 0, present: 0 } };
  classStats.forEach((s) => {
    const key = s._id || "theory";
    byType[key] = { total: s.total, present: s.present };
  });

  const theoryPct =
    byType.theory.total > 0
      ? Math.round((byType.theory.present / byType.theory.total) * 100)
      : 0;
  const practicalPct =
    byType.practical.total > 0
      ? Math.round((byType.practical.present / byType.practical.total) * 100)
      : 0;

  const allTotal = byType.theory.total + byType.practical.total;
  const allPresent = byType.theory.present + byType.practical.present;
  const overallClassPct = allTotal > 0 ? Math.round((allPresent / allTotal) * 100) : 0;

  // Activity attendance from EventAttendance collection
  const activityStats = await EventAttendance.aggregate([
    { $match: { student: studentId } },
    {
      $group: {
        _id: null,
        total: { $sum: 1 },
        present: { $sum: { $cond: [{ $eq: ["$status", "present"] }, 1, 0] } },
      },
    },
  ]);
  const actTotal = activityStats[0]?.total || 0;
  const actPresent = activityStats[0]?.present || 0;
  const activityPct = actTotal > 0 ? Math.round((actPresent / actTotal) * 100) : 0;

  // Overall = class + activity combined
  const grandTotal = allTotal + actTotal;
  const grandPresent = allPresent + actPresent;
  const overallPct = grandTotal > 0 ? Math.round((grandPresent / grandTotal) * 100) : 0;

  return successResponse(res, 200, "Dashboard summary fetched.", {
    theory: { total: byType.theory.total, present: byType.theory.present, percentage: theoryPct },
    practical: { total: byType.practical.total, present: byType.practical.present, percentage: practicalPct },
    activity: { total: actTotal, present: actPresent, percentage: activityPct },
    overall: { total: grandTotal, present: grandPresent, percentage: overallPct },
    classOverall: { total: allTotal, present: allPresent, percentage: overallClassPct },
  });
});

export const markAttendance = asyncHandler(async (req, res) => {
  const { studentId, type, subject, date, status, eventId, semester, remarks } = req.body;

  const student = await User.findOne({ _id: studentId, role: "student" });
  if (!student) {
    return errorResponse(res, 404, "Student not found.");
  }

  const attendanceDate = date ? new Date(date) : new Date();

  if (type === "class") {
    const existing = await Attendance.findOne({
      student: studentId,
      type: "class",
      subject,
      date: {
        $gte: new Date(attendanceDate.setHours(0, 0, 0, 0)),
        $lte: new Date(attendanceDate.setHours(23, 59, 59, 999)),
      },
    });
    if (existing) {
      return errorResponse(res, 400, "Attendance already marked for this student today.");
    }
  }

  const attendance = await Attendance.create({
    student: studentId,
    markedBy: req.user._id,
    type,
    subject,
    date: date || new Date(),
    status: status || "present",
    event: eventId || null,
    semester: semester || student.semester,
    remarks: remarks || "",
  });

  await Notification.create({
    recipient: studentId,
    title: "Attendance Marked",
    message: `Your ${type} attendance for ${subject || "event"} on ${new Date(attendance.date).toLocaleDateString()} has been marked as ${status || "present"}.`,
    type: "attendance",
    relatedId: attendance._id,
    relatedModel: "Attendance",
  });

  const io = req.app.get("io");
  if (io) {
    io.to(`student_${studentId}`).emit("attendance:new", {
      attendance,
      message: "New attendance record added.",
    });
  }

  return successResponse(res, 201, "Attendance marked successfully.", { attendance });
});

export const bulkMarkAttendance = asyncHandler(async (req, res) => {
  const { records, type, subject, date, semester } = req.body;

  if (!Array.isArray(records) || records.length === 0) {
    return errorResponse(res, 400, "Records array is required.");
  }

  const attendanceDate = date ? new Date(date) : new Date();
  const created = [];

  for (const record of records) {
    const { studentId, status } = record;

    const student = await User.findOne({ _id: studentId, role: "student" });
    if (!student) continue;

    const att = await Attendance.create({
      student: studentId,
      markedBy: req.user._id,
      type,
      subject,
      date: attendanceDate,
      status: status || "present",
      semester: semester || student.semester,
    });

    created.push(att);

    await Notification.create({
      recipient: studentId,
      title: "Attendance Marked",
      message: `Your attendance for ${subject} has been marked as ${status || "present"}.`,
      type: "attendance",
      relatedId: att._id,
      relatedModel: "Attendance",
    });
  }

  const io = req.app.get("io");
  if (io) {
    io.to("role_coordinator").emit("attendance:bulk_marked", {
      count: created.length,
      subject,
      date: attendanceDate,
    });
  }

  return successResponse(res, 201, `${created.length} attendance records marked.`, { created });
});

export const getMyAttendance = asyncHandler(async (req, res) => {
  const { type, from, to, page = 1, limit = 20 } = req.query;

  const filter = { student: req.user._id };
  if (type) filter.type = type;
  if (from || to) {
    filter.date = {};
    if (from) filter.date.$gte = new Date(from);
    if (to) filter.date.$lte = new Date(to);
  }

  const skip = (Number(page) - 1) * Number(limit);

  const [records, total] = await Promise.all([
    Attendance.find(filter)
      .sort({ date: -1 })
      .skip(skip)
      .limit(Number(limit))
      .populate("event", "title date")
      .lean(),
    Attendance.countDocuments(filter),
  ]);

  const stats = await Attendance.aggregate([
    { $match: { student: req.user._id } },
    {
      $group: {
        _id: "$status",
        count: { $sum: 1 },
      },
    },
  ]);

  const summary = { present: 0, absent: 0, late: 0, total };
  stats.forEach((s) => (summary[s._id] = s.count));
  summary.percentage =
    total > 0 ? Math.round((summary.present / total) * 100) : 0;

  return successResponse(res, 200, "Attendance fetched.", {
    records,
    summary,
    pagination: { page: Number(page), limit: Number(limit), total },
  });
});

export const getStudentAttendance = asyncHandler(async (req, res) => {
  const { studentId } = req.params;
  const { type, from, to } = req.query;

  const student = await User.findOne({ _id: studentId, role: "student" }).lean();
  if (!student) return errorResponse(res, 404, "Student not found.");

  const filter = { student: studentId };
  if (type) filter.type = type;
  if (from || to) {
    filter.date = {};
    if (from) filter.date.$gte = new Date(from);
    if (to) filter.date.$lte = new Date(to);
  }

  const records = await Attendance.find(filter)
    .sort({ date: -1 })
    .populate("event", "title date")
    .lean();

  const total = records.length;
  const present = records.filter((r) => r.status === "present").length;
  const absent = records.filter((r) => r.status === "absent").length;
  const late = records.filter((r) => r.status === "late").length;

  return successResponse(res, 200, "Student attendance fetched.", {
    student: { name: student.name, email: student.email, enrollmentNumber: student.enrollmentNumber },
    records,
    summary: {
      total,
      present,
      absent,
      late,
      percentage: total > 0 ? Math.round((present / total) * 100) : 0,
    },
  });
});

export const verifyBatch = asyncHandler(async (req, res) => {
  const { attendanceIds } = req.body;

  if (!Array.isArray(attendanceIds) || attendanceIds.length === 0) {
    return errorResponse(res, 400, "attendanceIds array is required.");
  }

  const result = await Attendance.updateMany(
    { _id: { $in: attendanceIds } },
    { $set: { verified: true, verifiedBy: req.user._id, verifiedAt: new Date() } }
  );

  const io = req.app.get("io");
  if (io) {
    io.to("role_coordinator").emit("attendance:verified", {
      count: result.modifiedCount,
    });
  }

  return successResponse(res, 200, `${result.modifiedCount} records verified.`, {
    modifiedCount: result.modifiedCount,
  });
});

export const exportReport = asyncHandler(async (req, res) => {
  const { subject, from, to, semester } = req.query;

  const filter = { type: "class", markedBy: req.user._id };
  if (subject) filter.subject = subject;
  if (semester) filter.semester = Number(semester);
  if (from || to) {
    filter.date = {};
    if (from) filter.date.$gte = new Date(from);
    if (to) filter.date.$lte = new Date(new Date(to).setHours(23, 59, 59, 999));
  }

  const records = await Attendance.find(filter)
    .populate("student", "name email enrollmentNumber")
    .populate("verifiedBy", "name")
    .sort({ date: -1 })
    .lean();

  // Build CSV
  const header = "Name,Enrollment,Subject,Date,Status,Verified,Remarks";
  const rows = records.map((r) => {
    const name = r.student?.name || "";
    const enroll = r.student?.enrollmentNumber || "";
    const date = new Date(r.date).toLocaleDateString();
    const verified = r.verified ? "Yes" : "No";
    return `"${name}","${enroll}","${r.subject || ""}","${date}","${r.status}","${verified}","${r.remarks || ""}"`;
  });

  const csv = [header, ...rows].join("\n");

  res.setHeader("Content-Type", "text/csv");
  res.setHeader(
    "Content-Disposition",
    `attachment; filename="attendance-${subject || "all"}-${Date.now()}.csv"`
  );
  res.send(csv);
});

export const getClassAttendanceSummary = asyncHandler(async (req, res) => {
  const { date, subject, semester } = req.query;

  const filter = { type: "class", markedBy: req.user._id };
  if (subject) filter.subject = subject;
  if (semester) filter.semester = Number(semester);
  if (date) {
    const d = new Date(date);
    filter.date = {
      $gte: new Date(d.setHours(0, 0, 0, 0)),
      $lte: new Date(d.setHours(23, 59, 59, 999)),
    };
  }

  const records = await Attendance.find(filter)
    .populate("student", "name email enrollmentNumber")
    .sort({ date: -1 })
    .lean();

  return successResponse(res, 200, "Class attendance summary fetched.", { records });
});

// ─── GET /attendance/my/subjects ─────────────────────────────────────────────
// Returns a subject-wise hierarchy for the logged-in student:
// {
//   semester: 6,
//   theory: [
//     { subject, total, present, absent, late, percentage, records[] }
//   ],
//   practical: [
//     { subject, total, present, absent, late, percentage, records[] }
//   ],
//   overallTheory:    { total, present, percentage },
//   overallPractical: { total, present, percentage },
//   overall:          { total, present, percentage }
// }
export const getMySubjectAttendance = asyncHandler(async (req, res) => {
  const studentId = req.user._id;

  // Fetch ALL class attendance records for this student, sorted newest first
  const records = await Attendance.find({ student: studentId, type: "class" })
    .sort({ date: -1 })
    .lean();

  // Fetch this student's class verification requests so each record (and any
  // absent day) can show whether an attendance request is pending / resolved.
  const classRequests = await VerificationRequest.find({
    student: studentId,
    kind: "class",
  })
    .select("subject classType attendanceDate status")
    .sort({ createdAt: -1 })
    .lean();

  const reqKey = (subject, classType, date) =>
    `${subject || "Unknown"}__${classType || "theory"}__${new Date(date)
      .toISOString()
      .slice(0, 10)}`;

  const requestMap = {};
  for (const r of classRequests) {
    if (!r.attendanceDate) continue;
    // Newest first wins (find returns default order; keep first non-set only).
    const key = reqKey(r.subject, r.classType, r.attendanceDate);
    if (!requestMap[key]) requestMap[key] = r.status;
  }

  // Group by subject + classType
  const subjectMap = {};

  for (const rec of records) {
    const key = `${rec.subject || "Unknown"}__${rec.classType || "theory"}`;
    if (!subjectMap[key]) {
      subjectMap[key] = {
        subject:   rec.subject || "Unknown",
        classType: rec.classType || "theory",
        total:     0,
        present:   0,
        absent:    0,
        late:      0,
        records:   [],
      };
    }
    const entry = subjectMap[key];
    entry.total++;
    if (rec.status === "present") entry.present++;
    else if (rec.status === "absent") entry.absent++;
    else if (rec.status === "late")   entry.late++;

    // Include last 30 records per subject for the detail view
    if (entry.records.length < 30) {
      entry.records.push({
        _id:      rec._id,
        date:     rec.date,
        status:   rec.status,
        verified: rec.verified,
        remarks:  rec.remarks,
        verificationStatus:
          requestMap[reqKey(rec.subject, rec.classType, rec.date)] || null,
      });
    }
  }

  // Compute percentage and split into theory / practical
  const theory    = [];
  const practical = [];

  for (const entry of Object.values(subjectMap)) {
    entry.percentage = entry.total > 0
      ? Math.round(((entry.present + entry.late) / entry.total) * 100)
      : 0;

    if (entry.classType === "practical") {
      practical.push(entry);
    } else {
      theory.push(entry);
    }
  }

  // Sort alphabetically within each group
  theory.sort((a, b) => a.subject.localeCompare(b.subject));
  practical.sort((a, b) => a.subject.localeCompare(b.subject));

  // Overall stats
  const calcOverall = (arr) => {
    const total   = arr.reduce((s, e) => s + e.total,   0);
    const present = arr.reduce((s, e) => s + e.present + e.late, 0);
    return {
      total,
      present,
      percentage: total > 0 ? Math.round((present / total) * 100) : 0,
    };
  };

  const overallTheory    = calcOverall(theory);
  const overallPractical = calcOverall(practical);
  const allTotal   = overallTheory.total   + overallPractical.total;
  const allPresent = overallTheory.present + overallPractical.present;

  return successResponse(res, 200, "Subject-wise attendance fetched.", {
    semester:         req.user.semester ?? null,
    theory,
    practical,
    overallTheory,
    overallPractical,
    overall: {
      total:      allTotal,
      present:    allPresent,
      percentage: allTotal > 0 ? Math.round((allPresent / allTotal) * 100) : 0,
    },
  });
});
