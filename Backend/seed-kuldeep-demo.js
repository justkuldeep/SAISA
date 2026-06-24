/**
 * Demo seed for Kuldeep Soni (0818CL231037):
 *   A) Activity (event) attendance with a realistic present %.
 *   B) Daily-class attendance ISSUES (pending class verification requests) so the
 *      attendance issue-solver can be tested end-to-end by the teaching faculty.
 *
 * Idempotent: wipes Kuldeep's prior event-attendance + kind="class" requests first.
 * Run: node seed-kuldeep-demo.js
 */
import "dotenv/config";
import mongoose from "mongoose";
import User from "./models/User.js";
import Event from "./models/Event.js";
import EventAttendance from "./models/EventAttendance.js";
import Attendance from "./models/Attendance.js";
import FacultySubject from "./models/FacultySubject.js";
import VerificationRequest from "./models/VerificationRequest.js";
import Notification from "./models/Notification.js";

await mongoose.connect(process.env.MONGO_URI);
console.log("Connected\n");

const ENROLL = "0818CL231037";
const k = await User.findOne({ enrollmentNumber: ENROLL }).lean();
if (!k) {
  console.error("Kuldeep not found.");
  process.exit(1);
}
console.log(`Student: ${k.name} (${k._id})  sem=${k.semester}\n`);

// ─────────────────────────────────────────────────────────────────────────────
// PART A — Activity attendance
// ─────────────────────────────────────────────────────────────────────────────

// Per-day present/absent plan for each event we want Kuldeep enrolled in.
// true = present, false = absent.
const ACTIVITY_PLAN = {
  "Tech Fest 2026":      [true, true, false], // 2/3
  "AI & ML Symposium":   [true, true],         // 2/2
  "Sports Day 2026":     [true, false],        // 1/2
  "Cultural Night":      [true],               // 1/1
  "Cloud Computing Workshop": [true],          // ongoing — day 1 present only
};

// Clear prior event attendance for a clean re-run
await EventAttendance.deleteMany({ student: k._id });

let actPresent = 0;
let actTotal = 0;

for (const [title, plan] of Object.entries(ACTIVITY_PLAN)) {
  const evt = await Event.findOne({ title });
  if (!evt) {
    console.log(`SKIP "${title}" — event not found`);
    continue;
  }

  // Ensure Kuldeep is a participant
  if (!evt.participants.some((p) => p.toString() === k._id.toString())) {
    evt.participants.push(k._id);
    await evt.save();
  }

  const markedBy = evt.assignedFaculty || evt.createdBy;

  for (let i = 0; i < plan.length; i++) {
    const day = i + 1;
    const status = plan[i] ? "present" : "absent";
    await EventAttendance.findOneAndUpdate(
      { student: k._id, event: evt._id, day },
      { status, markedBy, source: "manual" },
      { upsert: true, new: true }
    );
    actTotal++;
    if (plan[i]) actPresent++;
  }
  const p = plan.filter(Boolean).length;
  console.log(`ACTIVITY "${title}": ${p}/${plan.length} present`);
}

console.log(
  `\n=> Activity attendance: ${actPresent}/${actTotal} present (${Math.round(
    (actPresent / actTotal) * 100
  )}%)\n`
);

// ─────────────────────────────────────────────────────────────────────────────
// PART B — Daily-class attendance issues (pending verification requests)
// ─────────────────────────────────────────────────────────────────────────────

// Only subjects with an EXACT FacultySubject mapping can be routed to a faculty.
const ISSUE_SUBJECTS = [
  { subject: "Cloud Computing", classType: "theory" },
  { subject: "Theory of Computation", classType: "theory" },
  { subject: "Image and Video Processing", classType: "theory" },
];

// Wipe prior class requests for a clean re-run
await VerificationRequest.deleteMany({ student: k._id, kind: "class" });

const REASONS = [
  "I was present in class but my attendance was not marked.",
  "I attended the lecture; please verify with the attendance sheet.",
  "I was on approved medical leave on this date.",
  "I was present but arrived a few minutes late and got marked absent.",
];

let created = 0;
let reasonIdx = 0;

for (const { subject, classType } of ISSUE_SUBJECTS) {
  // Find faculty who teaches it (for notification)
  const fsubs = await FacultySubject.find({
    subject,
    classType,
    semester: k.semester,
    branch: "AIML",
    isActive: true,
  })
    .populate("faculty", "name email")
    .lean();
  const facultyIds = [...new Set(fsubs.map((f) => f.faculty._id.toString()))];
  const facultyName = fsubs[0]?.faculty?.name || "(unassigned)";
  const facultyEmail = fsubs[0]?.faculty?.email || "-";

  // Pick up to 2 absent records to turn into pending requests
  const absents = await Attendance.find({
    student: k._id,
    type: "class",
    subject,
    classType,
    status: "absent",
  })
    .sort({ date: -1 })
    .limit(2)
    .lean();

  if (absents.length === 0) {
    console.log(`ISSUE "${subject}": no absent records to raise`);
    continue;
  }

  for (const att of absents) {
    const reason = REASONS[reasonIdx % REASONS.length];
    reasonIdx++;

    const reqDoc = await VerificationRequest.create({
      student: k._id,
      kind: "class",
      subject,
      classType,
      semester: k.semester,
      branch: "AIML",
      attendanceDate: att.date,
      day: 1,
      reason,
      status: "pending",
    });
    created++;

    // Notify the teaching faculty (mirrors the live submit endpoint)
    for (const fid of facultyIds) {
      await Notification.create({
        recipient: fid,
        title: "Class Attendance Request",
        message: `${k.name} requested attendance for ${subject} (${classType}) on ${new Date(
          att.date
        ).toLocaleDateString()}.`,
        type: "alert",
        relatedId: reqDoc._id,
        relatedModel: "VerificationRequest",
      });
    }

    console.log(
      `ISSUE "${subject}" ${new Date(att.date).toISOString().slice(0, 10)} -> pending  [faculty: ${facultyName} <${facultyEmail}>]`
    );
  }
}

console.log(`\n=> Created ${created} pending class attendance requests.\n`);

// ─────────────────────────────────────────────────────────────────────────────
// Faculty logins for testing the issue solver
// ─────────────────────────────────────────────────────────────────────────────
const teachFaculty = await FacultySubject.find({
  subject: { $in: ISSUE_SUBJECTS.map((s) => s.subject) },
  semester: k.semester,
  branch: "AIML",
})
  .populate("faculty", "name email")
  .lean();

const seen = new Set();
console.log("FACULTY TO TEST WITH (login & open Verify > Class tab):");
for (const f of teachFaculty) {
  const key = f.faculty.email;
  if (seen.has(key)) continue;
  seen.add(key);
  console.log(`  ${f.subject.padEnd(28)} ${f.faculty.name} <${f.faculty.email}>`);
}

await mongoose.disconnect();
console.log("\nDone.");
