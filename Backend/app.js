import "dotenv/config";
import express from "express";
import { createServer } from "http";
import cors from "cors";
import helmet from "helmet";
import morgan from "morgan";
import rateLimit from "express-rate-limit";

import connectDB from "./config/db.js";
import initSocket from "./services/socketService.js";
import { startScheduler } from "./services/schedulerService.js";
import errorHandler from "./middleware/errorHandler.js";

import authRoutes from "./routes/auth.js";
import attendanceRoutes from "./routes/attendance.js";
import eventRoutes from "./routes/events.js";
import notificationRoutes from "./routes/notifications.js";
import userRoutes from "./routes/users.js";
import eventAttendanceRoutes from "./routes/eventAttendance.js";
import issueChatRoutes from "./routes/issueChat.js";
import insightsRoutes  from "./routes/insights.js";
import lectureRoutes      from "./routes/lecture.js";
import aiAttendanceRoutes from "./routes/aiAttendance.js";
import reportRoutes       from "./routes/reports.js";
import correctionRoutes   from "./routes/corrections.js";

const app = express();
const httpServer = createServer(app);

connectDB();

const io = initSocket(httpServer);
app.set("io", io);

// Start background jobs (risk predictor + anomaly detector)
startScheduler(io);

app.use(helmet());
app.use(
  cors({
    origin: (origin, callback) => {
      // Allow requests with no origin (mobile apps, curl) and any localhost in dev
      if (!origin || process.env.NODE_ENV === "development") {
        return callback(null, true);
      }
      if (origin === process.env.CLIENT_URL) {
        return callback(null, true);
      }
      callback(new Error("Not allowed by CORS"));
    },
    credentials: true,
  })
);
app.use(morgan(process.env.NODE_ENV === "development" ? "dev" : "combined"));
app.use(express.json({ limit: "10kb" }));
app.use(express.urlencoded({ extended: false }));

const limiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 100,
  message: { success: false, message: "Too many requests. Please try again later." },
});
app.use("/api/auth", limiter);

app.use("/api/auth", authRoutes);
app.use("/api/attendance", attendanceRoutes);
app.use("/api/events", eventRoutes);
app.use("/api/notifications", notificationRoutes);
app.use("/api/users", userRoutes);
app.use("/api/event-attendance", eventAttendanceRoutes);
app.use("/api/issue-chat", issueChatRoutes);
app.use("/api/insights",  insightsRoutes);
app.use("/api/lecture",        lectureRoutes);
app.use("/api/ai-attendance", aiAttendanceRoutes);
app.use("/api/reports",        reportRoutes);
app.use("/api/corrections",    correctionRoutes);

app.get("/api/health", (req, res) => {
  res.json({ success: true, message: "SAISA API is running.", timestamp: new Date() });
});

app.all("*", (req, res) => {
  res.status(404).json({ success: false, message: `Route ${req.originalUrl} not found.` });
});

app.use(errorHandler);

const PORT = process.env.PORT || 5000;
httpServer.listen(PORT, () => {
  console.log(`SAISA Server running on http://localhost:${PORT} [${process.env.NODE_ENV}]`);
});
