# syntax=docker/dockerfile:1.7
# DJL API image. Build from the repository root:
#   docker build -f services/api/Dockerfile -t djl-api .
# Targets: runtime (default, last stage) and local-tools (adds the synthetic seed for compose).
# The image defaults to DJL_ENVIRONMENT=production, which refuses to start until every live
# provider and secret is configured (fail closed). Synthetic mode is opt-in, see infra/compose.
ARG NODE_IMAGE=node:24.22.3-bookworm-slim@sha256:873f586f3794f52281bd039bf02c048a0be08fde619338f9941bad1eb6b34530

FROM ${NODE_IMAGE} AS deps
WORKDIR /app/services/api
COPY services/api/package.json services/api/package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund && npm cache clean --force

FROM ${NODE_IMAGE} AS app
ENV NODE_ENV=production \
    DJL_ENVIRONMENT=production \
    PORT=4300
WORKDIR /app/services/api
# Code is owned by root and read-only for the runtime user.
COPY --from=deps /app/services/api/node_modules ./node_modules
COPY services/api/package.json ./package.json
COPY services/api/src ./src
COPY services/api/db ./db
USER node
EXPOSE 4300
STOPSIGNAL SIGTERM
# Readiness: database at this build's migration head, configuration, key provider and provider registry.
# In production DJL_ALLOWED_HOSTS must list 127.0.0.1:<PORT> for this in-container probe. The worker
# target (node src/worker.mjs) has no HTTP listener; orchestrators disable this check for it.
HEALTHCHECK --interval=15s --timeout=3s --start-period=20s --retries=3 \
  CMD ["node", "-e", "fetch('http://127.0.0.1:'+(process.env.PORT||4300)+'/readyz',{signal:AbortSignal.timeout(2500)}).then(r=>process.exit(r.ok?0:1),()=>process.exit(1))"]
CMD ["node", "src/server.mjs"]

# Synthetic-only helpers for infra/compose: migrations plus the deterministic fixture seed.
FROM app AS local-tools
COPY infra/local/seed.mjs /app/infra/local/seed.mjs
CMD ["node", "src/migrate.mjs"]

FROM app AS runtime
