# Docker & Kubernetes Integration Plan for BHH

> Add a containerized backend services layer between the iOS app and Supabase, enabling caching, search, background jobs, and production-grade orchestration.

---

## Current Architecture

```
iOS App (SwiftUI) ──► Supabase (PostgreSQL + Auth + Realtime)
                  ──► Edge Functions (send-push, on-rating-created)
```

**No custom server exists.** The iOS app calls Supabase REST endpoints directly via `SupabaseService.swift` (761 lines). Two Deno Edge Functions handle push notifications. Docker/Kubernetes adds a **services layer** that solves real scaling problems identified in `plans/production-readiness-plan.md`.

## Target Architecture

```
iOS App ──► API Gateway (Docker) ──► Supabase PostgreSQL
                │                 ──► Supabase Auth
                ├──► Redis Cache
                ├──► Meilisearch (full-text search)
                └──► Worker Queue (notifications, recommendations)

Kubernetes: orchestrates all containers with auto-scaling, health checks, ingress
```

---

## Phase 0: Documentation Discovery & Prerequisites

### Objective
Verify all tools, APIs, and patterns before writing any code.

### Tasks

1. **Verify Docker & tooling availability**
   - Confirm Docker Desktop or Colima is installed (`docker --version`, `docker compose version`)
   - Confirm `kubectl` is installed if pursuing Kubernetes (`kubectl version --client`)
   - Confirm Node.js 20+ for API gateway development (`node --version`)

2. **Read official documentation**
   - Docker Compose v2 spec: https://docs.docker.com/compose/compose-file/
   - Meilisearch Docker quickstart: https://www.meilisearch.com/docs/learn/getting_started/installation#docker
   - Redis Docker image: https://hub.docker.com/_/redis
   - Supabase client libraries for Node.js: `@supabase/supabase-js` v2

3. **Audit current Supabase RPCs and tables**
   - Run `SELECT routine_name FROM information_schema.routines WHERE routine_schema = 'public'` to list all deployed PostgreSQL functions
   - Run `SELECT table_name FROM information_schema.tables WHERE table_schema = 'public'` to list all tables
   - Document the exact RPC signatures the iOS app calls (from `SupabaseService.swift`)

4. **Map iOS API surface**
   - Extract every Supabase endpoint called from `BHH/Services/SupabaseService.swift`
   - Extract every RPC called from `SupabaseService+Recommendations.swift` and `SupabaseService+Push.swift`
   - These become the routes the API gateway must proxy

### Deliverables
- [ ] Docker tooling confirmed working
- [ ] List of all Supabase RPCs and their parameters
- [ ] List of all iOS → Supabase HTTP calls (method, path, params)
- [ ] Documentation bookmarks saved for reference

### Anti-patterns
- Do NOT assume any RPC exists without checking the database
- Do NOT install Kubernetes yet — Docker Compose comes first

---

## Phase 1: Docker Compose Foundation + API Gateway

### Objective
Create a Node.js/Express API gateway that proxies iOS requests to Supabase, adding caching with Redis. The iOS app will point to this gateway instead of calling Supabase directly.

### Directory Structure
```
backend/
├── docker-compose.yml
├── .env.example
├── api-gateway/
│   ├── Dockerfile
│   ├── package.json
│   ├── tsconfig.json
│   └── src/
│       ├── index.ts              (Express server entry point)
│       ├── config.ts             (env var loading)
│       ├── middleware/
│       │   ├── auth.ts           (JWT validation via Supabase)
│       │   ├── rateLimit.ts      (per-user rate limiting)
│       │   └── logger.ts         (request logging)
│       ├── routes/
│       │   ├── barbers.ts        (proxy: fetchAllBarbers, fetchNearbyBarbers, fetchTopRatedBarbers)
│       │   ├── ratings.ts        (proxy: submitRating, fetchRatings, fetchUserRankings)
│       │   ├── search.ts         (delegates to Meilisearch in Phase 2)
│       │   ├── recommendations.ts (proxy: fetchRecommendations, fetchTasteProfile)
│       │   ├── auth.ts           (proxy: signUp, signIn, signOut, restoreSession)
│       │   └── health.ts         (healthcheck endpoint)
│       └── services/
│           ├── supabase.ts       (server-side Supabase client)
│           └── cache.ts          (Redis get/set/invalidate helpers)
└── redis/
    └── redis.conf                (persistence + memory limit config)
```

### Tasks

