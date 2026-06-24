import "dotenv/config";
import mongoose from "mongoose";
import bcrypt from "bcryptjs";
import User from "./models/User.js";

const USERS = [
  {
    name: "Kuldeep Soni",
    email: "kuldeep@gmail.com",
    password: "Kuldeep@123",
    role: "student",
    enrollmentNumber: "AIML2024001",
    department: "AI & ML",
    semester: 6,
    isActive: true,
  },
  {
    name: "Smita Marwadi",
    email: "smita@gmail.com",
    password: "Smita@123",
    role: "eventfaculty",
    department: "AI & ML",
    isActive: true,
  },
  {
    name: "Sukratu Agarwal",
    email: "sukrati@gmail.com",
    password: "Sukrati@123",
    role: "coordinator",
    department: "AI & ML",
    isActive: true,
  },
];

async function run() {
  await mongoose.connect(process.env.MONGO_URI);
  console.log("Connected:", process.env.MONGO_URI, "\n");

  for (const u of USERS) {
    const existing = await User.findOne({ email: u.email });
    if (existing) {
      console.log(`SKIP   ${u.email}  (already exists, role: ${existing.role})`);
      continue;
    }
    const hashed = await bcrypt.hash(u.password, 12);
    const doc = await User.create({ ...u, password: hashed });
    console.log(`INSERT ${doc.email}  →  ${doc.role}  (id: ${doc._id})`);
  }

  console.log("\nDone.");
  await mongoose.disconnect();
}

run().catch((err) => {
  console.error("Error:", err.message);
  process.exit(1);
});
