FROM node:24-alpine
WORKDIR /app

RUN apk add --no-cache openssl
ENV NODE_ENV=production
ENV CHECKPOINT_DISABLE=1

# Prisma stays installed so the release job can run npm run db:migrate.
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund

COPY . .
RUN npm run build

EXPOSE 3001
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:' + (process.env.PORT || 3001) + '/api/health', { signal: AbortSignal.timeout(4000) }).then(r => process.exit(r.ok ? 0 : 1), () => process.exit(1))"

CMD ["node", "--import", "tsx", "src/index.ts"]
