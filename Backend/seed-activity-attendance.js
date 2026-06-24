/**
 * Seeds EventAttendance for Kuldeep (kuldeep@gmail.com) in Poetry Evening (completed).
 * Safe to re-run — uses upsert.
 */
import "dotenv/config";
import mongoose from "mongoose";
import Event from "./models/Event.js";
import EventAttendance from "./models/EventAttendance.js";
import User from "./models/User.js";

async function run() {
  await mongoose.connect(process.env.MONGO_URI);

  const kuldeep = await User.findOne({ email: "kuldeep@gmail.com" }).lean();
  const smita = await User.findOne({ email: "smita@gmail.com" }).lean();

  if (!kuldeep || !smita) {
    console.error("Users not found. Run insert-users.js first.");
    process.exit(1);
  }

  const events = await Event.find({ title: { $in: ["Poetry Evening", "Robo Race", "Hackathon 2025"] } }).lean();

  for (const evt of events) {
    const days = evt.durationDays || 1;
    // Only seed for completed events; upcoming ones intentionally have no records
    if (evt.status !== "completed") {
      console.log(`SKIP  "${evt.title}" (${evt.status}) — no pre-seeded attendance for upcoming events`);
      continue;
    }

    for (let day = 1; day <= days; day++) {
      await EventAttendance.findOneAndUpdate(
        { student: kuldeep._id, event: evt._id, day },
        { status: "present", markedBy: smita._id, source: "manual" },
        { upsert: true, new: true }
      );
    }
    console.log(`SEEDED "${evt.title}" — ${days} day(s) as present for ${kuldeep.name}`);
  }

  console.log("\nDone.");
  await mongoose.disconnect();
}

run().catch((e) => { console.error(e.message); process.exit(1); });
