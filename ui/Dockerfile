# pixel-game-ui (静态构建 + nginx 反代)
FROM node:22-bookworm AS builder
WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY index.html vite.config.ts tsconfig.json ./
COPY src ./src
# 用 tsc --noEmit 做类型检查（本仓库 tsconfig 非 project references，避免 tsc -b）
RUN npx tsc --noEmit && npx vite build

FROM nginx:1.27-alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder /app/dist /usr/share/nginx/html

EXPOSE 80