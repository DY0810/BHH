import { Router, type Response } from "express";
import type { AuthRequest } from "../middleware/auth.js";
import { optionalAuth } from "../middleware/auth.js";
import { supabaseRequest, supabaseRPC } from "../services/supabase.js";
import { cacheGet, cacheSet, cacheDelete } from "../services/cache.js";

const router = Router();

// GET /barbers — all barbers, cached 5 min
router.get("/barbers", optionalAuth, async (req: AuthRequest, res: Response) => {
  try {
    const cacheKey = "barbers:all";
    const cached = await cacheGet(cacheKey);
    if (cached) {
      res.setHeader("X-Cache", "HIT");
      res.json(cached);
      return;
    }

    const data = await supabaseRequest({
      path: "/rest/v1/barbers?select=*&order=name.asc",
      token: req.userToken,
    });

    await cacheSet(cacheKey, data, 300);
    res.setHeader("X-Cache", "MISS");
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /barbers/nearby?lat=X&lng=Y&radius=5
router.get("/barbers/nearby", optionalAuth, async (req: AuthRequest, res: Response) => {
  try {
    const lat = parseFloat(req.query.lat as string);
    const lng = parseFloat(req.query.lng as string);
    const radius = parseFloat((req.query.radius as string) || "5");

    if (isNaN(lat) || isNaN(lng)) {
      res.status(400).json({ error: "lat and lng are required" });
      return;
    }

    // Cache by rounded coordinates (2 decimal places ~1.1km precision)
    const cacheKey = `barbers:nearby:${lat.toFixed(2)}:${lng.toFixed(2)}:${radius}`;
    const cached = await cacheGet(cacheKey);
    if (cached) {
      res.setHeader("X-Cache", "HIT");
      res.json(cached);
      return;
    }

    const data = await supabaseRPC(
      "nearby_barbers",
      { lat, lng, radius_miles: radius },
      req.userToken,
    );

    await cacheSet(cacheKey, data, 120);
    res.setHeader("X-Cache", "MISS");
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /barbers/top-rated?limit=20&offset=0
router.get("/barbers/top-rated", optionalAuth, async (req: AuthRequest, res: Response) => {
  try {
    const limit = parseInt((req.query.limit as string) || "20", 10);
    const offset = parseInt((req.query.offset as string) || "0", 10);

    const cacheKey = `barbers:top:${limit}:${offset}`;
    const cached = await cacheGet(cacheKey);
    if (cached) {
      res.setHeader("X-Cache", "HIT");
      res.json(cached);
      return;
    }

    const data = await supabaseRPC(
      "top_rated_barbers",
      { p_limit: limit, p_offset: offset },
      req.userToken,
    );

    await cacheSet(cacheKey, data, 300);
    res.setHeader("X-Cache", "MISS");
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /barbers/search?q=fade&lat=X&lng=Y&limit=20
router.get("/barbers/search", optionalAuth, async (req: AuthRequest, res: Response) => {
  try {
    const query = req.query.q as string;
    if (!query) {
      res.status(400).json({ error: "q is required" });
      return;
    }

    const params: Record<string, unknown> = {
      p_query: query,
      p_limit: parseInt((req.query.limit as string) || "20", 10),
    };

    const lat = parseFloat(req.query.lat as string);
    const lng = parseFloat(req.query.lng as string);
    if (!isNaN(lat) && !isNaN(lng)) {
      params.p_lat = lat;
      params.p_lng = lng;
    }

    const data = await supabaseRPC("search_barbers", params, req.userToken);
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /barbers/:id
router.get("/barbers/:id", optionalAuth, async (req: AuthRequest, res: Response) => {
  try {
    const { id } = req.params;
    const cacheKey = `barber:${id}`;
    const cached = await cacheGet(cacheKey);
    if (cached) {
      res.setHeader("X-Cache", "HIT");
      res.json(cached);
      return;
    }

    const data = await supabaseRequest({
      path: `/rest/v1/barbers?id=eq.${id}&select=*`,
      token: req.userToken,
      headers: { Accept: "application/vnd.pgrst.object+json" },
    });

    await cacheSet(cacheKey, data, 300);
    res.setHeader("X-Cache", "MISS");
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /barbers/:id/stats
router.get("/barbers/:id/stats", optionalAuth, async (req: AuthRequest, res: Response) => {
  try {
    const params: Record<string, unknown> = { p_barber_id: req.params.id };
    if (req.userId) params.p_user_id = req.userId;

    const data = await supabaseRPC("barber_stats", params, req.userToken, {
      Accept: "application/vnd.pgrst.object+json",
    });
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

// GET /barbers/:id/reviews
router.get("/barbers/:id/reviews", optionalAuth, async (req: AuthRequest, res: Response) => {
  try {
    const { id } = req.params;
    const cacheKey = `barber:${id}:reviews`;
    const cached = await cacheGet(cacheKey);
    if (cached) {
      res.setHeader("X-Cache", "HIT");
      res.json(cached);
      return;
    }

    const data = await supabaseRequest({
      path: `/rest/v1/ratings?barber_id=eq.${id}&select=*,profiles(username,display_name,avatar_url)&order=created_at.desc&limit=20`,
      token: req.userToken,
    });

    await cacheSet(cacheKey, data, 120);
    res.setHeader("X-Cache", "MISS");
    res.json(data);
  } catch (err) {
    res.status(500).json({ error: String(err) });
  }
});

export default router;
export { cacheDelete };
