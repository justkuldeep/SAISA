/**
 * ApiClient model
 *
 * Represents an external institution/ERP that has subscribed
 * to the SAISA public API.
 *
 * Each ApiClient gets a unique API key. The key is stored as a
 * SHA-256 hash — the plain key is only shown once at creation.
 */

import mongoose from "mongoose";

const PLANS = {
  demo:       { requestsPerDay: 50,    requestsPerMin: 5  },
  starter:    { requestsPerDay: 500,   requestsPerMin: 20 },
  pro:        { requestsPerDay: 5000,  requestsPerMin: 60 },
  enterprise: { requestsPerDay: 50000, requestsPerMin: 200 },
};

const apiClientSchema = new mongoose.Schema(
  {
    // Institution details
    institutionName: {
      type: String,
      required: true,
      trim: true,
    },
    contactEmail: {
      type: String,
      required: true,
      lowercase: true,
      trim: true,
    },

    // Key — stored as SHA-256 hash, never plain text
    keyHash: {
      type: String,
      required: true,
      unique: true,
      select: false,  // never returned in queries by default
    },
    // Key prefix shown in dashboard (first 8 chars of plain key + ...)
    keyPrefix: {
      type: String,
      required: true,
    },

    // Plan
    plan: {
      type: String,
      enum: Object.keys(PLANS),
      default: "demo",
    },

    // Status
    isActive: {
      type: Boolean,
      default: true,
    },

    // Usage tracking
    usageToday: {
      type: Number,
      default: 0,
    },
    usageTotal: {
      type: Number,
      default: 0,
    },
    usageResetAt: {
      type: Date,
      default: () => {
        const d = new Date();
        d.setHours(0, 0, 0, 0);
        d.setDate(d.getDate() + 1);
        return d;
      },
    },

    // Last used
    lastUsedAt: {
      type: Date,
      default: null,
    },

    // Optional notes (e.g. "Free demo for IIT Indore")
    notes: {
      type: String,
      default: "",
    },
  },
  { timestamps: true }
);

apiClientSchema.index({ keyHash: 1 });
apiClientSchema.index({ contactEmail: 1 });

// Helper: get plan limits
apiClientSchema.methods.getPlanLimits = function () {
  return PLANS[this.plan] || PLANS.demo;
};

// Helper: increment usage counter
apiClientSchema.methods.trackUsage = async function () {
  const now = new Date();
  // Reset daily counter if past midnight
  if (now >= this.usageResetAt) {
    const nextMidnight = new Date(now);
    nextMidnight.setHours(0, 0, 0, 0);
    nextMidnight.setDate(nextMidnight.getDate() + 1);
    this.usageToday  = 1;
    this.usageResetAt = nextMidnight;
  } else {
    this.usageToday += 1;
  }
  this.usageTotal  += 1;
  this.lastUsedAt   = now;
  await this.save();
};

export { PLANS };
const ApiClient = mongoose.model("ApiClient", apiClientSchema);
export default ApiClient;
