import IssueChat from "../models/IssueChat.js";
import VerificationRequest from "../models/VerificationRequest.js";
import EventModel from "../models/Event.js";
import User from "../models/User.js";
import asyncHandler from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";

// ── Access control ────────────────────────────────────────────────────────────
// Returns true if userId is allowed to access this chat.
// Rules:
//   • The student who raised the request
//   • The faculty stored on the chat (createdBy / assignedFaculty of the event)
//   • Any eventfaculty who is createdBy or assignedFaculty of the event
//   • The student's classCoordinator
//   • Any coordinator role user
//   • Any eventfaculty user (dual-role: also acts as coordinator)
async function canAccess(chat, userId, userRole) {
  const id = userId.toString();

  if (chat.student.toString() === id) return true;
  if (chat.faculty.toString() === id) return true;
  if (chat.classCoordinator && chat.classCoordinator.toString() === id) return true;
  // Both coordinator and eventfaculty have coordinator-level access
  if (userRole === "coordinator" || userRole === "eventfaculty") return true;

  return false;
}

// ── Resolve faculty + coordinator for a verification request ──────────────────
async function resolveParticipants(vr) {
  const facultyId =
    vr.event.assignedFaculty?.toString() ||
    vr.event.createdBy?.toString();

  const studentDoc = await User.findById(vr.student._id ?? vr.student)
    .select("classCoordinator")
    .lean();
  const ccId = studentDoc?.classCoordinator?._id ?? null;

  return { facultyId, ccId };
}

// ── GET /issue-chat/:requestId ────────────────────────────────────────────────
export const getOrCreateChat = asyncHandler(async (req, res) => {
  const { requestId } = req.params;
  const user = req.user;

  const vr = await VerificationRequest.findById(requestId)
    .populate("student", "name")
    .populate("event",   "title createdBy assignedFaculty")
    .lean();
  if (!vr) return errorResponse(res, 404, "Verification request not found.");

  const { facultyId, ccId } = await resolveParticipants(vr);

  // Build allowed list: student + faculty + coordinator
  const allowedIds = [
    vr.student._id.toString(),
    facultyId,
    ccId?.toString(),
  ].filter(Boolean);

  // Also allow any eventfaculty who owns the event
  const isEventFaculty =
    user.role === "eventfaculty" &&
    (vr.event.createdBy?.toString() === user._id.toString() ||
      vr.event.assignedFaculty?.toString() === user._id.toString());

  // Both coordinator and eventfaculty (dual-role) can access all chats
  const isCoordinator = user.role === "coordinator" || user.role === "eventfaculty";

  if (!allowedIds.includes(user._id.toString()) && !isEventFaculty && !isCoordinator) {
    return errorResponse(res, 403, "You are not authorised to view this chat.");
  }

  // Find or create
  let chat = await IssueChat.findOne({ verificationRequest: requestId })
    .populate("messages.sender", "name role")
    .lean();

  if (!chat) {
    const created = await IssueChat.create({
      verificationRequest: requestId,
      student:            vr.student._id,
      faculty:            facultyId,
      classCoordinator:   ccId,
      event:              vr.event._id,
      day:                vr.day,
      messages:           [],
      resolved:           false,
    });
    chat = await IssueChat.findById(created._id)
      .populate("messages.sender", "name role")
      .lean();
  }

  // Mark all messages as read by this user
  await IssueChat.updateOne(
    { _id: chat._id },
    { $addToSet: { "messages.$[].readBy": user._id } }
  );

  return successResponse(res, 200, "Chat fetched.", {
    chat: {
      _id:                 chat._id,
      verificationRequest: requestId,
      event:               { _id: vr.event._id, title: vr.event.title },
      day:                 vr.day,
      student:             { _id: vr.student._id, name: vr.student.name },
      resolved:            chat.resolved,
      messages:            chat.messages,
    },
  });
});

