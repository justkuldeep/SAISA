/**
 * Seed faculty-subject assignments for AIML 6th Semester.
 * Run: node scripts/seed_faculty_subjects.js
 */

import "dotenv/config";
import mongoose from "mongoose";
import FacultySubject from "../models/FacultySubject.js";

await mongoose.connect(process.env.MONGO_URI);
console.log("Connected to MongoDB");

// Faculty IDs from the database (confirmed via check_faculty.py)
const ASSIGNMENTS = [
  {
    facultyId: "6a1c66f51fe905bebc56d576", // Dr. Nishant Vijaywargiya
    subject:   "Cloud Computing",
    classType: "theory",
    semester:  6,
    branch:    "AIML",
  },
  {
    facultyId: "6a1c66f51fe905bebc56d57c", // Ms. Smita Marwadi
    subject:   "Computer Network",
    classType: "theory",
    semester:  6,
    branch:    "AIML",
  },
  {
    facultyId: "6a1c66f51fe905bebc56d577", // Ms. Sukrati Agrawal
    subject:   "Minor Project",
    classType: "theory",
    semester:  6,
    branch:    "AIML",
  },
  {
    facultyId: "6a1c66f51fe905bebc56d57b", // Mr. Atish Mishra
    subject:   "Theory of Computation",
    classType: "theory",
    semester:  6,
    branch:    "AIML",
  },
  {
    facultyId: "6a1c66f51fe905bebc56d574", // Dr. Ratnesh Chaturvedi
    subject:   "Image and Video Processing",
    classType: "theory",
    semester:  6,
    branch:    "AIML",
  },
];

let inserted = 0;
let skipped  = 0;

for (const a of ASSIGNMENTS) {
  try {
    await FacultySubject.create({
      faculty:   a.facultyId,
      subject:   a.subject,
      classType: a.classType,
      semester:  a.semester,
      branch:    a.branch,
    });
    console.log(`  ✅ Assigned: ${a.subject} → faculty ${a.facultyId}`);
    inserted++;
  } catch (err) {
    if (err.code === 11000) {
      console.log(`  ⚠️  Already exists: ${a.subject} → ${a.facultyId}`);
      skipped++;
    } else {
      console.error(`  ❌ Error for ${a.subject}:`, err.message);
    }
  }
}

console.log(`\nDone. Inserted: ${inserted}, Skipped (already exist): ${skipped}`);
await mongoose.disconnect();
