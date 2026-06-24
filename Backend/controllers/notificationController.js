import Notification from "../models/Notification.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse } from "../utils/response.js";

export const getMyNotifications = asyncHandler(async (req, res) => {
  const { page = 1, limit = 20, unreadOnly } = req.query;
  const skip = (Number(page) - 1) * Number(limit);

  const filter = { recipient: req.user._id };
  if (unreadOnly === "true") filter.isRead = false;

  const [notifications, total, unreadCount] = await Promise.all([
    Notification.find(filter)
      .sort({ createdAt: -1 })
      .skip(skip)
      .limit(Number(limit))
      .lean(),
    Notification.countDocuments(filter),
    Notification.countDocuments({ recipient: req.user._id, isRead: false }),
  ]);

  return successResponse(res, 200, "Notifications fetched.", {
    notifications,
    unreadCount,
    pagination: { page: Number(page), limit: Number(limit), total },
  });
});

export const markAsRead = asyncHandler(async (req, res) => {
  const { ids } = req.body;

  const filter = { recipient: req.user._id };
  if (ids && Array.isArray(ids) && ids.length > 0) {
    filter._id = { $in: ids };
  }

  await Notification.updateMany(filter, { isRead: true });

  return successResponse(res, 200, "Notifications marked as read.");
});

export const deleteNotification = asyncHandler(async (req, res) => {
  await Notification.findOneAndDelete({
    _id: req.params.id,
    recipient: req.user._id,
  });

  return successResponse(res, 200, "Notification deleted.");
});