1. **Create `backend/docker-compose.yml`**
   ```yaml
   services:
     api-gateway:
       build: ./api-gateway
       ports:
         - "3000:3000"
       environment:
         - SUPABASE_URL=${SUPABASE_URL}
         - SUPABASE_SERVICE_ROLE_KEY=${SUPABASE_SERVICE_ROLE_KEY}
         - REDIS_URL=redis://redis:6379
         - PORT=3000
       depends_on:
         - redis
       healthcheck:
         test: ["CMD", "curl", "-f", "http://localhost:3000/health"]
         interval: 30s
         timeout: 10s
         retries: 3

     redis:
       image: redis:7-alpine
       ports:
         - "6379:6379"
       volumes:
         - redis-data:/data
         - ./redis/redis.conf:/usr/local/etc/redis/redis.conf
       command: redis-server /usr/local/etc/redis/redis.conf

   volumes:
     redis-data:
   ```

2. **Build Express API gateway**
   - TypeScript + Express 5, compiled to JS in Docker
   - Proxy all existing Supabase calls (auth, barbers, ratings, recommendations)
   - Add Redis caching for read-heavy endpoints:
     - `GET /barbers` — cache 5 min
     - `GET /barbers/nearby` — cache 2 min (keyed by lat/lng/radius)
     - `GET /barbers/top-rated` — cache 5 min
   - Pass through auth tokens from iOS → Supabase Auth for validation
   - Add request logging (method, path, status, latency)
   - Add per-user rate limiting (100 req/min default)

3. **Create `backend/.env.example`**
   ```
   SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
   SUPABASE_SERVICE_ROLE_KEY=your-service-role-key
   REDIS_URL=redis://redis:6379
   PORT=3000
   ```

4. **Dockerfile for API gateway**
   ```dockerfile
   FROM node:20-alpine AS builder
   WORKDIR /app
   COPY package*.json tsconfig.json ./
   RUN npm ci
   COPY src/ ./src/
   RUN npm run build

   FROM node:20-alpine
   WORKDIR /app
   COPY --from=builder /app/dist ./dist
   COPY --from=builder /app/node_modules ./node_modules
   COPY package*.json ./
   EXPOSE 3000
   CMD ["node", "dist/index.js"]
   ```

5. **Update `.gitignore`**
   - Add `backend/.env`, `backend/node_modules/`, `redis-data/`

### Verification
- [ ] `docker compose up` starts both containers without errors
- [ ] `curl http://localhost:3000/health` returns `200 OK`
- [ ] `curl http://localhost:3000/barbers` returns barber list (proxied from Supabase)
- [ ] Second call to `/barbers` is served from Redis cache (check logs for cache hit)
- [ ] Rate limiting blocks excessive requests (test with `ab` or `hey`)

### Anti-patterns
- Do NOT duplicate Supabase Auth logic — validate JWTs by calling Supabase, don't re-implement
- Do NOT cache user-specific data (ratings, profile) — only cache shared/public data
- Do NOT use `SUPABASE_ANON_KEY` on the server — use `SERVICE_ROLE_KEY` for server-side access
- Do NOT expose Redis port in production (remove `ports: "6379:6379"` outside dev)

---

## Phase 2: Full-Text Search with Meilisearch

### Objective
Replace the slow PostgreSQL `ilike` text search with Meilisearch, a fast, typo-tolerant search engine. The search sync job keeps the index updated when barbers are added.

### Directory Structure (additions)
```
backend/
├── docker-compose.yml            (add meilisearch + sync-job services)
├── search-sync/
│   ├── Dockerfile
│   ├── package.json
│   └── src/
│       └── sync.ts               (poll Supabase, upsert into Meilisearch)
```

### Tasks

1. **Add Meilisearch to `docker-compose.yml`**
   ```yaml
   meilisearch:
     image: getmeili/meilisearch:v1.7
     ports:
       - "7700:7700"
     environment:
       - MEILI_MASTER_KEY=${MEILI_MASTER_KEY}
       - MEILI_ENV=development
     volumes:
       - meili-data:/meili_data

   search-sync:
     build: ./search-sync
     environment:
       - SUPABASE_URL=${SUPABASE_URL}
       - SUPABASE_SERVICE_ROLE_KEY=${SUPABASE_SERVICE_ROLE_KEY}
       - MEILI_URL=http://meilisearch:7700
       - MEILI_MASTER_KEY=${MEILI_MASTER_KEY}
       - SYNC_INTERVAL_MS=60000
     depends_on:
       - meilisearch
   ```

