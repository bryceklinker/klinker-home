# Build context is source/backend/ (the workspace root), not this
# directory -- apps/relay depends on sibling packages/core and
# packages/models via Bun's workspace protocol, and Docker COPY can
# never reach outside the build context, so the context has to be the
# whole workspace. Build with:
#   docker build -f apps/relay/Dockerfile -t relay .
# run from source/backend/.

FROM oven/bun:1@sha256:7c8e62d7fb0b0b5178cc4396ed24f026591ddbff6ce654ff1022acf195bb581b AS build
WORKDIR /app

# Manifests only, first, for Docker layer caching: a change to source
# that doesn't touch any package.json/bun.lock keeps this
# `bun install` layer cached.
COPY package.json bun.lock ./
COPY apps/relay/package.json apps/relay/package.json
COPY packages/core/package.json packages/core/package.json
COPY packages/models/package.json packages/models/package.json
# testing-http is a devDependency-only package (apps/relay and
# packages/core's test suites depend on it for Bun-compatible MSW
# mocking) -- it never ships in the runtime image, but `bun install`
# still needs its package.json on disk to resolve the workspace graph
# a pruned checkout must keep every workspace its remaining workspaces
# depend on, even ones whose actual code is never copied below.
COPY packages/testing-http/package.json packages/testing-http/package.json
RUN bun install --frozen-lockfile

# Full workspace source: apps/relay's entrypoint pulls packages/core and
# packages/models in directly as source (they're workspace packages
# with no build step of their own), so bun build needs all three
# present to bundle apps/relay's entrypoint.
COPY apps/relay/tsconfig.json apps/relay/tsconfig.json
COPY apps/relay/src apps/relay/src
COPY packages/core/tsconfig.json packages/core/tsconfig.json
COPY packages/core/src packages/core/src
COPY packages/models/tsconfig.json packages/models/tsconfig.json
COPY packages/models/src packages/models/src

RUN bun build apps/relay/src/index.ts --target bun --outdir apps/relay/dist

FROM oven/bun:1-slim@sha256:75cb48d65014f86c8586f86f7d909af4938c83c46138b5bd4b295f2d5f053675 AS runtime
WORKDIR /app
RUN groupadd --system app && useradd --system --gid app --no-create-home app
COPY --from=build --chown=app:app /app/apps/relay/dist ./dist
USER app
ENV NODE_ENV=production
EXPOSE 3000
ENTRYPOINT ["bun", "run", "dist/index.js"]
