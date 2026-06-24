import { Server } from "socket.io";
import jwt from "jsonwebtoken";
import User from "../models/User.js";

const initSocket = (httpServer) => {
  const io = new Server(httpServer, {
    cors: {
      origin: (origin, callback) => {
        if (!origin || process.env.NODE_ENV === "development") {
          return callback(null, true);
        }
        if (origin === process.env.CLIENT_URL) return callback(null, true);
        callback(new Error("Not allowed by CORS"));
      },
      methods: ["GET", "POST"],
      credentials: true,
    },
  });

  // ── Auth middleware ──────────────────────────────────────────────────────────
  io.use(async (socket, next) => {
    try {
      const token = socket.handshake.auth?.token;
      if (!token) return next(new Error("Authentication required."));

      const decoded = jwt.verify(token, process.env.JWT_SECRET);
      const user = await User.findById(decoded.id).select("-password");
      if (!user || !user.isActive) return next(new Error("Invalid user."));

      socket.user = user;
      next();
    } catch {
      next(new Error("Invalid token."));
    }
  });

  // ── Connection handler ───────────────────────────────────────────────────────
  io.on("connection", (socket) => {
    const user = socket.user;
    console.log(`Socket connected: ${user.name} [${user.role}]`);

    // Default rooms every user joins
    socket.join(`user_${user._id}`);       // personal room
    socket.join(`student_${user._id}`);    // kept for backward compat
    socket.join(`role_${user.role}`);

    if (user.role === "eventfaculty") {
      socket.join(`faculty_${user._id}`);
      // eventfaculty is also a coordinator — join coordinator broadcast room
      socket.join("role_coordinator");
    }
    if (user.role === "coordinator") {
      socket.join(`coordinator_${user._id}`);
    }

    // ── Issue Chat: join a specific chat room ──────────────────────────────────
    // Client emits: { chatId: "..." }
    // Server joins the socket to room "issue_chat_<chatId>"
    socket.on("issue_chat:join", ({ chatId }) => {
      if (!chatId) return;
      const room = `issue_chat_${chatId}`;
      socket.join(room);
      console.log(`${user.name} joined chat room: ${room}`);
    });

    // ── Issue Chat: leave a room ───────────────────────────────────────────────
    socket.on("issue_chat:leave", ({ chatId }) => {
      if (!chatId) return;
      socket.leave(`issue_chat_${chatId}`);
    });

    // ── Attendance subscribe (coordinator / faculty watching a student) ─────────
    socket.on("attendance:subscribe", ({ studentId }) => {
      if (user.role === "coordinator" || user.role === "eventfaculty") {
        socket.join(`student_${studentId}`);
      }
    });

    // ── Notification read ack ──────────────────────────────────────────────────
    socket.on("notification:mark_read", async ({ id }) => {
      socket.emit("notification:read_confirmed", { id });
    });

    socket.on("disconnect", () => {
      console.log(`Socket disconnected: ${user.name}`);
    });
  });

  return io;
};

export default initSocket;
