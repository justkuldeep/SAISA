import "dotenv/config";
import mongoose from "mongoose";
import { createClient } from "@supabase/supabase-js";

import User from "../models/User.js";
import Event from "../models/Event.js";
import Attendance from "../models/Attendance.js";
import EventAttendance from "../models/EventAttendance.js";
import VerificationRequest from "../models/VerificationRequest.js";
import Notification from "../models/Notification.js";
import ActivityLog from "../models/ActivityLog.js";

function requireEnv(name) {
  const val = process.env[name];
  if (!val) throw new Error(`Missing env var: ${name}`);
  return val;
}

function chunk(arr, size) {
  const out = [];
  for (let i = 0; i < arr.length; i += size) out.push(arr.slice(i, i + size));
  return out;
}

async function upsertAll(table, rows, onConflict, select = "id,legacy_mongo_id") {
  if (rows.length === 0) return [];
  const BATCH = 500;
  const results = [];
  for (const part of chunk(rows, BATCH)) {
    const { data, error } = await supabase
      .from(table)
      .upsert(part, { onConflict })
      .select(select);
    if (error) throw new Error(`${table} upsert failed: ${error.message}`);
    results.push(...(data || []));
  }
  return results;
}

const supabase = createClient(
  requireEnv("SUPABASE_URL"),
  requireEnv("SUPABASE_SERVICE_ROLE_KEY"),
  {
    auth: { persistSession: false, autoRefreshToken: false },
  }
);

