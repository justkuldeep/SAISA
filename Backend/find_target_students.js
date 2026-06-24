import "dotenv/config";
import mongoose from "mongoose";
import User from "./models/User.js";
import Event from "./models/Event.js";
import EventAttendance from "./models/EventAttendance.js";

async function run() {
  try {
    await mongoose.connect(process.env.MONGO_URI);
    console.log("Connected to MongoDB.");

    const students = await User.find({ role: "student" }).lean();
    console.log(`Found total ${students.length} students.`);

    // Filter students by enrollment range: 0818CL231001 to 0818CL231039
    const targetStudents = students.filter(s => {
      const enroll = s.enrollmentNumber;
      if (!enroll) return false;
      const match = enroll.toUpperCase().match(/^0818CL231(\d{3})$/);
      if (match) {
        const num = parseInt(match[1], 10);
        return num >= 1 && num <= 39;
      }
      return false;
    });

    console.log(`Found ${targetStudents.length} students in enrollment range 0818CL231001 - 0818CL231039.`);

    const completedEvents = await Event.find({ status: "completed" }).lean();
    console.log(`Found ${completedEvents.length} completed events.`);

    const results = [];

    for (const student of targetStudents) {
      for (const evt of completedEvents) {
        // Check if student is participant
        const isParticipant = evt.participants.some(pId => pId.toString() === student._id.toString());
        if (isParticipant) {
          // Check EventAttendance records for absent status
          const absents = await EventAttendance.find({
            student: student._id,
            event: evt._id,
            status: "absent"
          }).lean();

          if (absents.length > 0) {
            results.push({
              name: student.name,
              email: student.email,
              enrollmentNumber: student.enrollmentNumber,
              password: "student@123", // default password used in seeder
              activityTitle: evt.title,
              absentDays: absents.map(a => a.day)
            });
          }
        }
      }
    }

    if (results.length > 0) {
      console.log("SUCCESS_MATCHES:");
      console.log(JSON.stringify(results, null, 2));
    } else {
      console.log("No students found in that range with completed event absences. Assigning randomly...");

      // Let's pick 3 target students and 1 completed event
      const selectedStudents = targetStudents.slice(0, 3);
      const selectedEvent = completedEvents[0]; // e.g. Tech Fest

      if (!selectedEvent || selectedStudents.length === 0) {
        console.log("Error: No completed events or target students available.");
        await mongoose.disconnect();
        return;
      }

      // Make sure the event has durationDays
      const days = selectedEvent.durationDays || 1;

      // Update event participants list to include these students
      const participantIds = selectedEvent.participants.map(id => id.toString());
      
      const newParticipants = [...selectedEvent.participants];
      for (const s of selectedStudents) {
        if (!participantIds.includes(s._id.toString())) {
          newParticipants.push(s._id);
        }
      }

      await Event.updateOne(
        { _id: selectedEvent._id },
        { $set: { participants: newParticipants } }
      );

      // Add absent records in EventAttendance for day 1
      for (const s of selectedStudents) {
        await EventAttendance.findOneAndUpdate(
          { student: s._id, event: selectedEvent._id, day: 1 },
          { status: "absent", markedBy: selectedEvent.createdBy, source: "manual" },
          { upsert: true, new: true }
        );

        results.push({
          name: s.name,
          email: s.email,
          enrollmentNumber: s.enrollmentNumber,
          password: "student@123",
          activityTitle: selectedEvent.title,
          absentDays: [1]
        });
      }

      console.log("SUCCESS_MATCHES (ASSIGNED):");
      console.log(JSON.stringify(results, null, 2));
    }

    await mongoose.disconnect();
  } catch (err) {
    console.error(err);
  }
}

run();
