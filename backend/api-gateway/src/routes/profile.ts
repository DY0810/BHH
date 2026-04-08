import { Router, type Response } from "express";
import type { AuthRequest } from "../middleware/auth.js";
import { authMiddleware } from "../middleware/auth.js";
import { supabaseRPC, supabaseRequest } from "../services/supabase.js";

const router = Router();

router.use(authMiddleware);

// GET /profile — full profile data for current user
router.get("/profile", async (req: AuthRequest, res: Response) => {
  try {
    const data = await supabaseRPC(
      "profile_data",
      { p_user_id: req.userId },
      req.userToken,
      { Accept: "application/vnd.pgrst.object+json" },
    );
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// PATCH /profile — update display name, bio, avatar URL
router.patch("/profile", async (req: AuthRequest, res: Response) => {
  try {
    const { displayName, bio, avatarUrl } = req.body;
    const params: Record<string, unknown> = {};
    if (displayName !== undefined) params.display_name = displayName;
    if (bio !== undefined) params.bio = bio;
    if (avatarUrl !== undefined) params.avatar_url = avatarUrl;

    await supabaseRequest({
      path: `/rest/v1/profiles?id=eq.${req.userId}`,
      method: "PATCH",
      body: params,
      token: req.userToken,
    });

    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

export default router;