2. **Build search sync job**
   - Polls `barbers` table every 60 seconds
   - Upserts all barbers into Meilisearch `barbers` index
   - Index fields: `id`, `name`, `bio`, `specialties`, `neighborhood`, `city`, `avg_score`, `total_ratings`
   - Configure searchable attributes: `name`, `bio`, `specialties`, `neighborhood`
   - Configure filterable attributes: `city`, `avg_score`
   - Configure sortable attributes: `avg_score`, `total_ratings`

3. **Update API gateway search route**
   - `GET /search?q=fade&city=LA` → query Meilisearch instead of Supabase
   - Support filters: city, minimum score
   - Support geo-filtering if Meilisearch geo feature is used
   - Fallback to Supabase if Meilisearch is down

### Verification
- [ ] `docker compose up` starts Meilisearch on port 7700
- [ ] Sync job populates barbers index (check `curl http://localhost:7700/indexes/barbers/stats`)
- [ ] Search returns results for partial matches: `curl http://localhost:3000/search?q=fad` matches "fade"
- [ ] Typo tolerance works: `curl http://localhost:3000/search?q=fde` still matches "fade"
- [ ] Search response time < 50ms (vs 200ms+ for Supabase ilike)

### Anti-patterns
- Do NOT use Meilisearch as the source of truth — Supabase PostgreSQL is authoritative
- Do NOT store sensitive data (user IDs, tokens) in the search index
- Do NOT sync more frequently than every 30 seconds in production

---

## Phase 3: Background Job Queue for Notifications

### Objective
Replace synchronous push notification sending with an async job queue. When a rating is created, a job is enqueued and processed by a worker — enabling retries, batching, and observability.

### Directory Structure (additions)
```
backend/
├── docker-compose.yml            (add worker service)
├── notification-worker/
│   ├── Dockerfile
│   ├── package.json
│   └── src/
│       ├── worker.ts             (BullMQ worker consuming notification jobs)
│       ├── jobs/
│       │   ├── sendPush.ts       (APNs sending logic, migrated from Edge Function)
│       │   └── computeStats.ts   (barber stats recomputation)
│       └── queue.ts              (BullMQ queue setup)
```

### Tasks

1. **Add notification worker to `docker-compose.yml`**
   ```yaml
   notification-worker:
     build: ./notification-worker
     environment:
       - REDIS_URL=redis://redis:6379
       - SUPABASE_URL=${SUPABASE_URL}
       - SUPABASE_SERVICE_ROLE_KEY=${SUPABASE_SERVICE_ROLE_KEY}
       - APNS_KEY_ID=${APNS_KEY_ID}
       - APNS_TEAM_ID=${APNS_TEAM_ID}
       - APNS_PRIVATE_KEY=${APNS_PRIVATE_KEY}
       - APNS_BUNDLE_ID=com.bhh.app
     depends_on:
       - redis
   ```

2. **Implement BullMQ-based worker**
   - Use BullMQ (Redis-backed job queue for Node.js)
   - Queue: `notifications` — jobs enqueued when rating is submitted
   - Job payload: `{ user_ids: string[], title: string, body: string, data?: object }`
   - Retry policy: 3 attempts, exponential backoff (1s, 5s, 25s)
   - Dead letter queue for permanently failed notifications
   - Migrate APNs JWT signing logic from `supabase/functions/send-push/index.ts`

3. **Update API gateway to enqueue jobs**
   - `POST /ratings` route: after inserting rating, enqueue notification job
   - This replaces the Supabase webhook → Edge Function flow
   - Return immediately to iOS (202 Accepted), process notification async

4. **Add stats recomputation job**
   - Queue: `stats` — triggered after rating submission
   - Recomputes `avg_score` and `total_ratings` for the rated barber
   - Invalidates Redis cache for that barber

### Verification
- [ ] Submit a rating via API → notification job appears in Redis queue
- [ ] Worker picks up job and sends APNs notification (check worker logs)
- [ ] Failed notification retries 3 times then moves to dead letter queue
- [ ] Stats job updates barber `avg_score` and invalidates cache
- [ ] Queue dashboard accessible (BullMQ Board at `/admin/queues`)

### Anti-patterns
- Do NOT process notifications synchronously in the API request
- Do NOT store APNs private key in source code — use Docker secrets or env vars
- Do NOT retry indefinitely — cap at 3 attempts with dead letter queue
- Do NOT remove Edge Functions yet — keep them as fallback until workers are proven

