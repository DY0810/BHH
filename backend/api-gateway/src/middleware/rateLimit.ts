import type { Response, NextFunction } from "express";
import type { AuthRequest } from "./auth.js";

const windowMs = 60_000;
const maxRequests = 100;

const hits = new Map<string, { count: number; resetAt: number }>();

// Clean up expired entries every 5 minutes
setInterval(() => {
  const now = Date.now();
  for (const [key, val] of hits) {
    if (val.resetAt <= now) hits.delete(key);
  }
}, 300_000);

export function rateLimit(
  req: AuthRequest,
  res: Response,
  next: NextFunction,
): void {
  const key = req.userId || req.ip || "unknown";
  const now = Date.now();

  let entry = hits.get(key);
  if (!entry || entry.resetAt <= now) {
    entry = { count: 0, resetAt: now + windowMs };
    hits.set(key, entry);
  }

  entry.count++;

  res.setHeader("X-RateLimit-Limit", maxRequests);
  res.setHeader("X-RateLimit-Remaining", Math.max(0, maxRequests - entry.count));
  res.setHeader("X-RateLimit-Reset", Math.ceil(entry.resetAt / 1000));

  if (entry.count > maxRequests) {
    res.status(429).json({ error: "Too many requests" });
    return;
  }

  next();
}
