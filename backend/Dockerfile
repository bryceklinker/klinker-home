FROM oven/bun:1@sha256:7c8e62d7fb0b0b5178cc4396ed24f026591ddbff6ce654ff1022acf195bb581b AS build
WORKDIR /app
COPY package.json bun.lock ./
RUN bun install --frozen-lockfile
COPY tsconfig.json ./
COPY src ./src
RUN bun build ./src/index.ts --target bun --outdir dist

FROM oven/bun:1-slim@sha256:75cb48d65014f86c8586f86f7d909af4938c83c46138b5bd4b295f2d5f053675 AS runtime
WORKDIR /app
RUN groupadd --system app && useradd --system --gid app --no-create-home app
COPY --from=build --chown=app:app /app/dist ./dist
USER app
ENV NODE_ENV=production
EXPOSE 3000
ENTRYPOINT ["bun", "run", "dist/index.js"]
