import { Router } from "express";
import {
  getOrCreateChat,
  sendMessage,
  joinChatRoom,
  getMyChatList,
  resolveChat,
} from "../controllers/issueChatController.js";
import { protect } from "../middleware/auth.js";

const router = Router();
router.use(protect);

// List all chats for the logged-in user (activity log)
router.get("/my", getMyChatList);

// Get / create a chat thread for a verification request
router.get("/:requestId", getOrCreateChat);

// Join the socket room (returns roomName)
router.post("/:requestId/join", joinChatRoom);

// Send a message
router.post("/:requestId/message", sendMessage);

// Resolve the chat (faculty / coordinator only)
router.put("/:requestId/resolve", resolveChat);

export default router;