// ── POST /issue-chat/:requestId/message ──────────────────────────────────────
export const sendMessage = asyncHandler(async (req, res) => {
  const { requestId } = req.params;
  const { text } = req.body;
  const user = req.user;

  if (!text?.trim()) return errorResponse(res, 400, "Message text is required.");

  let chat = await IssueChat.findOne({ verificationRequest: requestId });

  if (!chat) {
    const vr = await VerificationRequest.findById(requestId)
      .populate("event", "createdBy assignedFaculty")
      .lean();
    if (!vr) return errorResponse(res, 404, "Verification request not found.");

    const { facultyId, ccId } = await resolveParticipants(vr);
    chat = await IssueChat.create({
      verificationRequest: requestId,
      student:            vr.student,
      faculty:            facultyId,
      classCoordinator:   ccId,
      event:              vr.event._id,
      day:                vr.day,
      messages:           [],
      resolved:           false,
    });
  }

  if (!(await canAccess(chat, user._id, user.role))) {
    return errorResponse(res, 403, "You are not authorised to send messages here.");
  }
  if (chat.resolved) {
    return errorResponse(res, 400, "This issue has been resolved. Chat is closed.");
  }

  const message = {
    sender:     user._id,
    senderName: user.name,
    senderRole: user.role,
    text:       text.trim(),
    readBy:     [user._id],
  };

  await IssueChat.updateOne({ _id: chat._id }, { $push: { messages: message } });

  const updated = await IssueChat.findById(chat._id).select("messages").lean();
  const saved   = updated.messages[updated.messages.length - 1];

  // Real-time emit
  const io = req.app.get("io");
  if (io) {
    io.to(`issue_chat_${chat._id}`).emit("issue_chat:message", {
      chatId:  chat._id.toString(),
      message: {
        _id:        saved._id,
        sender:     { _id: user._id, name: user.name, role: user.role },
        senderName: user.name,
        senderRole: user.role,
        text:       saved.text,
        readBy:     saved.readBy,
        createdAt:  saved.createdAt,
      },
    });
  }

  return successResponse(res, 201, "Message sent.", { message: saved });
});

// ── POST /issue-chat/:requestId/join ─────────────────────────────────────────
export const joinChatRoom = asyncHandler(async (req, res) => {
  const { requestId } = req.params;
  const user = req.user;

  const chat = await IssueChat.findOne({ verificationRequest: requestId })
    .select("_id student faculty classCoordinator event resolved")
    .lean();
  if (!chat) return errorResponse(res, 404, "Chat not found.");

  if (!(await canAccess(chat, user._id, user.role))) {
    return errorResponse(res, 403, "Not authorised.");
  }

  return successResponse(res, 200, "Room info.", {
    roomName: `issue_chat_${chat._id}`,
    chatId:   chat._id.toString(),
    resolved: chat.resolved,
  });
});

// ── GET /issue-chat/my ───────────────────────────────────────────────────────
export const getMyChatList = asyncHandler(async (req, res) => {
  const user = req.user;
  let filter = {};

  if (user.role === "student") {
    filter = { student: user._id };
  } else if (user.role === "eventfaculty") {
    // eventfaculty is dual-role: sees chats for their events AND as classCoordinator
    const myEvents = await EventModel.find({
      $or: [{ createdBy: user._id }, { assignedFaculty: user._id }],
    }).select("_id").lean();
    const eventIds = myEvents.map((e) => e._id);
    filter = {
      $or: [
        { event: { $in: eventIds } },          // faculty role — own events
        { classCoordinator: user._id },          // coordinator role — assigned as CC
      ],
    };
  } else if (user.role === "coordinator") {
    filter = { classCoordinator: user._id };
  } else {
    return errorResponse(res, 403, "Not authorised.");
  }

  const chats = await IssueChat.find(filter)
    .populate("verificationRequest", "status day reason")
    .populate("student",  "name enrollmentNumber")
    .populate("faculty",  "name")
    .populate("event",    "title date")
    .sort({ updatedAt: -1 })
    .lean();

  const result = chats.map((c) => {
    const unread = c.messages.filter(
      (m) => !m.readBy.map((id) => id.toString()).includes(user._id.toString())
    ).length;
    return {
      _id:                 c._id,
      verificationRequest: c.verificationRequest,
      event:               c.event,
      student:             c.student,
      faculty:             c.faculty,
      day:                 c.day,
      resolved:            c.resolved,
      lastMessage:         c.messages.length > 0
        ? c.messages[c.messages.length - 1]
        : null,
      messageCount:        c.messages.length,
      unreadCount:         unread,
      updatedAt:           c.updatedAt,
    };
  });

  return successResponse(res, 200, "Chat list fetched.", { chats: result });
});

// ── PUT /issue-chat/:requestId/resolve ───────────────────────────────────────
export const resolveChat = asyncHandler(async (req, res) => {
  const { requestId } = req.params;
  const user = req.user;

  const chat = await IssueChat.findOne({ verificationRequest: requestId });
  if (!chat) return errorResponse(res, 404, "Chat not found.");

  if (!(await canAccess(chat, user._id, user.role))) {
    return errorResponse(res, 403, "Not authorised.");
  }
  if (user.role === "student") {
    return errorResponse(res, 403, "Only faculty or coordinator can resolve a chat.");
  }

  chat.resolved = true;
  await chat.save();

  const io = req.app.get("io");
  if (io) {
    io.to(`issue_chat_${chat._id}`).emit("issue_chat:resolved", {
      chatId: chat._id.toString(),
    });
  }

  return successResponse(res, 200, "Chat resolved.", {});
});
