# ==============================================================================
# 🀄 国粹棋牌 - Multi-Stage Dockerfile for Google Cloud Run (Go Monolithic Fullstack)
# Stage 1: Build Vue 3 Frontend with Node.js
# Stage 2: Build Go Authoritative Backend & Embed Frontend with Golang
# ==============================================================================

# Stage 1: Build Frontend
FROM node:20-alpine AS frontend-builder
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm install --no-audit --no-fund
COPY . .
RUN npm run build

# Stage 2: Build Go Backend & Assemble Monolith
FROM golang:1.22-alpine AS backend-builder
WORKDIR /app
COPY go-server/ /app/go-server/
COPY --from=frontend-builder /app/dist /app/go-server/dist
WORKDIR /app/go-server
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o mingju-single-app .

# Stage 3: Final Lightweight Runtime Image
FROM alpine:3.19
WORKDIR /app
RUN apk add --no-cache ca-certificates tzdata
ENV TZ=Asia/Shanghai

COPY --from=backend-builder /app/go-server/mingju-single-app /app/mingju-single-app
COPY --from=frontend-builder /app/dist /app/dist
COPY --from=backend-builder /app/go-server/dist /app/go-server/dist
COPY data/ /app/data/

EXPOSE 8080
ENV PORT=8080
ENV HOST="0.0.0.0"
ENV GO_ENV="production"

CMD ["./mingju-single-app"]
