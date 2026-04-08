import { Router } from "express";
import { getRedis } from "../services/cache.js";

const router = Router();

router.get("/", (_req, res) => {
  res.json({
    name: "BHH API Gateway",
    version: "1.0.0",
    endpoints: ["/health", "/barbers", "/barbers/nearby", "/barbers/top-rated", "/barbers/search"],
  });
});

router.get("/health", async (_req, res) => {
  const redis = getRedis();
  const redisOk = redis?.status === "ready";

  res.json({
    status: "ok",
    redis: redisOk ? "connected" : "disconnected",
    uptime: process.uptime(),
  });
});

export default router;
