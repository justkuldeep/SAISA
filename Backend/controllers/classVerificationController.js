/**
 * Class Attendance Issue Solver
 *
 * Mirrors the activity/event verification flow (eventAttendanceController.js)
 * but for daily class (lecture) attendance.
 *
 * Flow:
 *   1. Student raises a request for a specific subject + classType + date with a
 *      reason — no need to physically meet the faculty.
 *   2. The faculty who teaches that subject (FacultySubject mapping) is notified
 *      and sees the request in their inbox.
 *   3. On approval, an Attendance record (type "class", status "present",
 *      verified) is created/updated for that student & date.
 *
 * Routes (mounted under /api/attendance):
 *   POST /class-verify-request                      (student)
 *   GET  /class-verification-requests               (eventfaculty)
 *   PUT  /class-verification-requests/:id/approve   (eventfaculty)
 *   PUT  /class-verification-requests/:id/reject    (eventfaculty)
 */

import Attendance from "../models/Attendance.js";
import VerificationRequest from "../models/VerificationRequest.js";
import FacultySubject from "../models/FacultySubject.js";
import User from "../models/User.js";
import Notification from "../models/Notification.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";

// ── Branch detection from enrollment number (matches lectureController) ────────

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

function dayRange(date) {
  const d = new Date(date);
  return {
    start: new Date(new Date(d).setHours(0, 0, 0, 0)),
    end: new Date(new Date(d).setHours(23, 59, 59, 999)),
  };
}

// ── Student: submit a class attendance verification request ───────────────────

export const submitClassVerificationRequest = asyncHandler(async (req, res) => {
  const { subject, classType = "theory", date, reason } = req.body;
  const student = req.user;

  if (!subject || !date) {
    return errorResponse(res, 400, "subject and date are required.");
  }

  const attendanceDate = new Date(date);
  if (Number.isNaN(attendanceDate.getTime())) {
    return errorResponse(res, 400, "Invalid date.");
  }
  if (attendanceDate > new Date()) {
    return errorResponse(res, 400, "Cannot request attendance for a future date.");
  }

  const semester = student.semester;
  const branch = getBranchFromEnrollment(student.enrollmentNumber);
  const { start, end } = dayRange(attendanceDate);

  // Block if attendance is already present/late for that class on that day.
  const existingAtt = await Attendance.findOne({
    student: student._id,
    type: "class",
    subject,
    classType,
    date: { $gte: start, $lte: end },
    status: { $in: ["present", "late"] },
  }).lean();
  if (existingAtt) {
    return errorResponse(res, 400, "Attendance is already marked present for this class.");
  }

  // Block duplicate pending/approved requests for the same class & day.
  const existingReq = await VerificationRequest.findOne({
    student: student._id,
    kind: "class",
    subject,
    classType,
    attendanceDate: { $gte: start, $lte: end },
    status: { $in: ["pending", "approved"] },
  }).lean();
  if (existingReq) {
    return errorResponse(
      res,
      400,
      existingReq.status === "approved"
        ? "Attendance has already been approved for this class."
        : "A request is already pending for this class."
    );
  }

  const request = await VerificationRequest.create({
    student: student._id,
    kind: "class",
    subject,
    classType,
    semester,
    branch: branch || "",
    attendanceDate,
    day: 1,
    reason: reason || "",
    status: "pending",
  });

  // Notify the faculty/faculties who teach this subject.
  const facultyQuery = { subject, classType, isActive: true };
  if (semester) facultyQuery.semester = Number(semester);
  if (branch) facultyQuery.branch = branch;

  const assignments = await FacultySubject.find(facultyQuery)
    .select("faculty")
    .lean();

  const io = req.app.get("io");
  const facultyIds = [...new Set(assignments.map((a) => a.faculty.toString()))];

  for (const fid of facultyIds) {
    await Notification.create({
      recipient: fid,
      title: "Class Attendance Request",
      message: `${student.name} requested attendance for ${subject} (${classType}) on ${attendanceDate.toLocaleDateString()}.`,
      type: "alert",
      relatedId: request._id,
      relatedModel: "VerificationRequest",
    });

    if (io) {
      io.to(`faculty_${fid}`).emit("classverification:new", {
        requestId: request._id,
        subject,
        classType,
      });
    }
  }

  return successResponse(res, 201, "Attendance request submitted.", { request });
});

// ── Faculty: list class verification requests for own subjects ─────────────────

export const getClassVerificationRequests = asyncHandler(async (req, res) => {
  const { status = "pending" } = req.query;
  const facultyId = req.user._id;

  const assignments = await FacultySubject.find({
    faculty: facultyId,
    isActive: true,
  }).lean();

  if (assignments.length === 0) {
    return successResponse(res, 200, "Class verification requests fetched.", {
      requests: [],
    });
  }

  // Build the set of class combinations this faculty teaches.
  const comboSet = new Set(
    assignments.map((a) => `${a.subject}__${a.classType}__${a.semester}__${a.branch}`)
  );
  const subjects = [...new Set(assignments.map((a) => a.subject))];
  const semesters = [...new Set(assignments.map((a) => a.semester))];

  const filter = {
    kind: "class",
    subject: { $in: subjects },
    semester: { $in: semesters },
  };
  if (status !== "all") filter.status = status;

  const all = await VerificationRequest.find(filter)
    .populate("student", "name email enrollmentNumber")
    .populate("reviewedBy", "name")
    .sort({ createdAt: -1 })
    .lean();

  // Keep only requests for combinations this faculty actually teaches.
  const requests = all.filter((r) =>
    comboSet.has(`${r.subject}__${r.classType}__${r.semester}__${r.branch}`)
  );

  return successResponse(res, 200, "Class verification requests fetched.", {
    requests,
  });
});