---

## Phase 4: iOS Client Migration

### Objective
Update `SupabaseService.swift` to call the API gateway instead of Supabase directly. Keep Supabase Auth direct (client-side) but route data queries through the gateway.

### Tasks

1. **Add gateway base URL to iOS config**
   - Add `API_GATEWAY_URL` to `Supabase.xcconfig` (e.g., `http://localhost:3000` for dev)
   - Keep `SUPABASE_URL` for auth-only calls

2. **Update `SupabaseService.swift`**
   - Change data query methods to call API gateway:
     - `fetchAllBarbers()` → `GET {gateway}/barbers`
     - `fetchNearbyBarbers()` → `GET {gateway}/barbers/nearby?lat=X&lng=Y&radius=Z`
     - `fetchTopRatedBarbers()` → `GET {gateway}/barbers/top-rated`
     - `searchBarbers()` → `GET {gateway}/search?q=X`
     - `submitRatingWithComparisons()` → `POST {gateway}/ratings`
     - `fetchRecommendations()` → `GET {gateway}/recommendations`
   - Keep auth calls direct to Supabase:
     - `signUp()`, `signIn()`, `signOut()`, `restoreSession()` — unchanged
   - Pass JWT token in `Authorization: Bearer` header to gateway
   - Add gateway health check on app launch

3. **Add network environment switching**
   - `#if DEBUG` → use `http://localhost:3000` (local Docker)
   - Release → use deployed gateway URL (configured at build time)

### Verification
- [ ] App builds and runs against local Docker gateway
- [ ] All barber lists load correctly through gateway
- [ ] Search returns Meilisearch results (fast, typo-tolerant)
- [ ] Rating submission enqueues notification job (check worker logs)
- [ ] Auth still works directly with Supabase (sign in/out)
- [ ] Cached endpoints respond faster on second load

### Anti-patterns
- Do NOT route auth through the gateway — Supabase Auth handles tokens, refresh, etc.
- Do NOT remove direct Supabase fallback immediately — add a feature flag
- Do NOT hardcode the gateway URL — use xcconfig/build settings

---

## Phase 5: Kubernetes Orchestration

### Objective
Move from Docker Compose (single host) to Kubernetes for auto-scaling, rolling deployments, and production-grade infrastructure. Use a managed Kubernetes provider (GKE, EKS, or DigitalOcean Kubernetes).

### Directory Structure (additions)
```
k8s/
├── namespace.yaml
├── secrets.yaml.template          (never commit actual secrets)
├── api-gateway/
│   ├── deployment.yaml
│   ├── service.yaml
│   └── hpa.yaml                   (horizontal pod autoscaler)
├── notification-worker/
│   ├── deployment.yaml
│   └── configmap.yaml
├── meilisearch/
│   ├── statefulset.yaml           (needs persistent storage)
│   └── service.yaml
├── redis/
│   ├── statefulset.yaml
│   └── service.yaml
├── ingress.yaml                   (NGINX ingress with TLS)
└── kustomization.yaml             (Kustomize for env overlays)
```

### Tasks

1. **Create Kubernetes namespace and secrets**
   ```yaml
   # namespace.yaml
   apiVersion: v1
   kind: Namespace
   metadata:
     name: bhh

   # Use kubectl create secret for actual values — never commit
   ```

2. **API Gateway Deployment + HPA**
   - Deployment: 2 replicas minimum, 10 max
   - Resource limits: 256Mi memory, 250m CPU per pod
   - HPA: scale on CPU > 70% or custom request-rate metric
   - Liveness probe: `GET /health` every 30s
   - Readiness probe: `GET /health` every 10s

3. **Redis StatefulSet**
   - StatefulSet (not Deployment) for persistent data
   - 1 replica (single-node Redis is fine for this scale)
   - PersistentVolumeClaim: 1Gi SSD
   - Consider managed Redis (e.g., Redis Cloud, ElastiCache) for production

4. **Meilisearch StatefulSet**
   - StatefulSet with PersistentVolumeClaim: 5Gi SSD
   - 1 replica (Meilisearch is single-node)
   - ClusterIP service (not exposed externally)

5. **Notification Worker Deployment**
   - 1-3 replicas (scale based on queue depth)
   - No ingress needed (internal only, consumes from Redis)

