import XLSX from "xlsx";
import Event from "../models/Event.js";
import EventAttendance from "../models/EventAttendance.js";
import VerificationRequest from "../models/VerificationRequest.js";
import User from "../models/User.js";
import Notification from "../models/Notification.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";

// ─── Student: get own activity attendance ────────────────────────────────────

export const getMyActivityAttendance = asyncHandler(async (req, res) => {
  const studentId = req.user._id;

  const event = await Event.find({
    $or: [{ participants: studentId }, { assignedFaculty: { $exists: true } }],
    participants: studentId,
  })
    .populate("createdBy", "name email")
    .populate("assignedFaculty", "name email")
    .lean();

  const results = await Promise.all(
    event.map(async (evt) => {
      const days = evt.durationDays || 1;
      const records = await EventAttendance.find({
        student: studentId,
        event: evt._id,
      }).lean();

      const pendingReq = await VerificationRequest.findOne({
        student: studentId,
        event: evt._id,
        status: "pending",
      }).lean();

      const dayDetails = [];
      for (let d = 1; d <= days; d++) {
        const rec = records.find((r) => r.day === d);
        const verif = await VerificationRequest.findOne({
          student: studentId,
          event: evt._id,
          day: d,
        })
          .sort({ createdAt: -1 })
          .lean();

        dayDetails.push({
          day: d,
          status: rec ? rec.status : "not_marked",
          source: rec?.source || null,
          verificationStatus: verif?.status || null,
          verificationId: verif?._id || null,
        });
      }

      const totalMarked = records.length;
      const presentCount = records.filter((r) => r.status === "present").length;
      const attendancePct =
        totalMarked > 0 ? Math.round((presentCount / days) * 100) : 0;

      return {
        event: {
          _id: evt._id,
          title: evt.title,
          date: evt.date,
          venue: evt.venue,
          durationDays: days,
          status: evt.status,
          faculty: evt.assignedFaculty || evt.createdBy,
        },
        dayDetails,
        summary: {
          totalDays: days,
          markedDays: totalMarked,
          presentDays: presentCount,
          attendancePct,
        },
        hasPendingRequest: !!pendingReq,
      };
    })
  );

  return successResponse(res, 200, "Activity attendance fetched.", { activities: results });
});

// ─── Student: submit verification request ────────────────────────────────────

export const submitVerificationRequest = asyncHandler(async (req, res) => {
  const { eventId, day = 1, reason } = req.body;
  const studentId = req.user._id;

  const event = await Event.findOne({ _id: eventId, participants: studentId })
    .populate("assignedFaculty createdBy", "name email _id")
    .lean();
  if (!event) return errorResponse(res, 404, "Event not found or you are not enrolled.");

  // Block verification requests for events that haven't started yet
  if (event.status === "upcoming" || new Date(event.date) > new Date()) {
    return errorResponse(res, 400, "Cannot request verification for an event that hasn't started yet.");
  }

  // Check if already has a pending or approved request for this day
  const existing = await VerificationRequest.findOne({
    student: studentId,
    event: eventId,
    day,
    status: { $in: ["pending", "approved"] },
  });
  if (existing) {
    return errorResponse(
      res,
      400,
      existing.status === "approved"
        ? "Attendance already approved for this day."
        : "A verification request is already pending for this day."
    );
  }

  // Check if attendance is already present for this day
  const existingAtt = await EventAttendance.findOne({
    student: studentId,
    event: eventId,
    day,
    status: "present",
  });
  if (existingAtt) {
    return errorResponse(res, 400, "Attendance is already marked as present for this day.");
  }

  const request = await VerificationRequest.create({
    student: studentId,
    event: eventId,
    day,
    reason: reason || "",
    status: "pending",
  });

  const facultyId = event.assignedFaculty?._id || event.createdBy?._id;
  const faculty = event.assignedFaculty || event.createdBy;

  // Notify faculty
  if (facultyId) {
    await Notification.create({
      recipient: facultyId,
      title: "Attendance Verification Request",
      message: `${req.user.name} has requested attendance verification for "${event.title}" - Day ${day}.`,
      type: "alert",
      relatedId: request._id,
      relatedModel: "VerificationRequest",
    });

    // Real-time socket to faculty
    const io = req.app.get("io");
    if (io) {
      io.to(`faculty_${facultyId}`).emit("verification:new", {
        request: {
          _id: request._id,
          student: { _id: req.user._id, name: req.user.name, enrollmentNumber: req.user.enrollmentNumber },
          event: { _id: event._id, title: event.title },
          day,
          reason: reason || "",
          status: "pending",
          createdAt: request.createdAt,
        },
      });
    }
  }

  return successResponse(res, 201, "Verification request submitted.", { request });
});

