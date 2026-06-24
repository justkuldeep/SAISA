/**
 * StudentGroup model — the coordinator's "half" of a classroom.
 *
 * Each classroom (Section) has ~2 coordinators, each owning ~38-40 students.
 * That ownership is modeled as a StudentGroup the coordinator is bound to.
 *
 *   Section A1 ─┬─ StudentGroup "A1-G1" (coordinator: Faculty X)
 *               └─ StudentGroup "A1-G2" (coordinator: Faculty Y)
 *
 * A student belongs to exactly ONE group (users.student.groupId); the section
 * is derived from the group. This replaces brittle enrollment-range logic —
 * the range survives only as `rollRangeHint`, used ONCE during import.
 *
 * `coordinatorId` here is a denormalized convenience for fast reads; the
 * authoritative coordinator grant lives in RoleAssignment
 * (role: "class_coordinator", scope: { type: "group", groupId }).
 */

import mongoose from "mongoose";

const studentGroupSchema = new mongoose.Schema(
  {
    sectionId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Section",
      required: true,
    },
    label: {
      type: String,
      required: true,
      trim: true, // "A1 - Group 1"
    },
    coordinatorId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      default: null, // convenience; source of truth = RoleAssignment
    },
    // Import seed ONLY — never queried at runtime to resolve membership.
    rollRangeHint: {
      from: { type: String, default: "" },
      to: { type: String, default: "" },
    },
    memberCount: {
      type: Number,
      default: 0,
    },
    isActive: {
      type: Boolean,
      default: true,
    },
    deletedAt: {
      type: Date,
      default: null,
    },
  },
  { timestamps: true }
);

studentGroupSchema.index({ sectionId: 1 });
studentGroupSchema.index({ coordinatorId: 1 });

const StudentGroup = mongoose.model("StudentGroup", studentGroupSchema);
export default StudentGroup;
