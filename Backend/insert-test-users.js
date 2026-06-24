/**
 * insert-test-users.js
 * Creates 3 test accounts (student / eventfaculty / coordinator).
 * Passes plain-text passwords to User.create() so the pre-save hook
 * hashes them exactly once. Safe to re-run — skips if email exists.
 */
import "dotenv/config";
import mongoose from "mongoose";
import User from "./models/User.js";

const TEST_USERS = [
  {
    name: "Test Student",
    email: "teststudent@saisa.com",
    password: "student@123",
    role: "student",
    enrollmentNumber: "AIML2024TEST1",
    department: "AI & ML",
    semester: 6,
    isActive: true,
  },
  {
    name: "Test Event Faculty",
    email: "testeventf@saisa.com",
    password: "eventf@123",
    role: "eventfaculty",
    department: "AI & ML",
    isActive: true,
  },
  {
    name: "Test Class Coordinator",
    email: "testcoord@saisa.com",
    password: "classcoord@123",
    role: "coordinator",
    department: "AI & ML",
    isActive: true,
  },
];

async function run() {
  await mongoose.connect(process.env.MONGO_URI);
  console.log("Connected.\n");

  for (const u of TEST_USERS) {
    const existing = await User.findOne({ email: u.email });
    if (existing) {
      console.log(`SKIP   ${u.email}  (already exists, role: ${existing.role})`);
      continue;
    }

    // Let the pre-save hook hash the password — do NOT pre-hash here
    const doc = await User.create(u);
    console.log(`INSERT ${doc.email}  →  ${doc.role}  (id: ${doc._id})`);
  }

  console.log("\n─────────────────────────────────────────");
  console.log("  Test Credentials");
  console.log("─────────────────────────────────────────");
  console.log("  Student     : teststudent@saisa.com  /  student@123");
  console.log("  Event Fac.  : testeventf@saisa.com   /  eventf@123");
  console.log("  Coordinator : testcoord@saisa.com    /  classcoord@123");
  console.log("─────────────────────────────────────────\n");

  await mongoose.disconnect();
}

run().catch((err) => {
  console.error("Error:", err.message);
  process.exit(1);
});
