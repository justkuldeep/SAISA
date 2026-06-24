/**
 * SAISA — Synthesized Data Seeder
 * Dept. of AI & ML, Indore Institute of Science and Technology
 *
 * Generates realistic-feeling dummy data:
 * - 1 Coordinator, 2 Event Faculty, 15 Students
 * - 6 Events (past + upcoming)
 * - ~750 Attendance records (class + event)
 * - Notifications per student
 * - Activity logs
 *
 * Run: node seed.js
 */

import "dotenv/config";
import mongoose from "mongoose";
import bcrypt from "bcryptjs";
import User from "./models/User.js";
import Attendance from "./models/Attendance.js";
import Event from "./models/Event.js";
import Notification from "./models/Notification.js";
import ActivityLog from "./models/ActivityLog.js";

const MONGO_URI = process.env.MONGO_URI || "mongodb://127.0.0.1:27017/saisa";

// ──────────────────────────────────────────────
// RAW SEED DATA
// ──────────────────────────────────────────────

const COORDINATOR = {
  name: "Dr. Priya Sharma",
  email: "priya.sharma@indoreinstitute.com",
  password: "coord@123",
  role: "coordinator",
  department: "AI & ML",
};

const EVENT_FACULTY = [
  {
    name: "Prof. Rajesh Kumar",
    email: "rajesh.kumar@indoreinstitute.com",
    password: "faculty@123",
    role: "eventfaculty",
    department: "AI & ML",
  },
  {
    name: "Prof. Anita Verma",
    email: "anita.verma@indoreinstitute.com",
    password: "faculty@123",
    role: "eventfaculty",
    department: "AI & ML",
  },
];

const STUDENTS = [
  { name: "Kuldeep Soni",      email: "kuldeep.soni@indoreinstitute.com",      enrollmentNumber: "0818CL231037", semester: 4 },
  { name: "Krishna Kavishwar", email: "krishna.kavishwar@indoreinstitute.com", enrollmentNumber: "0818CL231036", semester: 4 },
  { name: "Deepanshu Gupta",   email: "deepanshu.gupta@indoreinstitute.com",   enrollmentNumber: "0818CL231020", semester: 4 },
  { name: "Priya Patel",       email: "priya.patel@indoreinstitute.com",       enrollmentNumber: "0818CL231001", semester: 4 },
  { name: "Rahul Verma",       email: "rahul.verma@indoreinstitute.com",       enrollmentNumber: "0818CL231002", semester: 4 },
  { name: "Anjali Singh",      email: "anjali.singh@indoreinstitute.com",      enrollmentNumber: "0818CL231003", semester: 4 },
  { name: "Amit Kumar",        email: "amit.kumar@indoreinstitute.com",        enrollmentNumber: "0818CL231004", semester: 4 },
  { name: "Pooja Joshi",       email: "pooja.joshi@indoreinstitute.com",       enrollmentNumber: "0818CL231005", semester: 4 },
  { name: "Vikash Yadav",      email: "vikash.yadav@indoreinstitute.com",      enrollmentNumber: "0818CL231006", semester: 4 },
  { name: "Neha Mishra",       email: "neha.mishra@indoreinstitute.com",       enrollmentNumber: "0818CL231007", semester: 4 },
  { name: "Rohit Malhotra",    email: "rohit.malhotra@indoreinstitute.com",    enrollmentNumber: "0818CL231008", semester: 4 },
  { name: "Sakshi Tiwari",     email: "sakshi.tiwari@indoreinstitute.com",     enrollmentNumber: "0818CL231009", semester: 4 },
  { name: "Mohit Chauhan",     email: "mohit.chauhan@indoreinstitute.com",     enrollmentNumber: "0818CL231010", semester: 4 },
  { name: "Riya Sharma",       email: "riya.sharma@indoreinstitute.com",       enrollmentNumber: "0818CL231011", semester: 4 },
  { name: "Arjun Tomar",       email: "arjun.tomar@indoreinstitute.com",       enrollmentNumber: "0818CL231012", semester: 4 },
];

