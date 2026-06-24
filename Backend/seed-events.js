/**
 * seed-events.js — Seeds 3 activity events and enrolls students.
 * Safe to re-run: skips existing events by title, never wipes data.
 */
import "dotenv/config";
import mongoose from "mongoose";
import Event from "./models/Event.js";
import User from "./models/User.js";
import EventAttendance from "./models/EventAttendance.js";

const EVENTS_TO_SEED = [
  {
    title: "Poetry Evening",
    description:
      "An evening dedicated to the art of poetry — students recite original compositions and explore the interplay of language and emotion. Open to all departments.",
    venue: "Cultural Hall, Block D",
    durationDays: 1,
    status: "completed",
    daysAgo: 5,
  },
  {
    title: "Robo Race",
    description:
      "An inter-college robotics competition where teams build and race autonomous bots through obstacle courses. Prizes worth ₹30,000.",
    venue: "Innovation Hub, Ground Floor",
    durationDays: 1,
    status: "upcoming",
    daysFromNow: 7,
  },
  {
    title: "Hackathon 2025",
    description:
      "A 2-day national hackathon challenging students to build AI/ML solutions for real-world problems across agriculture, healthcare, and education sectors.",
    venue: "Computer Lab Complex, Block B",
    durationDays: 2,
    status: "upcoming",
    daysFromNow: 14,
  },
];

function daysAgo(n) {
  const d = new Date();
  d.setDate(d.getDate() - n);
  d.setHours(10, 0, 0, 0);
  return d;
}

function daysFromNow(n) {
  const d = new Date();
  d.setDate(d.getDate() + n);
  d.setHours(10, 0, 0, 0);
  return d;
}

async function run() {
  await mongoose.connect(process.env.MONGO_URI);
  console.log("Connected:", process.env.MONGO_URI, "\n");

  // Get faculty (Smita Marwadi)
  const faculty = await User.findOne({ email: "smita@gmail.com", role: "eventfaculty" }).lean();
  if (!faculty) {
    console.error("Faculty smita@gmail.com not found. Run insert-users.js first.");
    process.exit(1);
  }

  // Get students (at least 5 needed per event)
  const students = await User.find({ role: "student", isActive: true })
    .select("_id name enrollmentNumber")
    .limit(10)
    .lean();

  if (students.length < 5) {
    console.error(`Only ${students.length} students found. Need at least 5.`);
    process.exit(1);
  }

  const createdEvents = [];

  for (const evtDef of EVENTS_TO_SEED) {
    const existing = await Event.findOne({ title: evtDef.title });
    if (existing) {
      console.log(`SKIP   "${evtDef.title}" — already exists`);
      createdEvents.push(existing);
      continue;
    }

    const eventDate = evtDef.daysAgo
      ? daysAgo(evtDef.daysAgo)
      : daysFromNow(evtDef.daysFromNow || 7);

    // Enroll first 5–8 students
    const enrollCount = Math.min(students.length, 5 + Math.floor(Math.random() * 3));
    const enrolled = students.slice(0, enrollCount).map((s) => s._id);

    const event = await Event.create({
      title: evtDef.title,
      description: evtDef.description,
      venue: evtDef.venue,
      date: eventDate,
      durationDays: evtDef.durationDays,
      status: evtDef.status,
      createdBy: faculty._id,
      assignedFaculty: faculty._id,
      participants: enrolled,
      attendanceMarked: false,
    });

    createdEvents.push(event);
    console.log(
      `INSERT "${evtDef.title}" — ${evtDef.durationDays} day(s), ${enrolled.length} students enrolled`
    );

    // Seed attendance only for completed events
    if (evtDef.status === "completed") {
      for (let day = 1; day <= evtDef.durationDays; day++) {
        for (const student of students.slice(0, enrolled.length)) {
          const status = Math.random() > 0.25 ? "present" : "absent";
          try {
            await EventAttendance.create({
              student: student._id,
              event: event._id,
              day,
              status,
              markedBy: faculty._id,
              source: "manual",
            });
          } catch {
            // skip duplicates on re-run
          }
        }
      }
      console.log(`       → Attendance seeded for all days`);
    }
  }

  console.log("\n─────────────────────────────────────────");
  console.log("  Events Seeded Successfully");
  console.log("─────────────────────────────────────────");
  for (const e of createdEvents) {
    console.log(`  • ${e.title} (${e.durationDays} day) — ${e.status}`);
  }
  console.log(`\n  Faculty: ${faculty.name} (${faculty.email})`);
  console.log(`  Students enrolled: ${students.slice(0, 5).map((s) => s.name).join(", ")} ...`);
  console.log("─────────────────────────────────────────\n");

  await mongoose.disconnect();
}

run().catch((err) => {
  console.error("Seed failed:", err.message);
  process.exit(1);
});