// ─── Faculty: get pending requests for own events ────────────────────────────

export const getVerificationRequests = asyncHandler(async (req, res) => {
  const { status = "pending", eventId } = req.query;
  const facultyId = req.user._id;

  const myEvents = await Event.find({
    $or: [{ createdBy: facultyId }, { assignedFaculty: facultyId }],
  })
    .select("_id title")
    .lean();

  const myEventIds = myEvents.map((e) => e._id.toString());

  // If filtering by a specific event, verify faculty owns it
  let eventFilter;
  if (eventId) {
    if (!myEventIds.includes(eventId)) {
      return errorResponse(res, 403, "Not authorized for this event.");
    }
    eventFilter = eventId;
  } else {
    eventFilter = { $in: myEvents.map((e) => e._id) };
  }

  const filter = { event: eventFilter };
  if (status !== "all") filter.status = status;

  const requests = await VerificationRequest.find(filter)
    .populate("student", "name email enrollmentNumber")
    .populate("event", "title date durationDays")
    .populate("reviewedBy", "name")
    .sort({ createdAt: -1 })
    .lean();

  return successResponse(res, 200, "Verification requests fetched.", { requests, myEvents });
});

// ─── Faculty: approve verification request ────────────────────────────────────

export const approveVerificationRequest = asyncHandler(async (req, res) => {
  const { id } = req.params;
  const { facultyNote = "" } = req.body;
  const facultyId = req.user._id;

  const request = await VerificationRequest.findById(id)
    .populate("student", "name email enrollmentNumber _id")
    .populate("event", "title date durationDays assignedFaculty createdBy _id");

  if (!request) return errorResponse(res, 404, "Request not found.");
  if (request.status !== "pending") {
    return errorResponse(res, 400, "Request has already been reviewed.");
  }

  const isOwner =
    request.event.createdBy?.toString() === facultyId.toString() ||
    request.event.assignedFaculty?.toString() === facultyId.toString();
  if (!isOwner) return errorResponse(res, 403, "Not authorized.");

  // Upsert attendance record
  await EventAttendance.findOneAndUpdate(
    { student: request.student._id, event: request.event._id, day: request.day },
    {
      status: "present",
      markedBy: facultyId,
      source: "verification_approved",
      verificationRequest: request._id,
    },
    { upsert: true, new: true }
  );

  request.status = "approved";
  request.reviewedBy = facultyId;
  request.reviewedAt = new Date();
  request.facultyNote = facultyNote;
  await request.save();

  // Notify student
  await Notification.create({
    recipient: request.student._id,
    title: "Attendance Verified",
    message: `Your attendance for "${request.event.title}" - Day ${request.day} has been approved.`,
    type: "attendance",
    relatedId: request._id,
    relatedModel: "VerificationRequest",
  });

  // Real-time to student
  const io = req.app.get("io");
  if (io) {
    io.to(`student_${request.student._id}`).emit("verification:resolved", {
      requestId: request._id,
      status: "approved",
      eventTitle: request.event.title,
      day: request.day,
    });
    io.to("role_coordinator").emit("eventattendance:updated", {
      eventId: request.event._id,
    });
  }

  return successResponse(res, 200, "Request approved and attendance updated.", { request });
});

// ─── Faculty: reject verification request ─────────────────────────────────────