// ── Shared ownership check ────────────────────────────────────────────────────

async function facultyTeachesRequest(facultyId, request) {
  return FacultySubject.exists({
    faculty: facultyId,
    subject: request.subject,
    classType: request.classType,
    semester: request.semester,
    branch: request.branch,
    isActive: true,
  });
}

// ── Faculty: approve a class verification request ──────────────────────────────

export const approveClassVerificationRequest = asyncHandler(async (req, res) => {
  const { id } = req.params;
  const { facultyNote = "" } = req.body;
  const facultyId = req.user._id;

  const request = await VerificationRequest.findById(id).populate(
    "student",
    "name email enrollmentNumber semester _id"
  );
  if (!request || request.kind !== "class") {
    return errorResponse(res, 404, "Request not found.");
  }
  if (request.status !== "pending") {
    return errorResponse(res, 400, "Request has already been reviewed.");
  }
  if (!(await facultyTeachesRequest(facultyId, request))) {
    return errorResponse(res, 403, "Not authorized for this subject.");
  }

  const { start, end } = dayRange(request.attendanceDate);

  // Upsert an attendance record for that class/day as present + verified.
  let attendance = await Attendance.findOne({
    student: request.student._id,
    type: "class",
    subject: request.subject,
    classType: request.classType,
    date: { $gte: start, $lte: end },
  });

  if (attendance) {
    attendance.status = "present";
    attendance.markedBy = facultyId;
    attendance.verified = true;
    attendance.verifiedBy = facultyId;
    attendance.verifiedAt = new Date();
    attendance.remarks = "Approved via attendance request";
    await attendance.save();
  } else {
    attendance = await Attendance.create({
      student: request.student._id,
      markedBy: facultyId,
      type: "class",
      subject: request.subject,
      classType: request.classType,
      date: request.attendanceDate,
      status: "present",
      semester: request.semester ?? request.student.semester,
      remarks: "Approved via attendance request",
      verified: true,
      verifiedBy: facultyId,
      verifiedAt: new Date(),
    });
  }

  request.status = "approved";
  request.reviewedBy = facultyId;
  request.reviewedAt = new Date();
  request.facultyNote = facultyNote;
  await request.save();

  await Notification.create({
    recipient: request.student._id,
    title: "Attendance Approved",
    message: `Your attendance for ${request.subject} (${request.classType}) on ${new Date(
      request.attendanceDate
    ).toLocaleDateString()} has been approved.`,
    type: "attendance",
    relatedId: request._id,
    relatedModel: "VerificationRequest",
  });

  const io = req.app.get("io");
  if (io) {
    io.to(`student_${request.student._id}`).emit("classverification:resolved", {
      requestId: request._id,
      status: "approved",
      subject: request.subject,
    });
    io.to(`student_${request.student._id}`).emit("attendance:new", {
      subject: request.subject,
      classType: request.classType,
      status: "present",
    });
  }

  return successResponse(res, 200, "Request approved and attendance updated.", {
    request,
    attendance,
  });
});

// ── Faculty: reject a class verification request ───────────────────────────────

export const rejectClassVerificationRequest = asyncHandler(async (req, res) => {
  const { id } = req.params;
  const { facultyNote = "" } = req.body;
  const facultyId = req.user._id;

  const request = await VerificationRequest.findById(id).populate(
    "student",
    "name _id"
  );
  if (!request || request.kind !== "class") {
    return errorResponse(res, 404, "Request not found.");
  }
  if (request.status !== "pending") {
    return errorResponse(res, 400, "Request has already been reviewed.");
  }
  if (!(await facultyTeachesRequest(facultyId, request))) {
    return errorResponse(res, 403, "Not authorized for this subject.");
  }

  request.status = "rejected";
  request.reviewedBy = facultyId;
  request.reviewedAt = new Date();
  request.facultyNote = facultyNote;
  await request.save();

  await Notification.create({
    recipient: request.student._id,
    title: "Attendance Request Rejected",
    message: `Your attendance request for ${request.subject} (${request.classType}) on ${new Date(
      request.attendanceDate
    ).toLocaleDateString()} was rejected.${facultyNote ? ` Note: ${facultyNote}` : ""}`,
    type: "alert",
    relatedId: request._id,
    relatedModel: "VerificationRequest",
  });

  const io = req.app.get("io");
  if (io) {
    io.to(`student_${request.student._id}`).emit("classverification:resolved", {
      requestId: request._id,
      status: "rejected",
      subject: request.subject,
      note: facultyNote,
    });
  }

  return successResponse(res, 200, "Request rejected.", { request });
});
