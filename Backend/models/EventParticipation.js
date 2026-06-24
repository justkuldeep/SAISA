/**
 * EventParticipation model — the event ⇄ student join collection.
 *
 * Answers "who is involved in this event and in what role" WITHOUT embedding an
 * unbounded array of students on the Event document. A few faculty coordinators
 * (tiny, bounded) are referenced inline on the Event; the large attendee set
 * lives here, one row per (event, student).
 *
 * Roles let the same collection serve organizers, volunteers and participants.
 */

import mongoose from "mongoose";

const eventParticipationSchema = new mongoose.Schema(
  {
    eventId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Event",
      required: true,
    },
    studentId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    role: {
      type: String,
      enum: ["participant", "volunteer", "organizer"],
      default: "participant",
    },
    registeredAt: {
      type: Date,
      default: Date.now,
    },
  },
  { timestamps: true }
);

eventParticipationSchema.index({ eventId: 1, studentId: 1 }, { unique: true });
eventParticipationSchema.index({ studentId: 1, role: 1 });

const EventParticipation = mongoose.model(
  "EventParticipation",
  eventParticipationSchema
);
export default EventParticipation;
