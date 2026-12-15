# syntax=docker/dockerfile:1.7
# DJL staff image (Next.js standalone server). Build from the repository root because the app
# imports packages/design-tokens:
#   docker build -f apps/staff/Dockerfile -t djl-staff .
ARG NODE_IMAGE=node:24.22.3-bookworm-slim@sha256:873f586f3794f52281bd039bf02c048a0be08fde619338f9941bad1eb6b34530

FROM ${NODE_IMAGE} AS deps
WORKDIR /app/apps/staff
COPY apps/staff/package.json apps/staff/package-lock.json ./
RUN npm ci --no-audit --no-fund && npm cache clean --force

FROM ${NODE_IMAGE} AS build
ENV NEXT_TELEMETRY_DISABLED=1
WORKDIR /app
COPY packages ./packages
COPY apps/staff ./apps/staff
COPY --from=deps /app/apps/staff/node_modules ./apps/staff/node_modules
WORKDIR /app/apps/staff
RUN npm run build

FROM ${NODE_IMAGE} AS runtime
ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3001 \
    HOSTNAME=0.0.0.0
WORKDIR /app
# outputFileTracingRoot is the repository root, so the standalone tree mirrors apps/staff.
COPY --from=build /app/apps/staff/.next/standalone ./
COPY --from=build /app/apps/staff/.next/static ./apps/staff/.next/static
# Only the Next cache is writable by the runtime user.
RUN mkdir -p apps/staff/.next/cache && chown node:node apps/staff/.next/cache
USER node
EXPOSE 3001
STOPSIGNAL SIGTERM
# /healthz answers 200 only when this gateway reaches the API readiness endpoint within 1.5 s.
HEALTHCHECK --interval=15s --timeout=3s --start-period=20s --retries=3 \
  CMD ["node", "-e", "fetch('http://127.0.0.1:'+(process.env.PORT||3001)+'/healthz',{signal:AbortSignal.timeout(2500)}).then(r=>process.exit(r.ok?0:1),()=>process.exit(1))"]
CMD ["node", "apps/staff/server.js"]