const SUBJECTS = [
  "Data Structures & Algorithms",
  "Artificial Intelligence",
  "Machine Learning",
  "Database Management Systems",
  "Computer Networks",
];

const EVENTS_SEED = [
  {
    title: "Tech Fest 2025 — Innovision",
    description: "Annual technical festival featuring project exhibitions, coding competitions, and robotics events organized by the AI & ML department.",
    venue: "Main Auditorium, Block A",
    daysAgo: 25,
    status: "completed",
    attendanceMarked: true,
    createdByIndex: 0,
  },
  {
    title: "Workshop: Deep Learning with PyTorch",
    description: "Hands-on workshop on building neural networks using PyTorch, covering CNNs, RNNs, and transfer learning.",
    venue: "Computer Lab 3, Block B",
    daysAgo: 18,
    status: "completed",
    attendanceMarked: true,
    createdByIndex: 1,
  },
  {
    title: "Guest Lecture: AI in Healthcare",
    description: "Industry expert from Max Healthcare delivers insights on how AI is transforming diagnostics, imaging, and patient care.",
    venue: "Seminar Hall, Block C",
    daysAgo: 10,
    status: "completed",
    attendanceMarked: true,
    createdByIndex: 0,
  },
  {
    title: "Hackathon 2025: Build for Bharat",
    description: "36-hour national-level hackathon challenging students to solve real-world problems across agriculture, healthcare, and education using AI/ML.",
    venue: "Innovation Hub, Ground Floor",
    daysAgo: -7,
    status: "upcoming",
    attendanceMarked: false,
    createdByIndex: 1,
  },
  {
    title: "Seminar: Cloud Computing & MLOps",
    description: "An in-depth seminar on deploying machine learning models at scale using cloud-native tools and MLOps best practices.",
    venue: "Conference Room 2, Block A",
    daysAgo: 5,
    status: "completed",
    attendanceMarked: true,
    createdByIndex: 0,
  },
  {
    title: "Inter-College Coding Contest",
    description: "Competitive programming event open to all engineering colleges. Prizes worth ₹50,000 for top performers.",
    venue: "Computer Lab 1 & 2, Block B",
    daysAgo: -14,
    status: "upcoming",
    attendanceMarked: false,
    createdByIndex: 1,
  },
];

// ──────────────────────────────────────────────
// HELPERS
// ──────────────────────────────────────────────

const daysBack = (n) => {
  const d = new Date();
  d.setDate(d.getDate() - n);
  d.setHours(9 + Math.floor(Math.random() * 6), 0, 0, 0);
  return d;
};

// Weighted random: 80% present, 12% absent, 8% late
const randomStatus = () => {
  const r = Math.random();
  if (r < 0.80) return "present";
  if (r < 0.92) return "absent";
  return "late";
};

// Get weekdays in last N days
const getWeekdays = (lastNDays) => {
  const days = [];
  for (let i = lastNDays; i >= 1; i--) {
    const d = new Date();
    d.setDate(d.getDate() - i);
    const dow = d.getDay();
    if (dow !== 0 && dow !== 6) days.push(i);
  }
  return days;
};

// ──────────────────────────────────────────────
// SEED FUNCTION
// ──────────────────────────────────────────────

