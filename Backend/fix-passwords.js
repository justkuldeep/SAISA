import "dotenv/config";
import mongoose from "mongoose";
import bcrypt from "bcryptjs";
import User from "./models/User.js";

// Plain-text passwords — hash once here, write directly (bypasses pre-save hook)
const FIXES = [
  { email: "kuldeep@gmail.com",                       password: "Kuldeep@123"  },
  { email: "smita@gmail.com",                         password: "Smita@123"    },
  { email: "sukrati@gmail.com",                       password: "Sukrati@123"  },
  // seed.js coordinator & faculty (double-hashed by seed.js)
  { email: "priya.sharma@indoreinstitute.com",        password: "coord@123"    },
  { email: "rajesh.kumar@indoreinstitute.com",        password: "faculty@123"  },
  { email: "anita.verma@indoreinstitute.com",         password: "faculty@123"  },
  // Seeded students (double-hashed by seed.js — fixing to student@123)
  { email: "kuldeep.soni@indoreinstitute.com",        password: "student@123"  },
  { email: "krishna.kavishwar@indoreinstitute.com",   password: "student@123"  },
  { email: "deepanshu.gupta@indoreinstitute.com",     password: "student@123"  },
  { email: "priya.patel@indoreinstitute.com",         password: "student@123"  },
  { email: "rahul.verma@indoreinstitute.com",         password: "student@123"  },
  { email: "anjali.singh@indoreinstitute.com",        password: "student@123"  },
  { email: "amit.kumar@indoreinstitute.com",          password: "student@123"  },
  { email: "pooja.joshi@indoreinstitute.com",         password: "student@123"  },
  { email: "vikash.yadav@indoreinstitute.com",        password: "student@123"  },
  { email: "neha.mishra@indoreinstitute.com",         password: "student@123"  },
  { email: "rohit.malhotra@indoreinstitute.com",      password: "student@123"  },
  { email: "sakshi.tiwari@indoreinstitute.com",       password: "student@123"  },
  { email: "mohit.chauhan@indoreinstitute.com",       password: "student@123"  },
  { email: "riya.sharma@indoreinstitute.com",         password: "student@123"  },
  { email: "arjun.tomar@indoreinstitute.com",         password: "student@123"  },
];

async function run() {
  await mongoose.connect(process.env.MONGO_URI);
  console.log("Connected:", process.env.MONGO_URI, "\n");

  for (const { email, password } of FIXES) {
    const hashed = await bcrypt.hash(password, 12); // single hash
    const res = await User.updateOne({ email }, { $set: { password: hashed } });
    if (res.matchedCount === 0) {
      console.log(`NOT FOUND  ${email}`);
    } else {
      console.log(`FIXED      ${email}  →  password reset to plain-text version`);
    }
  }

  console.log("\nAll passwords corrected. Login should work now.");
  await mongoose.disconnect();
}

run().catch((err) => {
  console.error("Error:", err.message);
  process.exit(1);
});
