import { Router, type Response } from "express";
import type { AuthRequest } from "../middleware/auth.js";
import { authMiddleware } from "../middleware/auth.js";
import { supabaseRequest } from "../services/supabase.js";

const router = Router();

router.use(authMiddleware);

// POST /follows/:id — follow a user/barber
router.post("/follows/:id", async (req: AuthRequest, res: Response) => {
  try {
    await supabaseRequest({
      path: "/rest/v1/follows",
      method: "POST",
      body: { follower_id: req.userId, following_id: req.params.id },
      token: req.userToken,
    });
    res.status(201).json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// DELETE /follows/:id — unfollow
router.delete("/follows/:id", async (req: AuthRequest, res: Response) => {
  try {
    await supabaseRequest({
      path: `/rest/v1/follows?follower_id=eq.${req.userId}&following_id=eq.${req.params.id}`,
      method: "DELETE",
      token: req.userToken,
    });
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// POST /wishlist/:barberId — add to wishlist
router.post("/wishlist/:barberId", async (req: AuthRequest, res: Response) => {
  try {
    await supabaseRequest({
      path: "/rest/v1/wishlists",
      method: "POST",
      body: { user_id: req.userId, barber_id: req.params.barberId },
      token: req.userToken,
    });
    res.status(201).json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// DELETE /wishlist/:barberId — remove from wishlist
router.delete("/wishlist/:barberId", async (req: AuthRequest, res: Response) => {
  try {
    await supabaseRequest({
      path: `/rest/v1/wishlists?user_id=eq.${req.userId}&barber_id=eq.${req.params.barberId}`,
      method: "DELETE",
      token: req.userToken,
    });
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /wishlist — current user's wishlist
router.get("/wishlist", async (req: AuthRequest, res: Response) => {
  try {
    const data = await supabaseRequest({
      path: `/rest/v1/wishlists?user_id=eq.${req.userId}&select=barber_id,barbers(*)`,
      token: req.userToken,
    });
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

export default router;