export const rejectVerificationRequest = asyncHandler(async (req, res) => {
  const { id } = req.params;
  const { facultyNote = "" } = req.body;
  const facultyId = req.user._id;

  const request = await VerificationRequest.findById(id)
    .populate("student", "name email _id")
    .populate("event", "title assignedFaculty createdBy _id");

  if (!request) return errorResponse(res, 404, "Request not found.");
  if (request.status !== "pending") {
    return errorResponse(res, 400, "Request has already been reviewed.");
  }

  const isOwner =
    request.event.createdBy?.toString() === facultyId.toString() ||
    request.event.assignedFaculty?.toString() === facultyId.toString();
  if (!isOwner) return errorResponse(res, 403, "Not authorized.");

  request.status = "rejected";
  request.reviewedBy = facultyId;
  request.reviewedAt = new Date();
  request.facultyNote = facultyNote;
  await request.save();

  // Notify student
  await Notification.create({
    recipient: request.student._id,
    title: "Attendance Verification Rejected",
    message: `Your verification request for "${request.event.title}" - Day ${request.day} was rejected.${facultyNote ? ` Note: ${facultyNote}` : ""}`,
    type: "alert",
    relatedId: request._id,
    relatedModel: "VerificationRequest",
  });

  const io = req.app.get("io");
  if (io) {
    io.to(`student_${request.student._id}`).emit("verification:resolved", {
      requestId: request._id,
      status: "rejected",
      eventTitle: request.event.title,
      day: request.day,
      note: facultyNote,
    });
  }

  return successResponse(res, 200, "Request rejected.", { request });
});

// ─── Faculty: manual mark event attendance ────────────────────────────────────

export const markEventAttendanceManual = asyncHandler(async (req, res) => {
  const { eventId, day = 1, records } = req.body;
  const facultyId = req.user._id;

  if (!Array.isArray(records) || records.length === 0) {
    return errorResponse(res, 400, "records array is required.");
  }

  const event = await Event.findOne({
    _id: eventId,
    $or: [{ createdBy: facultyId }, { assignedFaculty: facultyId }],
  }).lean();
  if (!event) return errorResponse(res, 404, "Event not found or not authorized.");

  const upserted = [];
  for (const rec of records) {
    const { studentId, status } = rec;
    const doc = await EventAttendance.findOneAndUpdate(
      { student: studentId, event: eventId, day },
      { status: status || "present", markedBy: facultyId, source: "manual" },
      { upsert: true, new: true }
    );
    upserted.push(doc);

    await Notification.create({
      recipient: studentId,
      title: "Event Attendance Marked",
      message: `Your attendance for "${event.title}" - Day ${day} has been marked as ${status || "present"}.`,
      type: "attendance",
      relatedId: doc._id,
      relatedModel: "EventAttendance",
    });
  }

  const io = req.app.get("io");
  if (io) {
    io.to("role_coordinator").emit("eventattendance:updated", { eventId });
    records.forEach((rec) => {
      io.to(`student_${rec.studentId}`).emit("eventattendance:marked", {
        eventId,
        eventTitle: event.title,
        day,
        status: rec.status || "present",
      });
    });
  }

  return successResponse(res, 200, `${upserted.length} attendance records saved.`, {
    count: upserted.length,
  });
});

// ─── Faculty: Excel upload attendance ─────────────────────────────────────────

export const uploadExcelAttendance = asyncHandler(async (req, res) => {
  const { eventId, day = 1 } = req.body;
  const facultyId = req.user._id;

  if (!req.file) return errorResponse(res, 400, "Excel file is required.");

  const event = await Event.findOne({
    _id: eventId,
    $or: [{ createdBy: facultyId }, { assignedFaculty: facultyId }],
  }).lean();
  if (!event) return errorResponse(res, 404, "Event not found or not authorized.");

  // Parse workbook from buffer
  const workbook = XLSX.read(req.file.buffer, { type: "buffer" });
  const sheet = workbook.Sheets[workbook.SheetNames[0]];
  const rows = XLSX.utils.sheet_to_json(sheet, { header: 1, defval: "" });

  // Collect enrollment numbers and optional status
  // Supported formats:
  //   Row: [EnrollmentNumber, Status]  e.g. ["AIML2024001", "Present"]
  //   Row: [EnrollmentNumber]          → treated as Present
  const enrollmentMap = {};
  for (const row of rows) {
    const rawEnroll = String(row[0] || "").trim().toUpperCase();
    if (!rawEnroll || rawEnroll === "ENROLLMENT" || rawEnroll === "ENROLLMENT NUMBER") continue;

    const rawStatus = String(row[1] || "present").trim().toLowerCase();
    const status = rawStatus.startsWith("a") ? "absent" : "present";
    enrollmentMap[rawEnroll] = status;
  }

  if (Object.keys(enrollmentMap).length === 0) {
    return errorResponse(res, 400, "No valid enrollment numbers found in the Excel file.");
  }

  // Fetch all students matching these enrollment numbers
  const students = await User.find({
    enrollmentNumber: { $in: Object.keys(enrollmentMap) },
    role: "student",
    isActive: true,
  })
    .select("_id enrollmentNumber name")
    .lean();

  const found = new Set(students.map((s) => s.enrollmentNumber));
  const notFound = Object.keys(enrollmentMap).filter((e) => !found.has(e));

  const upserted = [];
  const skipped = [];

  for (const student of students) {
    const status = enrollmentMap[student.enrollmentNumber];
    try {
      const doc = await EventAttendance.findOneAndUpdate(
        { student: student._id, event: eventId, day },
        { status, markedBy: facultyId, source: "excel" },
        { upsert: true, new: true }
      );
      upserted.push({ enrollment: student.enrollmentNumber, name: student.name, status });

      await Notification.create({
        recipient: student._id,
        title: "Event Attendance Marked (Excel)",
        message: `Your attendance for "${event.title}" - Day ${day} has been marked as ${status} via Excel upload.`,
        type: "attendance",
        relatedId: doc._id,
        relatedModel: "EventAttendance",
      });
    } catch {
      skipped.push(student.enrollmentNumber);
    }
  }

  const io = req.app.get("io");
  if (io) {
    io.to("role_coordinator").emit("eventattendance:updated", { eventId });
    students.forEach((s) => {
      io.to(`student_${s._id}`).emit("eventattendance:marked", {
        eventId,
        eventTitle: event.title,
        day,
        status: enrollmentMap[s.enrollmentNumber],
      });
    });
  }

  return successResponse(res, 200, "Excel attendance processed.", {
    processed: upserted.length,
    skippedDuplicates: skipped.length,
    notFoundEnrollments: notFound,
    records: upserted,
  });
});

