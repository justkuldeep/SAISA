/**
 * correctionController — Feature 1: Attendance Issue Solver.
 *
 * A student raises a CorrectionRequest for a daily-class slot or an event day.
 * `assignedTo` is resolved AT CREATION from the student's group coordinator so
 * the reviewer inbox is a single indexed query.
 *
 * On approval the controller APPENDS an attendance row (DailyAttendance with
 * source:"correction", or EventAttendance with source:"verification_approved")
 * — never overwriting history — and bumps the AttendanceSummary via
 * summaryService. Every approve/reject is guarded by canReviewRequest and
 * written to the ActivityLog.
 */

import mongoose from "mongoose";
import CorrectionRequest from "../models/CorrectionRequest.js";
import DailyAttendance from "../models/DailyAttendance.js";
import EventAttendance from "../models/EventAttendance.js";
import Session from "../models/Session.js";
import Subject from "../models/Subject.js";
import StudentGroup from "../models/StudentGroup.js";
import User from "../models/User.js";
import Notification from "../models/Notification.js";
import ActivityLog from "../models/ActivityLog.js";

import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";
import { resolveTerm } from "../utils/term.js";
import { bumpDaily, bumpActivity } from "../services/summaryService.js";
import {
  canReviewRequest,
  resolveGroupCoordinator,
} from "../services/rbacService.js";

const notify = async (req, recipient, title, message, relatedId) => {
  const notif = await Notification.create({
    recipient,
    title,
    message,
    type: "attendance",
    relatedId,
    relatedModel: "CorrectionRequest",
  });
  const io = req.app?.get?.("io");
  if (io) io.to(`student_${recipient}`).emit("notification:new", { notification: notif });
  return notif;
};

const audit = (req, action, targetId, metadata = {}) =>
  ActivityLog.create({
    performedBy: req.user._id,
    action,
    targetType: "CorrectionRequest",
    targetId,
    metadata,
    ipAddress: req.ip || "",
  });

// ── POST /api/corrections  (student) ──────────────────────────────────────────
export const createCorrection = asyncHandler(async (req, res) => {
  const studentId = req.user._id;
  const {
    requestType,
    subjectId,
    component,
    sessionId,
    attendanceDate,
    eventId,
    day,
    reason = "",
  } = req.body;

  if (!["daily", "event"].includes(requestType)) {
    return errorResponse(res, 400, "requestType must be 'daily' or 'event'.");
  }

  if (requestType === "daily") {
    if (!subjectId || !component) {
      return errorResponse(res, 400, "daily request requires subjectId and component.");
    }
    if (!sessionId && !attendanceDate) {
      return errorResponse(res, 400, "daily request requires sessionId or attendanceDate.");
    }
  } else if (!eventId) {
    return errorResponse(res, 400, "event request requires eventId.");
  }

  // Duplicate guard — one open/resolved request per identical slot.
  const dupQuery =
    requestType === "daily"
      ? {
          studentId,
          requestType,
          subjectId,
          component,
          ...(sessionId ? { sessionId } : { attendanceDate }),
        }
      : { studentId, requestType, eventId, day: day ?? null };
  const existing = await CorrectionRequest.findOne(dupQuery).lean();
  if (existing) {
    return errorResponse(
      res,
      409,
      `A ${existing.status} request already exists for this slot.`
    );
  }

  const assignedTo = await resolveGroupCoordinator(studentId);

  const doc = await CorrectionRequest.create({
    studentId,
    requestType,
    subjectId: requestType === "daily" ? subjectId : null,
    component: requestType === "daily" ? component : null,
    sessionId: sessionId || null,
    attendanceDate: attendanceDate || null,
    eventId: requestType === "event" ? eventId : null,
    day: requestType === "event" ? day ?? null : null,
    reason,
    status: "pending",
    assignedTo,
  });

  if (assignedTo) {
    await notify(
      req,
      assignedTo,
      "New Attendance Correction Request",
      `${req.user.name} raised a ${requestType} attendance correction.`,
      doc._id
    );
  }
  await audit(req, "correction.create", doc._id, { requestType });

  return successResponse(res, 201, "Correction request submitted.", {
    request: doc,
    assignedTo,
  });
});

// ── GET /api/corrections/inbox  (faculty / coordinator) ───────────────────────
export const getInbox = asyncHandler(async (req, res) => {
  const status = req.query.status || "pending";
  const filter = { assignedTo: req.user._id };
  if (status !== "all") filter.status = status;

  const requests = await CorrectionRequest.find(filter)
    .populate("studentId", "name enrollmentNumber")
    .populate("subjectId", "name code")
    .sort({ createdAt: -1 })
    .lean();

  return successResponse(res, 200, "Inbox fetched.", {
    count: requests.length,
    requests,
  });
});

// ── GET /api/corrections/mine  (student) ──────────────────────────────────────
export const getMyCorrections = asyncHandler(async (req, res) => {
  const requests = await CorrectionRequest.find({ studentId: req.user._id })
    .populate("subjectId", "name code")
    .sort({ createdAt: -1 })
    .lean();
  return successResponse(res, 200, "Your requests.", { count: requests.length, requests });
});

