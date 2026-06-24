/**
 * seed-dazzle-events.js
 * Creates "Dance Practise for Dazzle" (05-May-2026) and
 * "Speech Practise for Dazzle" (07-May-2026), enrolls 12 students each,
 * and seeds attendance with 4-5 absentees per event.
 * Safe to re-run — skips events that already exist.
 */
import "dotenv/config";
import mongoose from "mongoose";
import Event from "./models/Event.js";
import User from "./models/User.js";
import EventAttendance from "./models/EventAttendance.js";

const EVENTS = [
  {
    title: "Dance Practise for Dazzle",
    description:
      "Practice session for the Dazzle cultural fest dance performance. Students selected for the troupe rehearse choreography and stage formations.",
    venue: "Auditorium, Block A",
    date: new Date("2026-05-05T10:00:00.000Z"),
    durationDays: 1,
    status: "completed",
    absentCount: 4,
  },
  {
    title: "Speech Practise for Dazzle",
    description:
      "Preparatory session for the Dazzle fest public speaking segment. Participants rehearse speeches, debates, and stage presence.",
    venue: "Seminar Hall, Block C",
    date: new Date("2026-05-07T10:00:00.000Z"),
    durationDays: 1,
    status: "completed",
    absentCount: 5,
  },
];

async function run() {
  await mongoose.connect(process.env.MONGO_URI);
  console.log("Connected.\n");

  const faculty = await User.findOne({ email: "smita@gmail.com", role: "eventfaculty" }).lean();
  if (!faculty) {
    console.error("Faculty smita@gmail.com not found. Run insert-users.js first.");
    process.exit(1);
  }

  // Fetch all active students — need at least 12
  const allStudents = await User.find({ role: "student", isActive: true })
    .select("_id name enrollmentNumber")
    .lean();

  if (allStudents.length < 12) {
    console.error(`Only ${allStudents.length} students found. Need at least 12.`);
    process.exit(1);
  }

  // Always pick the first 12 students (deterministic — includes Kuldeep)
  const cohort = allStudents.slice(0, 12);

  for (const evtDef of EVENTS) {
    const existing = await Event.findOne({ title: evtDef.title });
    if (existing) {
      console.log(`SKIP   "${evtDef.title}" — already exists (id: ${existing._id})`);
      continue;
    }

    const enrolled = cohort.map((s) => s._id);

    const event = await Event.create({
      title: evtDef.title,
      description: evtDef.description,
      venue: evtDef.venue,
      date: evtDef.date,
      durationDays: evtDef.durationDays,
      status: evtDef.status,
      createdBy: faculty._id,
      assignedFaculty: faculty._id,
      participants: enrolled,
      attendanceMarked: true,
    });

    console.log(`INSERT "${evtDef.title}" — ${enrolled.length} students enrolled`);

    // Pick absentCount students to mark absent (spread evenly, not just the first ones)
    const absentIndexes = new Set();
    // Distribute absentees: pick every ~3rd student to spread them out
    const step = Math.floor(12 / evtDef.absentCount);
    for (let i = 0; i < evtDef.absentCount; i++) {
      absentIndexes.add((i * step + 2) % 12); // offset by 2 so Kuldeep (index 0) stays present
    }

    let presentCount = 0;
    let absentCount = 0;

    for (let idx = 0; idx < cohort.length; idx++) {
      const student = cohort[idx];
      const status = absentIndexes.has(idx) ? "absent" : "present";

      try {
        await EventAttendance.create({
          student: student._id,
          event: event._id,
          day: 1,
          status,
          markedBy: faculty._id,
          source: "manual",
        });
        status === "present" ? presentCount++ : absentCount++;
      } catch (err) {
        console.warn(`  WARN duplicate for ${student.name}: ${err.message}`);
      }
    }

    console.log(
      `       → Attendance: ${presentCount} present, ${absentCount} absent`
    );
    console.log(
      `       → Absent students: ${cohort
        .filter((_, i) => absentIndexes.has(i))
        .map((s) => s.name)
        .join(", ")}`
    );
  }

  console.log("\n─────────────────────────────────────────");
  console.log("  Dazzle Events Seeded Successfully");
  console.log("─────────────────────────────────────────");
  console.log(`  Faculty: ${faculty.name} (${faculty.email})`);
  console.log(`  Students (12): ${cohort.map((s) => s.name).join(", ")}`);
  console.log("─────────────────────────────────────────\n");

  await mongoose.disconnect();
}

run().catch((err) => {
  console.error("Seed failed:", err.message);
  process.exit(1);
});
