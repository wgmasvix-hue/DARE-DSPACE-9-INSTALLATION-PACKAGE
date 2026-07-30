# DSpace 9 Angular theme engine — production multi-stage build.
#
# Build:
#   docker build -t institution-dspace-angular:9.3 .
#
# Stage 1 compiles the Angular app (needs the full source tree + node_modules);
# stage 2 is the runtime image and contains ONLY the compiled output (dist/),
# runtime config and the pm2 process file — no Angular source, no
# node_modules, no build tools ship in the final image, and no build step
# ever runs on the production server.
#
# Adapted from the official dspace-angular production recipe, Dockerfile.dist
# (https://github.com/DSpace/dspace-angular/blob/dspace-9.3/Dockerfile.dist),
# with the addition of the merge-i18n step (see below) and this repo's
# 'institution' theme (src/themes/institution/) as the only application
# change — see README.md for how to actually build a theme in it. The
# original single-stage DEVELOPMENT Dockerfile this replaced is preserved
# as Dockerfile.dev for local `npm run serve` work.

FROM docker.io/node:22-alpine AS build

# Ensure Python and other build tools are available for native modules
# (needed by some node modules, especially on linux/arm64).
RUN apk --no-cache add python3 make g++

WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci

# Give the production build enough heap for a themed build of this size
# (avoids "JavaScript heap out of memory" during the optimizer/AOT pass).
ENV NODE_OPTIONS="--max_old_space_size=4096"

COPY . /app/

# DSpace's per-theme i18n overrides are NOT merged at runtime — the app's
# translate loader only ever fetches the one file at assets/i18n/<lang>.json.
# This build-time script merges src/themes/institution/assets/i18n/en.json5
# into src/assets/i18n/en.json5 before the compiler bundles it; skipping
# this step is why theme translation keys would otherwise render as raw
# keys (e.g. "repository.title.prefix") instead of their English text.
RUN npm run merge-i18n -- -s src/themes/institution/assets/i18n

RUN npm run build:prod

FROM docker.io/node:22-alpine
RUN npm install --global pm2

COPY --chown=node:node --from=build /app/dist /app/dist
COPY --chown=node:node config /app/config
COPY --chown=node:node docker/dspace-ui.json /app/dspace-ui.json

WORKDIR /app
USER node
ENV NODE_ENV=production
EXPOSE 4000
ENTRYPOINT ["pm2-runtime", "start", "dspace-ui.json"]
CMD ["--json"]
