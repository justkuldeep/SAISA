/**
 * API Key Authentication Middleware
 *
 * Validates the X-API-Key header against hashed keys in MongoDB.
 * Enforces per-plan daily request limits.
 *
 * Usage:
 *   router.use(apiKeyAuth);
 *   router.get("/attendance", apiKeyAuth, handler);
 */

import crypto   from "crypto";
import ApiClient from "../models/ApiClient.js";
import { errorResponse } from "../utils/response.js";

/** Hash a plain API key to compare against stored hash */
function hashKey(plainKey) {
  return crypto.createHash("sha256").update(plainKey).digest("hex");
}

export const apiKeyAuth = async (req, res, next) => {
  const apiKey = req.headers["x-api-key"];

  if (!apiKey) {
    return errorResponse(
      res, 401,
      'API key required. Pass it as the "X-API-Key" header.'
    );
  }

  const hash   = hashKey(apiKey);
  const client = await ApiClient.findOne({ keyHash: hash }).select("+keyHash");

  if (!client) {
    return errorResponse(res, 401, "Invalid API key.");
  }

  if (!client.isActive) {
    return errorResponse(
      res, 403,
      "API key is disabled. Contact support@saisa.app to reactivate."
    );
  }

  // Daily limit check
  const now  = new Date();
  const limits = client.getPlanLimits();

  if (now >= client.usageResetAt) {
    // Reset window has passed — allow and let trackUsage handle reset
  } else if (client.usageToday >= limits.requestsPerDay) {
    return errorResponse(
      res, 429,
      `Daily limit reached (${limits.requestsPerDay} requests/day on ${client.plan} plan). ` +
      `Resets at midnight. Upgrade at saisa.app/pricing`
    );
  }

  // Attach client to request for controllers to use
  req.apiClient = client;

  // Track usage asynchronously — don't block the response
  client.trackUsage().catch(() => {});

  next();
};