// ── shared: load + authorize a reviewable request ─────────────────────────────
async function loadReviewable(req, res) {
  const { id } = req.params;
  if (!mongoose.isValidObjectId(id)) {
    errorResponse(res, 400, "Invalid request id.");
    return null;
  }
  const request = await CorrectionRequest.findById(id);
  if (!request) {
    errorResponse(res, 404, "Request not found.");
    return null;
  }
  if (request.status !== "pending") {
    errorResponse(res, 409, `Request already ${request.status}.`);
    return null;
  }
  let subjectName = null;
  if (request.subjectId) {
    const s = await Subject.findById(request.subjectId).select("name").lean();
    subjectName = s?.name || null;
  }
  const allowed = await canReviewRequest(req.user, request, { subjectName });
  if (!allowed) {
    errorResponse(res, 403, "You are not authorized to review this request.");
    return null;
  }
  return request;
}

// ── PATCH /api/corrections/:id/approve ────────────────────────────────────────
export const approveCorrection = asyncHandler(async (req, res) => {
  const request = await loadReviewable(req, res);
  if (!request) return;

  const term = resolveTerm(req.body.term);
  let attendanceRowId = null;

  if (request.requestType === "daily") {
    // Resolve section from the student's group.
    const student = await User.findById(request.studentId)
      .select("student.groupId")
      .lean();
    const groupId = student?.student?.groupId || null;
    const group = groupId
      ? await StudentGroup.findById(groupId).select("sectionId").lean()
      : null;
    const sectionId = group?.sectionId || null;
    const date = request.attendanceDate || new Date();

    // Use the referenced session, or materialize one for this corrected lecture.
    let sessionId = request.sessionId;
    if (!sessionId) {
      if (!sectionId) {
        return errorResponse(res, 422, "Cannot resolve section for this student.");
      }
      const session = await Session.create({
        subjectId: request.subjectId,
        component: request.component,
        sectionId,
        facultyId: req.user._id,
        date,
        status: "held",
      });
      sessionId = session._id;
    }

    // Append-only: never overwrite. Block a second correction row.
    try {
      const row = await DailyAttendance.create({
        sessionId,
        studentId: request.studentId,
        subjectId: request.subjectId,
        component: request.component,
        sectionId,
        status: "present",
        date,
        markedBy: req.user._id,
        source: "correction",
        correctionRequestId: request._id,
      });
      attendanceRowId = row._id;
    } catch (e) {
      if (e.code === 11000) {
        return errorResponse(res, 409, "Attendance already recorded for this session.");
      }
      throw e;
    }

    await bumpDaily({
      studentId: request.studentId,
      subjectId: request.subjectId,
      component: request.component,
      present: true,
      term,
      groupId,
      sectionId,
    });
  } else {
    // event correction
    const day = request.day ?? 1;
    try {
      const row = await EventAttendance.findOneAndUpdate(
        { student: request.studentId, event: request.eventId, day },
        {
          $set: {
            status: "present",
            markedBy: req.user._id,
            source: "verification_approved",
            verificationRequest: request._id,
          },
        },
        { upsert: true, new: true, setDefaultsOnInsert: true }
      );
      attendanceRowId = row._id;
    } catch (e) {
      if (e.code === 11000) {
        return errorResponse(res, 409, "Event attendance already recorded.");
      }
      throw e;
    }

    await bumpActivity({ studentId: request.studentId, present: true, term });
  }

  request.status = "approved";
  request.reviewedBy = req.user._id;
  request.reviewedAt = new Date();
  request.facultyNote = (req.body.facultyNote || "").slice(0, 300);
  await request.save();

  await notify(
    req,
    request.studentId,
    "Attendance Correction Approved",
    `Your ${request.requestType} correction was approved.`,
    request._id
  );
  await audit(req, "correction.approve", request._id, {
    requestType: request.requestType,
    attendanceRowId,
  });

  return successResponse(res, 200, "Request approved.", {
    request,
    attendanceRowId,
  });
});

// ── PATCH /api/corrections/:id/reject ─────────────────────────────────────────
export const rejectCorrection = asyncHandler(async (req, res) => {
  const request = await loadReviewable(req, res);
  if (!request) return;

  request.status = "rejected";
  request.reviewedBy = req.user._id;
  request.reviewedAt = new Date();
  request.facultyNote = (req.body.facultyNote || "").slice(0, 300);
  await request.save();

  await notify(
    req,
    request.studentId,
    "Attendance Correction Rejected",
    `Your ${request.requestType} correction was rejected.` +
      (request.facultyNote ? ` Note: ${request.facultyNote}` : ""),
    request._id
  );
  await audit(req, "correction.reject", request._id, { note: request.facultyNote });

  return successResponse(res, 200, "Request rejected.", { request });
});
