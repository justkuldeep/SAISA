/**
 * Adds practical-type attendance records for Kuldeep (kuldeep@gmail.com)
 * and updates existing class records to have classType="theory".
 * Safe to re-run — uses upsert / updateMany.
 */
import "dotenv/config";
import mongoose from "mongoose";
import Attendance from "./models/Attendance.js";
import User from "./models/User.js";

const PRACTICAL_SUBJECTS = [
  "Computer Networks Lab",
  "DBMS Lab",
  "Machine Learning Lab",
];

function daysAgo(n) {
  const d = new Date();
  d.setDate(d.getDate() - n);
  d.setHours(14, 0, 0, 0); // afternoon slot
  return d;
}

async function run() {
  await mongoose.connect(process.env.MONGO_URI);

  const kuldeep = await User.findOne({ email: "kuldeep@gmail.com" }).lean();
  const coordinator = await User.findOne({ role: "coordinator" }).lean();

  if (!kuldeep || !coordinator) {
    console.error("Required users not found.");
    process.exit(1);
  }

  // Mark all existing class records for Kuldeep as "theory"
  const updated = await Attendance.updateMany(
    { student: kuldeep._id, type: "class", classType: { $exists: false } },
    { $set: { classType: "theory" } }
  );
  console.log(`Updated ${updated.modifiedCount} existing records → classType: theory`);

  // Create practical records for last 30 weekdays
  let created = 0;
  const weekdays = [];
  for (let i = 42; i >= 1; i--) {
    const d = new Date();
    d.setDate(d.getDate() - i);
    if (d.getDay() !== 0 && d.getDay() !== 6) weekdays.push(i);
  }

  // Each weekday: 1–2 practical subjects have class
  for (const day of weekdays) {
    const subjectsToday = PRACTICAL_SUBJECTS.filter(() => Math.random() > 0.4);
    for (const subject of subjectsToday) {
      const existing = await Attendance.findOne({
        student: kuldeep._id,
        subject,
        date: {
          $gte: new Date(daysAgo(day).setHours(0, 0, 0, 0)),
          $lte: new Date(daysAgo(day).setHours(23, 59, 59, 999)),
        },
      });
      if (existing) continue;

      const r = Math.random();
      const status = r < 0.82 ? "present" : r < 0.92 ? "absent" : "late";

      await Attendance.create({
        student: kuldeep._id,
        markedBy: coordinator._id,
        type: "class",
        classType: "practical",
        subject,
        date: daysAgo(day),
        status,
        semester: kuldeep.semester || 6,
      });
      created++;
    }
  }

  console.log(`Created ${created} practical attendance records for ${kuldeep.name}`);
  console.log("\nDone.");
  await mongoose.disconnect();
}

run().catch((e) => { console.error(e.message); process.exit(1); });
