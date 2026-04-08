import express from "express";
import { config } from "./config.js";
import { initCache } from "./services/cache.js";
import { logger } from "./middleware/logger.js";
import { rateLimit } from "./middleware/rateLimit.js";
import healthRoutes from "./routes/health.js";
import barberRoutes from "./routes/barbers.js";
import ratingRoutes from "./routes/ratings.js";
import recommendationRoutes from "./routes/recommendations.js";
import profileRoutes from "./routes/profile.js";
import socialRoutes from "./routes/social.js";

const app = express();

// Global middleware
app.use(express.json());
app.use(logger);
app.use(rateLimit);

// Routes
app.use(healthRoutes);
app.use(barberRoutes);
app.use(ratingRoutes);
app.use(recommendationRoutes);
app.use(profileRoutes);
app.use(socialRoutes);

// Start
initCache();

app.listen(config.port, () => {
  console.log(`BHH API Gateway listening on :${config.port} [${config.nodeEnv}]`);
});
