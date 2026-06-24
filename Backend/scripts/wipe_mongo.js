import "dotenv/config";
import mongoose from "mongoose";

import User from "../models/User.js";
import Attendance from "../models/Attendance.js";
import Event from "../models/Event.js";
import EventAttendance from "../models/EventAttendance.js";
import VerificationRequest from "../models/VerificationRequest.js";
import Notification from "../models/Notification.js";
import ActivityLog from "../models/ActivityLog.js";

async function main() {
  if (process.env.CONFIRM !== "YES") {
    console.error("Refusing to delete Mongo data. Set CONFIRM=YES to proceed.");
    process.exit(1);
  }

  const uri = process.env.MONGO_URI;
  if (!uri) {
    console.error("MONGO_URI is missing in environment.");
    process.exit(1);
  }

  await mongoose.connect(uri, { serverSelectionTimeoutMS: 5000 });

  const results = await Promise.all([
    User.deleteMany({}),
    Attendance.deleteMany({}),
    Event.deleteMany({}),
    EventAttendance.deleteMany({}),
    VerificationRequest.deleteMany({}),
    Notification.deleteMany({}),
    ActivityLog.deleteMany({}),
  ]);

  const [users, attendance, events, eventAttendance, verificationRequests, notifications, activityLogs] = results;

  console.log("Mongo wipe complete:");
  console.log("- users:", users.deletedCount);
  console.log("- attendance:", attendance.deletedCount);
  console.log("- events:", events.deletedCount);
  console.log("- event_attendance:", eventAttendance.deletedCount);
  console.log("- verification_requests:", verificationRequests.deletedCount);
  console.log("- notifications:", notifications.deletedCount);
  console.log("- activity_logs:", activityLogs.deletedCount);

  await mongoose.disconnect();
}

main().catch(async (err) => {
  console.error("wipe_mongo failed:", err);
  try {
    await mongoose.disconnect();
  } catch {
    // ignore
  }
  process.exit(1);
});
