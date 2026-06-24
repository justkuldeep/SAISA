import "dotenv/config";
import mongoose from "mongoose";
import User from "./models/User.js";
import Attendance from "./models/Attendance.js";
import EventAttendance from "./models/EventAttendance.js";

async function run() {
  try {
    await mongoose.connect(process.env.MONGO_URI);

    const students = await User.find({ role: "student" }).lean();
    const studentsWithStats = [];

    for (const student of students) {
      const classStats = await Attendance.aggregate([
        { $match: { student: student._id, type: "class" } },
        {
          $group: {
            _id: "$status",
            count: { $sum: 1 }
          }
        }
      ]);

      let classTotal = 0;
      let classPresent = 0;
      let classAbsent = 0;
      let classLate = 0;

      classStats.forEach(s => {
        if (s._id === "present") classPresent += s.count;
        else if (s._id === "late") classLate += s.count;
        else if (s._id === "absent") classAbsent += s.count;
      });
      classTotal = classPresent + classLate + classAbsent;

      const activityStats = await EventAttendance.aggregate([
        { $match: { student: student._id } },
        {
          $group: {
            _id: "$status",
            count: { $sum: 1 }
          }
        }
      ]);

      let actTotal = 0;
      let actPresent = 0;
      let actAbsent = 0;

      activityStats.forEach(s => {
        if (s._id === "present") actPresent += s.count;
        else if (s._id === "absent") actAbsent += s.count;
      });
      actTotal = actPresent + actAbsent;

      const grandTotal = classTotal + actTotal;
      const grandPresent = classPresent + classLate + actPresent;
      const overallPct = grandTotal > 0 ? Math.round((grandPresent / grandTotal) * 100) : 0;
      const classPct = classTotal > 0 ? Math.round(((classPresent + classLate) / classTotal) * 100) : 0;
      const actPct = actTotal > 0 ? Math.round((actPresent / actTotal) * 100) : 0;

      const totalAbsents = classAbsent + actAbsent;

      if (classTotal > 0) {
        studentsWithStats.push({
          name: student.name,
          email: student.email,
          enrollmentNumber: student.enrollmentNumber || "N/A",
          classPct,
          classPresent: classPresent + classLate,
          classTotal,
          classAbsent,
          actPct,
          actPresent,
          actTotal,
          actAbsent,
          overallPct,
          totalAbsents
        });
      }
    }

    // Sort by overallPct ascending (worst attendance first)
    const issueStudents = studentsWithStats
      .filter(s => s.totalAbsents > 0)
      .sort((a, b) => a.overallPct - b.overallPct);

    console.log(JSON.stringify(issueStudents.slice(0, 4), null, 2));

    await mongoose.disconnect();
  } catch (err) {
    console.error(err);
  }
}

run();
