import Event from "../models/Event.js";
import Attendance from "../models/Attendance.js";
import Notification from "../models/Notification.js";
import User from "../models/User.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";

export const createEvent = asyncHandler(async (req, res) => {
  const { title, description, date, venue, maxParticipants } = req.body;

  const event = await Event.create({
    title,
    description,
    date,
    venue,
    maxParticipants,
    createdBy: req.user._id,
  });

  const io = req.app.get("io");
  if (io) {
    io.to("role_student").emit("event:new", { event });
    io.to("role_coordinator").emit("event:new", { event });
  }

  const students = await User.find({ role: "student", isActive: true }).select("_id").lean();
  const notifications = students.map((s) => ({
    recipient: s._id,
    title: "New Event Created",
    message: `${req.user.name} created a new event: "${title}" on ${new Date(date).toLocaleDateString()}.`,
    type: "event",
    relatedId: event._id,
    relatedModel: "Event",
  }));

  if (notifications.length > 0) {
    await Notification.insertMany(notifications);
  }

  return successResponse(res, 201, "Event created successfully.", { event });
});

export const getAllEvents = asyncHandler(async (req, res) => {
  const { status, page = 1, limit = 20 } = req.query;

  const filter = {};
  if (status) filter.status = status;

  const skip = (Number(page) - 1) * Number(limit);

  const [events, total] = await Promise.all([
    Event.find(filter)
      .sort({ date: -1 })
      .skip(skip)
      .limit(Number(limit))
      .populate("createdBy", "name email")
      .lean(),
    Event.countDocuments(filter),
  ]);

  return successResponse(res, 200, "Events fetched.", {
    events,
    pagination: { page: Number(page), limit: Number(limit), total },
  });
});

export const getEventById = asyncHandler(async (req, res) => {
  const event = await Event.findById(req.params.id)
    .populate("createdBy", "name email")
    .populate("participants", "name email enrollmentNumber")
    .lean();

  if (!event) return errorResponse(res, 404, "Event not found.");

  return successResponse(res, 200, "Event fetched.", { event });
});

export const updateEvent = asyncHandler(async (req, res) => {
  const event = await Event.findById(req.params.id);
  if (!event) return errorResponse(res, 404, "Event not found.");

  if (event.createdBy.toString() !== req.user._id.toString()) {
    return errorResponse(res, 403, "Not authorized to update this event.");
  }

  const allowed = ["title", "description", "date", "venue", "status", "maxParticipants"];
  allowed.forEach((field) => {
    if (req.body[field] !== undefined) event[field] = req.body[field];
  });

  await event.save();

  const io = req.app.get("io");
  if (io) {
    io.to("role_student").emit("event:updated", { event });
    io.to("role_coordinator").emit("event:updated", { event });
  }

  return successResponse(res, 200, "Event updated.", { event });
});

export const registerForEvent = asyncHandler(async (req, res) => {
  const event = await Event.findById(req.params.id);
  if (!event) return errorResponse(res, 404, "Event not found.");

  if (event.status === "cancelled" || event.status === "completed") {
    return errorResponse(res, 400, "Cannot register for a completed or cancelled event.");
  }

  if (event.maxParticipants && event.participants.length >= event.maxParticipants) {
    return errorResponse(res, 400, "Event is full.");
  }

  const alreadyRegistered = event.participants.some(
    (p) => p.toString() === req.user._id.toString()
  );
  if (alreadyRegistered) {
    return errorResponse(res, 400, "Already registered for this event.");
  }

  event.participants.push(req.user._id);
  await event.save();

  return successResponse(res, 200, "Registered for event successfully.", {
    participantCount: event.participants.length,
  });
});

export const markEventAttendance = asyncHandler(async (req, res) => {
  const { attendanceRecords } = req.body;
  const event = await Event.findById(req.params.id);
  if (!event) return errorResponse(res, 404, "Event not found.");

  if (event.createdBy.toString() !== req.user._id.toString()) {
    return errorResponse(res, 403, "Not authorized to mark attendance for this event.");
  }

  if (event.attendanceMarked) {
    return errorResponse(res, 400, "Attendance already marked for this event.");
  }

  const created = [];
  for (const rec of attendanceRecords) {
    const att = await Attendance.create({
      student: rec.studentId,
      markedBy: req.user._id,
      type: "event",
      event: event._id,
      date: event.date,
      status: rec.status || "present",
    });
    created.push(att);

    await Notification.create({
      recipient: rec.studentId,
      title: "Event Attendance Marked",
      message: `Your attendance for "${event.title}" has been marked as ${rec.status || "present"}.`,
      type: "attendance",
      relatedId: att._id,
      relatedModel: "Attendance",
    });
  }

  event.attendanceMarked = true;
  event.status = "completed";
  await event.save();

  const io = req.app.get("io");
  if (io) {
    io.to("role_coordinator").emit("event:attendance_marked", {
      eventId: event._id,
      count: created.length,
    });
  }

  return successResponse(res, 200, "Event attendance marked.", { count: created.length });
});

export const getMyEvents = asyncHandler(async (req, res) => {
  const events = await Event.find({ createdBy: req.user._id })
    .sort({ date: -1 })
    .lean();

  return successResponse(res, 200, "Your events fetched.", { events });
});