async function main() {
  const mongoUri = requireEnv("MONGO_URI");
  await mongoose.connect(mongoUri, { serverSelectionTimeoutMS: 5000 });

  // 1) Users
  const mongoUsers = await User.find({}).select("+password").lean();
  const userRows = mongoUsers.map((u) => ({
    legacy_mongo_id: String(u._id),
    name: u.name,
    email: u.email,
    password_hash: u.password ?? null,
    role: u.role,
    enrollment_number: u.enrollmentNumber ?? null,
    department: u.department ?? null,
    semester: u.semester ?? null,
    is_active: u.isActive ?? true,
    profile_image: u.profileImage ?? "",
    created_at: u.createdAt ?? null,
    updated_at: u.updatedAt ?? null,
  }));

  const insertedUsers = await upsertAll("app_users", userRows, "legacy_mongo_id");
  const userIdByLegacy = new Map(insertedUsers.map((r) => [r.legacy_mongo_id, r.id]));

  // 2) Events
  const mongoEvents = await Event.find({}).lean();
  const eventRows = mongoEvents.map((e) => ({
    legacy_mongo_id: String(e._id),
    title: e.title,
    description: e.description ?? "",
    created_by: userIdByLegacy.get(String(e.createdBy)),
    date: e.date,
    venue: e.venue ?? "TBD",
    status: e.status ?? "upcoming",
    attendance_marked: !!e.attendanceMarked,
    max_participants: e.maxParticipants ?? null,
    duration_days: e.durationDays ?? 1,
    assigned_faculty: e.assignedFaculty ? userIdByLegacy.get(String(e.assignedFaculty)) : null,
    created_at: e.createdAt ?? null,
    updated_at: e.updatedAt ?? null,
  })).filter((r) => !!r.created_by);

  const insertedEvents = await upsertAll("app_events", eventRows, "legacy_mongo_id");
  const eventIdByLegacy = new Map(insertedEvents.map((r) => [r.legacy_mongo_id, r.id]));

  // 2b) Event participants
  const participantRows = [];
  for (const e of mongoEvents) {
    const eventId = eventIdByLegacy.get(String(e._id));
    if (!eventId) continue;
    for (const p of e.participants || []) {
      const uid = userIdByLegacy.get(String(p));
      if (uid) participantRows.push({ event_id: eventId, user_id: uid });
    }
  }
  await upsertAll("app_event_participants", participantRows, "event_id,user_id", "event_id,user_id");

  // 3) Verification requests (needed for event attendance linking)
  const mongoVerif = await VerificationRequest.find({}).lean();
  const verifRows = mongoVerif.map((v) => ({
    legacy_mongo_id: String(v._id),
    student_id: userIdByLegacy.get(String(v.student)),
    event_id: eventIdByLegacy.get(String(v.event)),
    day: v.day ?? 1,
    reason: v.reason ?? "",
    status: v.status ?? "pending",
    reviewed_by: v.reviewedBy ? userIdByLegacy.get(String(v.reviewedBy)) : null,
    reviewed_at: v.reviewedAt ?? null,
    faculty_note: v.facultyNote ?? "",
    created_at: v.createdAt ?? null,
    updated_at: v.updatedAt ?? null,
  })).filter((r) => r.student_id && r.event_id);

  const insertedVerif = await upsertAll("app_verification_requests", verifRows, "legacy_mongo_id");
  const verifIdByLegacy = new Map(insertedVerif.map((r) => [r.legacy_mongo_id, r.id]));

  // 4) Event attendance (activity)
  const mongoEventAtt = await EventAttendance.find({}).lean();
  const eventAttRows = mongoEventAtt.map((a) => ({
    legacy_mongo_id: String(a._id),
    student_id: userIdByLegacy.get(String(a.student)),
    event_id: eventIdByLegacy.get(String(a.event)),
    day: a.day ?? 1,
    status: a.status ?? "absent",
    marked_by: userIdByLegacy.get(String(a.markedBy)),
    source: a.source ?? "manual",
    verification_request_id: a.verificationRequest ? verifIdByLegacy.get(String(a.verificationRequest)) : null,
    created_at: a.createdAt ?? null,
    updated_at: a.updatedAt ?? null,
  })).filter((r) => r.student_id && r.event_id && r.marked_by);

  await upsertAll("app_event_attendance", eventAttRows, "legacy_mongo_id");

  // 5) Attendance (class + event)
  const mongoAttendance = await Attendance.find({}).lean();
  const attendanceRows = mongoAttendance.map((a) => ({
    legacy_mongo_id: String(a._id),
    student_id: userIdByLegacy.get(String(a.student)),
    marked_by: userIdByLegacy.get(String(a.markedBy)),
    type: a.type,
    event_id: a.event ? eventIdByLegacy.get(String(a.event)) : null,
    subject: a.subject ?? null,
    class_type: a.classType ?? "theory",
    date: a.date,
    status: a.status ?? "present",
    semester: a.semester ?? null,
    remarks: a.remarks ?? "",
    verified: !!a.verified,
    verified_by: a.verifiedBy ? userIdByLegacy.get(String(a.verifiedBy)) : null,
    verified_at: a.verifiedAt ?? null,
    created_at: a.createdAt ?? null,
    updated_at: a.updatedAt ?? null,
  })).filter((r) => r.student_id && r.marked_by);

  await upsertAll("app_attendance", attendanceRows, "legacy_mongo_id");

  // 6) Notifications
  const mongoNotifications = await Notification.find({}).lean();
  const notificationRows = mongoNotifications.map((n) => ({
    legacy_mongo_id: String(n._id),
    recipient_id: userIdByLegacy.get(String(n.recipient)),
    title: n.title,
    message: n.message,
    type: n.type ?? "system",
    is_read: !!n.isRead,
    related_legacy_id: n.relatedId ? String(n.relatedId) : null,
    related_model: n.relatedModel ?? null,
    created_at: n.createdAt ?? null,
    updated_at: n.updatedAt ?? null,
  })).filter((r) => r.recipient_id);

  await upsertAll("app_notifications", notificationRows, "legacy_mongo_id");

  // 7) Activity logs
  const mongoLogs = await ActivityLog.find({}).lean();
  const logRows = mongoLogs.map((l) => ({
    legacy_mongo_id: String(l._id),
    performed_by: userIdByLegacy.get(String(l.performedBy)),
    action: l.action,
    target_type: l.targetType,
    target_legacy_id: l.targetId ? String(l.targetId) : null,
    metadata: l.metadata ?? {},
    ip_address: l.ipAddress ?? "",
    created_at: l.createdAt ?? null,
    updated_at: l.updatedAt ?? null,
  })).filter((r) => r.performed_by);

  await upsertAll("app_activity_logs", logRows, "legacy_mongo_id");

  console.log("Mongo → Supabase migration complete.");
  console.log("Users:", insertedUsers.length);
  console.log("Events:", insertedEvents.length);
  console.log("Verification requests:", insertedVerif.length);

  await mongoose.disconnect();
}

main().catch(async (err) => {
  console.error("migrate_mongo_to_supabase failed:", err);
  try {
    await mongoose.disconnect();
  } catch {
    // ignore
  }
  process.exit(1);
});
