# Stage 1: install production dependencies only
FROM node:22.23.5-alpine3.24 AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

# Stage 2: small runtime image
FROM node:22.23.5-alpine3.24
ENV NODE_ENV=production
WORKDIR /app

# npm and yarn are not needed at runtime, so remove them to shrink the image
# and reduce what the image scanner has to check.
RUN apk add --no-cache libcrypto3=3.5.10-r0 libssl3=3.5.10-r0 \
    && rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx \
    /usr/local/bin/corepack /opt/yarn* /usr/local/bin/yarn /usr/local/bin/yarnpkg

COPY --from=build /app/node_modules ./node_modules
COPY package.json ./
COPY src ./src

# The node user already exists in the official image.
USER node
EXPOSE 3000
CMD ["node", "src/server.js"]
