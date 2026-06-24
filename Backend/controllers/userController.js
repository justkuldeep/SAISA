import User from "../models/User.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";

export const getStudents = asyncHandler(async (req, res) => {
  const { semester, search, page = 1, limit = 50 } = req.query;
  const skip = (Number(page) - 1) * Number(limit);

  const filter = { role: "student", isActive: true };
  if (semester) filter.semester = Number(semester);
  if (search) {
    filter.$or = [
      { name: { $regex: search, $options: "i" } },
      { email: { $regex: search, $options: "i" } },
      { enrollmentNumber: { $regex: search, $options: "i" } },
    ];
  }

  const [students, total] = await Promise.all([
    User.find(filter)
      .sort({ name: 1 })
      .skip(skip)
      .limit(Number(limit))
      .select("name email enrollmentNumber semester department createdAt")
      .lean(),
    User.countDocuments(filter),
  ]);

  return successResponse(res, 200, "Students fetched.", {
    students,
    pagination: { page: Number(page), limit: Number(limit), total },
  });
});

export const getStudentById = asyncHandler(async (req, res) => {
  const student = await User.findOne({ _id: req.params.id, role: "student" })
    .select("-password")
    .lean();

  if (!student) return errorResponse(res, 404, "Student not found.");

  return successResponse(res, 200, "Student fetched.", { student });
});

export const updateProfile = asyncHandler(async (req, res) => {
  const allowed = ["name", "department", "semester", "profileImage"];
  const updates = {};
  allowed.forEach((f) => {
    if (req.body[f] !== undefined) updates[f] = req.body[f];
  });

  const user = await User.findByIdAndUpdate(req.user._id, updates, {
    new: true,
    runValidators: true,
  }).select("-password");

  return successResponse(res, 200, "Profile updated.", { user });
});
