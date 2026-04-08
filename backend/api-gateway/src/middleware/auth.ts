import type { Request, Response, NextFunction } from "express";
import { config } from "../config.js";

export interface AuthRequest extends Request {
  userId?: string;
  userToken?: string;
}

export function authMiddleware(
  req: AuthRequest,
  res: Response,
  next: NextFunction,
): void {
  const authHeader = req.headers.authorization;
  if (!authHeader?.startsWith("Bearer ")) {
    res.status(401).json({ error: "Missing authorization token" });
    return;
  }

  const token = authHeader.slice(7);

  // Decode the JWT payload to extract user ID (Supabase JWTs are standard)
  // We don't verify the signature here — Supabase validates on every proxied call
  try {
    const payload = JSON.parse(
      Buffer.from(token.split(".")[1], "base64url").toString(),
    );
    req.userId = payload.sub;
    req.userToken = token;
  } catch {
    res.status(401).json({ error: "Invalid token" });
    return;
  }

  next();
}

export function optionalAuth(
  req: AuthRequest,
  _res: Response,
  next: NextFunction,
): void {
  const authHeader = req.headers.authorization;
  if (authHeader?.startsWith("Bearer ")) {
    const token = authHeader.slice(7);
    try {
      const payload = JSON.parse(
        Buffer.from(token.split(".")[1], "base64url").toString(),
      );
      req.userId = payload.sub;
      req.userToken = token;
    } catch {
      // Invalid token — proceed without auth
    }
  }
  next();
}
