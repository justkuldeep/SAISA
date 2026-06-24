import mongoose from "mongoose";
import bcrypt from "bcryptjs";

/**
 * User model — one document per human (student, faculty, admin).
 *
 * IMPORTANT (SAISA architecture):
 *  - Permissions now live in the RoleAssignment collection (multi-role RBAC).
 *    A faculty who is ALSO a class coordinator has TWO RoleAssignment docs and
 *    ONE user doc — no duplicate faculty records.
 *  - `userType` is a COARSE partition for query routing only (student/faculty/
 *    admin). Do NOT use it for authorization — resolve RoleAssignment instead.
 *  - The legacy `role` enum is KEPT (deprecated) so existing controllers keep
 *    working during migration. New code must read RoleAssignment.
 *  - Student-specific fields live in the `student` sub-document and reference a
 *    StudentGroup (which derives the Section and the coordinator).
 */

const studentProfileSchema = new mongoose.Schema(
  {
    enrollmentNumber: {
      type: String,
      uppercase: true,
      trim: true,
    },
    groupId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "StudentGroup",
      default: null,
    },
    admissionYear: { type: Number, default: null },
    currentSemester: { type: Number, min: 1, max: 8 },
    parent: {
      name: { type: String, default: "" },
      phone: { type: String, default: "" },
      email: { type: String, default: "" },
    },
  },
  { _id: false }
);

const userSchema = new mongoose.Schema(
  {
    name: {
      type: String,
      required: [true, "Name is required"],
      trim: true,
      maxlength: [100, "Name cannot exceed 100 characters"],
    },
    email: {
      type: String,
      required: [true, "Email is required"],
      unique: true,
      lowercase: true,
      trim: true,
      match: [/^\S+@\S+\.\S+$/, "Invalid email format"],
    },
    password: {
      type: String,
      required: [true, "Password is required"],
      minlength: [6, "Password must be at least 6 characters"],
      select: false,
    },

    // Coarse identity partition (NOT authorization). Authorization = RoleAssignment.
    userType: {
      type: String,
      enum: ["student", "faculty", "admin"],
      // Defaulted from the legacy `role` in a pre-save hook for back-compat.
    },

    // DEPRECATED legacy single-role. Retained so existing controllers/middleware
    // (which read req.user.role) keep functioning until fully migrated to RBAC.
    role: {
      type: String,
      enum: ["student", "eventfaculty", "coordinator"],
      default: "student",
    },

    phone: { type: String, trim: true, default: "" },
    department: { type: String, trim: true, default: "AI & ML" },

    // Top-level enrollmentNumber kept for back-compat with existing data/queries.
    // New writes should populate `student.enrollmentNumber`.
    enrollmentNumber: {
      type: String,
      sparse: true,
      unique: true,
      uppercase: true,
      trim: true,
    },
    semester: { type: Number, min: 1, max: 8 },

    // New student profile block (populated for userType === "student").
    student: {
      type: studentProfileSchema,
      default: undefined,
    },

    isActive: { type: Boolean, default: true },
    deletedAt: { type: Date, default: null }, // soft delete
    profileImage: { type: String, default: "" },
  },
  { timestamps: true }
);

userSchema.pre("save", async function (next) {
  // Derive userType from the legacy role if not explicitly set.
  if (!this.userType && this.role) {
    this.userType =
      this.role === "student"
        ? "student"
        : this.role === "admin"
        ? "admin"
        : "faculty"; // eventfaculty + coordinator both map to faculty
  }

  if (!this.isModified("password")) return next();
  this.password = await bcrypt.hash(this.password, 12);
  next();
});

userSchema.methods.matchPassword = async function (enteredPassword) {
  return await bcrypt.compare(enteredPassword, this.password);
};

userSchema.methods.toSafeObject = function () {
  const obj = this.toObject();
  delete obj.password;
  return obj;
};

userSchema.index({ role: 1 });
userSchema.index({ userType: 1, "student.groupId": 1 });

const User = mongoose.model("User", userSchema);
export default User;
