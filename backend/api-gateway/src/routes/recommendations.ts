import { Router, type Response } from "express";
import type { AuthRequest } from "../middleware/auth.js";
import { authMiddleware } from "../middleware/auth.js";
import { supabaseRPC } from "../services/supabase.js";

const router = Router();

router.use(authMiddleware);

// GET /recommendations?limit=10
router.get("/recommendations", async (req: AuthRequest, res: Response) => {
  try {
    const limit = parseInt((req.query.limit as string) || "10", 10);

    const data = await supabaseRPC(
      "recommended_barbers",
      { p_user_id: req.userId, p_limit: limit },
      req.userToken,
    );
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /recommendations/taste
router.get("/recommendations/taste", async (req: AuthRequest, res: Response) => {
  try {
    const data = await supabaseRPC(
      "taste_profile",
      { p_user_id: req.userId },
      req.userToken,
    );
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /recommendations/match?userId=X
router.get("/recommendations/match", async (req: AuthRequest, res: Response) => {
  try {
    const otherUserId = req.query.userId as string;
    if (!otherUserId) {
      res.status(400).json({ error: "userId query param is required" });
      return;
    }

    const data = await supabaseRPC(
      "taste_match",
      { p_user_a: req.userId, p_user_b: otherUserId },
      req.userToken,
    );
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

export default router;
