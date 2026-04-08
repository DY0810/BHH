import Redis from "ioredis";
import { config } from "../config.js";

let redis: Redis | null = null;

export function initCache(): Redis {
  redis = new Redis(config.redisUrl, {
    maxRetriesPerRequest: 1,
    lazyConnect: true,
    retryStrategy(times) {
      if (times > 3) return null;
      return Math.min(times * 200, 2000);
    },
  });

  redis.on("error", (err) => {
    console.error("[cache] Redis error:", err.message);
  });

  redis.connect().catch(() => {
    console.warn("[cache] Redis unavailable — running without cache");
  });

  return redis;
}

export async function cacheGet<T>(key: string): Promise<T | null> {
  if (!redis || redis.status !== "ready") return null;
  try {
    const data = await redis.get(key);
    return data ? (JSON.parse(data) as T) : null;
  } catch {
    return null;
  }
}

export async function cacheSet(
  key: string,
  value: unknown,
  ttlSeconds: number,
): Promise<void> {
  if (!redis || redis.status !== "ready") return;
  try {
    await redis.set(key, JSON.stringify(value), "EX", ttlSeconds);
  } catch {
    // Cache write failure is non-fatal
  }
}

export async function cacheDelete(pattern: string): Promise<void> {
  if (!redis || redis.status !== "ready") return;
  try {
    const keys = await redis.keys(pattern);
    if (keys.length > 0) await redis.del(...keys);
  } catch {
    // Cache delete failure is non-fatal
  }
}

export function getRedis(): Redis | null {
  return redis;
}
