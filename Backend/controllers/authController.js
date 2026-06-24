import jwt from "jsonwebtoken";
import { validationResult } from "express-validator";
import User from "../models/User.js";
import ActivityLog from "../models/ActivityLog.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";

const generateToken = (id) =>
  jwt.sign({ id }, process.env.JWT_SECRET, {
    expiresIn: process.env.JWT_EXPIRES_IN,
  });

export const register = asyncHandler(async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) {
    return errorResponse(res, 400, "Validation failed", errors.array());
  }

  const { name, email, password, role, enrollmentNumber, department, semester } = req.body;

  const existing = await User.findOne({ email });
  if (existing) {
    return errorResponse(res, 400, "Email already registered.");
  }

  if (role === "student") {
    if (!enrollmentNumber) {
      return errorResponse(res, 400, "Enrollment number is required for students.");
    }
    const enrollExists = await User.findOne({ enrollmentNumber: enrollmentNumber.toUpperCase() });
    if (enrollExists) {
      return errorResponse(res, 400, "Enrollment number already registered.");
    }
  }

  const userData = { name, email, password, role, department };
  if (role === "student") {
    userData.enrollmentNumber = enrollmentNumber.toUpperCase();
    userData.semester = semester || 1;
  }

  const user = await User.create(userData);

  await ActivityLog.create({
    performedBy: user._id,
    action: "USER_REGISTERED",
    targetType: "User",
    targetId: user._id,
    metadata: { role, email },
    ipAddress: req.ip,
  });

  const token = generateToken(user._id);

  return successResponse(res, 201, "Registration successful!", {
    token,
    user: user.toSafeObject(),
  });
});

export const login = asyncHandler(async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) {
    return errorResponse(res, 400, "Validation failed", errors.array());
  }

  const { email, password, role } = req.body;

  const user = await User.findOne({ email, role }).select("+password");
  if (!user) {
    return errorResponse(res, 401, "Invalid credentials or role mismatch.");
  }

  if (!user.isActive) {
    return errorResponse(res, 403, "Account has been deactivated.");
  }

  const isMatch = await user.matchPassword(password);
  if (!isMatch) {
    return errorResponse(res, 401, "Invalid credentials or role mismatch.");
  }

  await ActivityLog.create({
    performedBy: user._id,
    action: "USER_LOGIN",
    targetType: "User",
    targetId: user._id,
    metadata: { role },
    ipAddress: req.ip,
  });

  const token = generateToken(user._id);

  return successResponse(res, 200, "Login successful!", {
    token,
    user: user.toSafeObject(),
  });
});

export const getMe = asyncHandler(async (req, res) => {
  return successResponse(res, 200, "User profile fetched.", { user: req.user });
});
