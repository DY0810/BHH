import { Router, type Response } from "express";
import type { AuthRequest } from "../middleware/auth.js";
import { authMiddleware } from "../middleware/auth.js";
import { supabaseRPC } from "../services/supabase.js";
import { cacheDelete } from "../services/cache.js";

const router = Router();

// All rating routes require authentication
router.use(authMiddleware);

// POST /ratings — submit a rating
router.post("/ratings", async (req: AuthRequest, res: Response) => {
  try {
    const { barberId, score, sentiment, review, tags, comparisons } = req.body;

    if (!barberId || score === undefined || !sentiment) {
      res.status(400).json({ error: "barberId, score, and sentiment are required" });
      return;
    }

    await supabaseRPC(
      "submit_rating_with_comparisons",
      {
        p_user_id: req.userId,
        p_barber_id: barberId,
        p_score: score,
        p_sentiment: sentiment,
        p_review: review || null,
        p_tags: tags || [],
        p_comparisons: comparisons || [],
      },
      req.userToken,
    );

    // Invalidate caches affected by new rating
    await Promise.all([
      cacheDelete(`barber:${barberId}*`),
      cacheDelete("barbers:top:*"),
    ]);

    res.status(201).json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /ratings/feed?limit=20&offset=0
router.get("/ratings/feed", async (req: AuthRequest, res: Response) => {
  try {
    const limit = parseInt((req.query.limit as string) || "20", 10);
    const offset = parseInt((req.query.offset as string) || "0", 10);

    const data = await supabaseRPC(
      "user_feed",
      { p_user_id: req.userId, p_limit: limit, p_offset: offset },
      req.userToken,
    );
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /ratings/rankings
router.get("/ratings/rankings", async (req: AuthRequest, res: Response) => {
  try {
    const data = await supabaseRPC(
      "user_rankings",
      { p_user_id: req.userId },
      req.userToken,
    );
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

export default router;
