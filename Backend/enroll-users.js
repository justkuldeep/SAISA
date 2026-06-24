import "dotenv/config";
import mongoose from "mongoose";
import Event from "./models/Event.js";
import User from "./models/User.js";

const TARGET_EMAILS = ["kuldeep@gmail.com"];
const EVENT_TITLES = ["Poetry Evening", "Robo Race", "Hackathon 2025"];

async function run() {
  await mongoose.connect(process.env.MONGO_URI);

  const students = await User.find({ email: { $in: TARGET_EMAILS } }).select("_id email name").lean();
  const events = await Event.find({ title: { $in: EVENT_TITLES } }).select("_id title participants").lean();

  for (const evt of events) {
    const toAdd = students
      .filter((s) => !evt.participants.some((p) => p.toString() === s._id.toString()))
      .map((s) => s._id);

    if (toAdd.length > 0) {
      await Event.updateOne({ _id: evt._id }, { $push: { participants: { $each: toAdd } } });
      console.log(`ENROLLED in "${evt.title}": ${students.filter((s) => toAdd.some((id) => id.equals(s._id))).map((s) => s.name).join(", ")}`);
    } else {
      console.log(`SKIP "${evt.title}" — all already enrolled`);
    }
  }

  console.log("\nDone.");
  await mongoose.disconnect();
}

run().catch((err) => { console.error(err.message); process.exit(1); });