async function seed() {
  await mongoose.connect(MONGO_URI);
  console.log("✓ Connected to MongoDB:", MONGO_URI);

  // Clear all collections
  await Promise.all([
    User.deleteMany({}),
    Attendance.deleteMany({}),
    Event.deleteMany({}),
    Notification.deleteMany({}),
    ActivityLog.deleteMany({}),
  ]);
  console.log("✓ Cleared existing data");

  const hashedCoordPass = await bcrypt.hash(COORDINATOR.password, 12);
  const coordinator = await User.create({ ...COORDINATOR, password: hashedCoordPass });
  console.log(`✓ Coordinator: ${coordinator.name} | ${COORDINATOR.email} / ${COORDINATOR.password}`);

  const facultyDocs = [];
  for (const f of EVENT_FACULTY) {
    const hashed = await bcrypt.hash(f.password, 12);
    const doc = await User.create({ ...f, password: hashed });
    facultyDocs.push(doc);
    console.log(`✓ Faculty: ${doc.name} | ${f.email} / ${f.password}`);
  }

  const studentDocs = [];
  const studentPass = "student@123";
  const hashedStudentPass = await bcrypt.hash(studentPass, 12);
  for (const s of STUDENTS) {
    const doc = await User.create({
      ...s,
      password: hashedStudentPass,
      role: "student",
      department: "AI & ML",
    });
    studentDocs.push(doc);
  }
  console.log(`✓ Students: ${studentDocs.length} created | password: ${studentPass}`);

  // ── Events ──────────────────────────────────
  const eventDocs = [];
  for (const e of EVENTS_SEED) {
    const createdBy = facultyDocs[e.createdByIndex];
    const participants = e.status === "completed"
      ? studentDocs.map((s) => s._id)
      : studentDocs.slice(0, 8).map((s) => s._id);

    const doc = await Event.create({
      title: e.title,
      description: e.description,
      venue: e.venue,
      date: daysBack(e.daysAgo),
      createdBy: createdBy._id,
      status: e.status,
      attendanceMarked: e.attendanceMarked,
      participants,
    });
    eventDocs.push({ ...doc.toObject(), attendanceMarked: e.attendanceMarked });
  }
  console.log(`✓ Events: ${eventDocs.length} created`);

  // ── Class Attendance (last 30 weekdays) ─────
  const weekdays = getWeekdays(42); // ~30 weekdays
  let attCount = 0;

  for (const student of studentDocs) {
    for (const day of weekdays) {
      // Each day: 2-3 subjects have class
      const dailySubjects = SUBJECTS.filter(() => Math.random() > 0.35);
      for (const subject of dailySubjects) {
        const status = randomStatus();
        const d = daysBack(day);
        await Attendance.create({
          student: student._id,
          markedBy: coordinator._id,
          type: "class",
          subject,
          date: d,
          status,
          semester: student.semester,
          remarks: status === "absent" ? "Not present during roll call" : "",
        });
        attCount++;
      }
    }
  }
  console.log(`✓ Class Attendance: ${attCount} records`);

  // ── Event Attendance ─────────────────────────
  let evtAttCount = 0;
  for (const evt of eventDocs) {
    if (!evt.attendanceMarked) continue;
    const markedByFaculty = facultyDocs[Math.random() > 0.5 ? 0 : 1];
    for (const student of studentDocs) {
      const status = Math.random() > 0.15 ? "present" : "absent";
      await Attendance.create({
        student: student._id,
        markedBy: markedByFaculty._id,
        type: "event",
        event: evt._id,
        date: evt.date,
        status,
        semester: student.semester,
      });
      evtAttCount++;
    }
  }
  console.log(`✓ Event Attendance: ${evtAttCount} records`);

  // ── Notifications ────────────────────────────
  const notifMessages = [
    { title: "Attendance Below 75%", message: "Your attendance in Data Structures & Algorithms has dropped below 75%. Please attend regularly to avoid debarment.", type: "alert" },
    { title: "Tech Fest 2025 Registration Open", message: "Registration for Innovision Tech Fest 2025 is now open. Last date: 3 days from now.", type: "event" },
    { title: "Attendance Marked", message: "Your attendance for Machine Learning on today's date has been marked as Present.", type: "attendance" },
    { title: "Hackathon 2025 Reminder", message: "Hackathon 2025: Build for Bharat is coming up in 7 days. Form your team of 3-4 members.", type: "event" },
    { title: "Monthly Attendance Report", message: "Your overall attendance for this month stands at 84%. Keep it up!", type: "system" },
    { title: "Workshop Attendance Confirmed", message: "Your attendance for Deep Learning with PyTorch workshop has been confirmed as Present.", type: "attendance" },
    { title: "Guest Lecture Tomorrow", message: "Reminder: Guest Lecture on AI in Healthcare is scheduled tomorrow at 10:00 AM in Seminar Hall.", type: "event" },
  ];

  let notifCount = 0;
  for (const student of studentDocs) {
    const count = 3 + Math.floor(Math.random() * 3);
    const shuffled = [...notifMessages].sort(() => Math.random() - 0.5).slice(0, count);
    for (let i = 0; i < shuffled.length; i++) {
      await Notification.create({
        recipient: student._id,
        ...shuffled[i],
        isRead: i > 1,
        createdAt: daysBack(Math.floor(Math.random() * 15)),
      });
      notifCount++;
    }
  }

  // Notifications for coordinator
  await Notification.create({
    recipient: coordinator._id,
    title: "3 Students Below 75% Attendance",
    message: "Vikash Yadav, Mohit Chauhan, and Arjun Tomar have attendance below 75% threshold. Review and notify.",
    type: "alert",
    isRead: false,
  });
  await Notification.create({
    recipient: coordinator._id,
    title: "Event Attendance Synced",
    message: "Attendance for Deep Learning with PyTorch workshop has been synced to student records by Prof. Anita Verma.",
    type: "attendance",
    isRead: true,
  });

  console.log(`✓ Notifications: ${notifCount + 2} created`);

  // ── Activity Logs ────────────────────────────
  const logs = [
    { performedBy: coordinator._id, action: "BULK_ATTENDANCE_MARKED", targetType: "Attendance", metadata: { subject: "AI", count: 15 } },
    { performedBy: coordinator._id, action: "BULK_ATTENDANCE_MARKED", targetType: "Attendance", metadata: { subject: "ML", count: 15 } },
    { performedBy: facultyDocs[0]._id, action: "EVENT_CREATED", targetType: "Event", metadata: { title: "Tech Fest 2025" } },
    { performedBy: facultyDocs[1]._id, action: "EVENT_ATTENDANCE_MARKED", targetType: "Event", metadata: { title: "Workshop: Deep Learning" } },
    { performedBy: facultyDocs[0]._id, action: "EVENT_ATTENDANCE_MARKED", targetType: "Event", metadata: { title: "Guest Lecture: AI in Healthcare" } },
  ];
  await ActivityLog.insertMany(logs.map((l) => ({ ...l, targetId: new mongoose.Types.ObjectId(), ipAddress: "127.0.0.1" })));
  console.log(`✓ Activity Logs: ${logs.length} created`);

  // ── Summary ──────────────────────────────────
  console.log("\n════════════════════════════════════════");
  console.log("  SAISA DATABASE SEEDED SUCCESSFULLY");
  console.log("════════════════════════════════════════");
  console.log("\n  LOGIN CREDENTIALS");
  console.log("  ─────────────────────────────────────");
  console.log(`  Coordinator  : ${COORDINATOR.email}`);
  console.log(`  Password     : ${COORDINATOR.password}`);
  console.log(`  Role select  : Class Coordinator`);
  console.log("");
  console.log(`  Faculty 1    : ${EVENT_FACULTY[0].email}`);
  console.log(`  Faculty 2    : ${EVENT_FACULTY[1].email}`);
  console.log(`  Password     : faculty@123`);
  console.log(`  Role select  : Event Faculty`);
  console.log("");
  console.log(`  Student (any): kuldeep.soni@indoreinstitute.com`);
  console.log(`  Password     : student@123`);
  console.log(`  Role select  : Student`);
  console.log("════════════════════════════════════════\n");

  await mongoose.disconnect();
}

seed().catch((err) => {
  console.error("Seed failed:", err);
  process.exit(1);
});