6. **NGINX Ingress + TLS**
   - Single entry point: `api.bhh.app` (or your domain)
   - TLS via cert-manager + Let's Encrypt
   - Route `/` → api-gateway service
   - Rate limiting at ingress level (backup to app-level)

7. **CI/CD Pipeline (GitHub Actions)**
   ```yaml
   # .github/workflows/deploy.yml
   # On push to main:
   # 1. Build Docker images
   # 2. Push to container registry (GHCR or Docker Hub)
   # 3. Apply Kubernetes manifests
   # 4. Wait for rollout completion
   ```

### Verification
- [ ] `kubectl get pods -n bhh` shows all pods running
- [ ] `kubectl get hpa -n bhh` shows api-gateway autoscaler active
- [ ] External request to `https://api.bhh.app/health` returns 200
- [ ] Load test: 100 req/s sustained → HPA scales api-gateway pods
- [ ] Pod restart → no data loss (Redis and Meilisearch volumes persist)
- [ ] Rolling deployment: update image tag → zero-downtime rollout
- [ ] GitHub Actions deploys on merge to main

### Anti-patterns
- Do NOT use `kubectl apply` with hardcoded secrets — use Sealed Secrets or external secrets manager
- Do NOT run Redis/Meilisearch as Deployments — use StatefulSets for persistent storage
- Do NOT skip resource limits — unbounded pods can starve the cluster
- Do NOT expose Redis or Meilisearch externally — ClusterIP only
- Do NOT manage Kubernetes manually long-term — implement GitOps (ArgoCD or Flux)

---

## Phase 6: Final Verification

### Objective
End-to-end validation that the full stack works: iOS app → API gateway → services → Supabase.

### Tasks

1. **Functional verification**
   - [ ] Sign up new user (iOS → Supabase Auth direct)
   - [ ] Fetch barber list (iOS → Gateway → Redis cache → Supabase)
   - [ ] Search barbers (iOS → Gateway → Meilisearch)
   - [ ] Fetch nearby barbers (iOS → Gateway → Supabase RPC)
   - [ ] Submit rating (iOS → Gateway → Supabase + enqueue notification job)
   - [ ] Receive push notification (Worker → APNs → iOS)
   - [ ] Fetch recommendations (iOS → Gateway → Supabase RPC)

2. **Performance verification**
   - [ ] Cached barber list: < 50ms response
   - [ ] Search: < 100ms response with typo tolerance
   - [ ] Non-cached endpoints: < 500ms response
   - [ ] Notification delivery: < 5s from rating submission

3. **Resilience verification**
   - [ ] Kill Redis → gateway still works (bypasses cache, hits Supabase)
   - [ ] Kill Meilisearch → search falls back to Supabase ilike
   - [ ] Kill notification worker → ratings still save, notifications queued for retry
   - [ ] Kill api-gateway pod → Kubernetes restarts it within 30s

4. **Security verification**
   - [ ] No secrets in Docker images or Kubernetes manifests (use env vars/secrets)
   - [ ] Redis and Meilisearch not accessible from outside cluster
   - [ ] API gateway rejects requests without valid JWT
   - [ ] Rate limiting blocks abuse (> 100 req/min per user)

---

## Quick Reference: File Changes per Phase

| Phase | New Files | Modified Files |
|-------|-----------|----------------|
| 0 | None | None |
| 1 | `backend/` directory (docker-compose, api-gateway, redis) | `.gitignore` |
| 2 | `backend/search-sync/` | `backend/docker-compose.yml`, `backend/api-gateway/src/routes/search.ts` |
| 3 | `backend/notification-worker/` | `backend/docker-compose.yml`, `backend/api-gateway/src/routes/ratings.ts` |
| 4 | None | `BHH/Services/SupabaseService.swift`, `BHH/Config/Supabase.xcconfig` |
| 5 | `k8s/` directory, `.github/workflows/deploy.yml` | None |
| 6 | None | None (verification only) |

## Services Summary

| Service | Image | Purpose | Phase |
|---------|-------|---------|-------|
| api-gateway | Custom (Node 20) | Proxy, cache, rate-limit | 1 |
| redis | `redis:7-alpine` | Cache + job queue | 1 |
| meilisearch | `getmeili/meilisearch:v1.7` | Full-text search | 2 |
| search-sync | Custom (Node 20) | Sync barbers → Meilisearch | 2 |
| notification-worker | Custom (Node 20) | Async push notifications | 3 |