// ─── Faculty/Coordinator: get event attendance ────────────────────────────────

export const getEventAttendance = asyncHandler(async (req, res) => {
  const { eventId } = req.params;
  const { day } = req.query;

  const event = await Event.findById(eventId)
    .populate("createdBy", "name email")
    .populate("assignedFaculty", "name email")
    .populate("participants", "name email enrollmentNumber")
    .lean();
  if (!event) return errorResponse(res, 404, "Event not found.");

  const filter = { event: eventId };
  if (day) filter.day = Number(day);

  const records = await EventAttendance.find(filter)
    .populate("student", "name email enrollmentNumber")
    .sort({ day: 1, createdAt: 1 })
    .lean();

  // Build per-participant summary
  const days = event.durationDays || 1;
  const participantMap = {};
  for (const p of event.participants) {
    participantMap[p._id.toString()] = {
      student: p,
      days: {},
      presentCount: 0,
      attendancePct: 0,
    };
  }

  for (const rec of records) {
    const sid = rec.student?._id?.toString();
    if (sid && participantMap[sid]) {
      participantMap[sid].days[rec.day] = rec.status;
      if (rec.status === "present") participantMap[sid].presentCount++;
    }
  }

  Object.values(participantMap).forEach((p) => {
    p.attendancePct = Math.round((p.presentCount / days) * 100);
  });

  return successResponse(res, 200, "Event attendance fetched.", {
    event,
    participants: Object.values(participantMap),
    rawRecords: records,
    totalDays: days,
  });
});

// ─── Coordinator: all events attendance overview ──────────────────────────────

export const getCoordinatorActivityOverview = asyncHandler(async (req, res) => {
  const events = await Event.find({})
    .populate("createdBy", "name email")
    .populate("assignedFaculty", "name email")
    .sort({ date: -1 })
    .lean();

  const overview = await Promise.all(
    events.map(async (evt) => {
      const days = evt.durationDays || 1;
      const total = evt.participants?.length || 0;

      const records = await EventAttendance.find({ event: evt._id }).lean();
      const presentRecords = records.filter((r) => r.status === "present").length;
      const maxPossible = total * days;
      const attendancePct = maxPossible > 0 ? Math.round((presentRecords / maxPossible) * 100) : 0;

      const pendingRequests = await VerificationRequest.countDocuments({
        event: evt._id,
        status: "pending",
      });

      return {
        event: {
          _id: evt._id,
          title: evt.title,
          date: evt.date,
          durationDays: days,
          status: evt.status,
          faculty: evt.assignedFaculty || evt.createdBy,
        },
        stats: {
          totalParticipants: total,
          presentRecords,
          maxPossible,
          attendancePct,
          pendingVerifications: pendingRequests,
        },
      };
    })
  );

  return successResponse(res, 200, "Activity overview fetched.", { overview });
});
