#!/usr/bin/env bash
# ==============================================================================
# 🀄 国粹棋牌全功能服务 - Termux Ubuntu (proot-distro) 纯 Go 单体全栈部署脚本
# 适用环境: Android 手机 Termux 内安装的 proot-distro Ubuntu (glibc 环境)
# 提示: 若希望在手机端更轻量运行，推荐退出 Ubuntu 直接使用根目录 ./deploy_termux_native.sh
# 特性:
#   1. 100% 纯 Go 运行时 (//go:embed all:dist 单二进制)，零 Node.js、零 PM2 依赖
#   2. 自动安装 Go >= 1.21 与基础网络工具，拉取 dist.tar.gz 并嵌入单二进制
#   3. 使用 tmux 守护循环跑起 go-server/mingju-single-app，彻底避免 proot 下 PM2 假死
# 可选参数:
#   --force-build  强制重新编译 Go 单体二进制
#   --update-dist  强制重新拉取最新 dist.tar.gz
# ==============================================================================

set -e

GREEN='\033[0;32m'
AMBER='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

FORCE_BUILD=false
UPDATE_DIST=false

for arg in "$@"; do
  case "$arg" in
    --force-build|--rebuild) FORCE_BUILD=true ;;
    --update-dist) UPDATE_DIST=true ;;
  esac
done

calc_text_hash() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 | awk '{print $1}'
  else
    cksum | awk '{print $1"-"$2}'
  fi
}

compute_frontend_hash() {
  local files
  files=$(
    find index.html vite.config.ts tsconfig.json package.json server_url.txt src public -type f \
      ! -path 'public/assets/aistudio/*' ! -name 'app-config.json' ! -name '*.apk' ! -name '.DS_Store' 2>/dev/null | LC_ALL=C sort
  )
  if [ -z "$files" ]; then
    echo "empty"
    return
  fi
  while IFS= read -r f; do
    [ -f "$f" ] && printf '%s ' "$f" && calc_text_hash < "$f"
  done <<< "$files" | calc_text_hash
}

compute_go_hash() {
  local files
  files=$(
    {
      find go-server -maxdepth 1 -type f \( -name '*.go' -o -name 'go.mod' \) 2>/dev/null
      find go-server/dist -type f 2>/dev/null
    } | LC_ALL=C sort
  )
  if [ -z "$files" ]; then
    echo "empty"
    return
  fi
  while IFS= read -r f; do
    [ -f "$f" ] && printf '%s ' "$f" && calc_text_hash < "$f"
  done <<< "$files" | calc_text_hash
}

copy_public_assets_to_dist() {
  [ -d "public" ] || return 0
  mkdir -p dist
  local has_app_cfg=false
  [ -f "dist/app-config.json" ] && has_app_cfg=true
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    if [ "$has_app_cfg" = true ] && [ "$rel" = "app-config.json" ]; then
      continue
    fi
    mkdir -p "dist/$(dirname "$rel")"
    cp -f "public/$rel" "dist/$rel"
  done < <(
    find public -type f ! -path 'public/assets/aistudio/*' ! -name '*.apk' ! -name '.DS_Store' 2>/dev/null | sed 's#^public/##'
  )
}

unpack_prebuilt_dist() {
  local inner_hash="${1:-}"
  local prebuilt_sha="${2:-}"
  rm -rf dist
  mkdir -p dist
  tar -xzf prebuilt/dist-core.tar.gz
  copy_public_assets_to_dist
  rm -rf dist/assets/aistudio dist/*.apk dist/.release-etag
  if [ -n "$inner_hash" ]; then
    printf '%s' "$inner_hash" > dist/.frontend-hash
  elif [ -f "dist/.frontend-hash" ]; then
    :
  else
    printf '%s' "prebuilt-unhashed" > dist/.frontend-hash
  fi
  [ -n "$prebuilt_sha" ] && printf '%s' "$prebuilt_sha" > dist/.prebuilt-hash
}

read_port_from_env() {
  local port="${PORT:-}"
  if [ -z "$port" ]; then
    for env_file in "$SCRIPT_DIR/.env" "$SCRIPT_DIR/../.env" "$HOME/.env"; do
      if [ -f "$env_file" ]; then
        local val
        val=$(grep -E '^[[:space:]]*(export[[:space:]]+)?PORT=' "$env_file" | tail -n 1 | cut -d'=' -f2- | sed 's/[[:space:]]*#.*$//' | tr -d '"' | tr -d "'" | tr -d '[:space:]' || true)
        [ -n "$val" ] && port="$val"
      fi
    done
  fi
  echo "${port:-3000}"
}

version_ge_121() {
  local ver="$1"
  local major minor
  major=$(echo "$ver" | cut -d'.' -f1)
  minor=$(echo "$ver" | cut -d'.' -f2)
  [ -n "$major" ] && [ -n "$minor" ] || return 1
  if [ "$major" -gt 1 ]; then
    return 0
  elif [ "$major" -eq 1 ] && [ "$minor" -ge 21 ]; then
    return 0
  fi
  return 1
}

echo -e "${AMBER}==================================================================${NC}"
echo -e "${AMBER}  🀄 国粹棋牌 Termux Ubuntu · 纯 Go 单体全栈部署 (零 Node.js)${NC}"
echo -e "${AMBER}==================================================================${NC}"

if ! command -v apt-get >/dev/null 2>&1; then
  echo -e "${RED}[错误] 未检测到 apt 包管理器！若在原生 Termux，请改用 ./deploy_termux_native.sh${NC}"
  exit 1
fi

echo -e "\n${CYAN}[1/5] 检测基础系统软件包 (curl / git / tmux / lsof / jq)...${NC}"
REQUIRED_PKGS=(curl git ca-certificates jq nano iproute2 lsof tar tmux)
MISSING_PKGS=()
for pkg in "${REQUIRED_PKGS[@]}"; do
  if ! dpkg -s "$pkg" >/dev/null 2>&1; then
    MISSING_PKGS+=("$pkg")
  fi
done

if [ ${#MISSING_PKGS[@]} -gt 0 ]; then
  apt-get update -y
  apt-get install -y --no-install-recommends "${MISSING_PKGS[@]}"
  apt-get clean >/dev/null 2>&1 || true
else
  echo -e "${GREEN}  -> 基础软件包均已就绪，跳过 apt-get${NC}"
fi

echo -e "\n${CYAN}[2/5] 检测 Go 编译器环境 (要求 >= 1.21)...${NC}"
export PATH="/usr/local/go/bin:$PATH"
GO_OK=false
if command -v go >/dev/null 2>&1; then
  GO_VER=$(go version | awk '{print $3}' | sed 's/^go//')
  if version_ge_121 "$GO_VER"; then
    GO_OK=true
    echo -e "${GREEN}  -> Go 已就绪: go${GO_VER}${NC}"
  fi
fi

if [ "$GO_OK" = false ]; then
  ARCH=$(uname -m)
  case "$ARCH" in
    x86_64|amd64) GO_ARCH="amd64" ;;
    aarch64|arm64) GO_ARCH="arm64" ;;
    *)
      echo -e "${RED}[错误] 不支持的 CPU 架构: $ARCH${NC}"
      exit 1
      ;;
  esac
  GO_TAR="go1.22.10.linux-${GO_ARCH}.tar.gz"
  echo -e "${AMBER}  -> 正在下载官方 ${GO_TAR}...${NC}"
  curl -fsSL "https://go.dev/dl/${GO_TAR}" -o "/tmp/${GO_TAR}"
  rm -rf /usr/local/go
  tar -C /usr/local -xzf "/tmp/${GO_TAR}"
  rm -f "/tmp/${GO_TAR}"
  export PATH="/usr/local/go/bin:$PATH"
  echo -e "${GREEN}  -> Go 安装完成: $(go version)${NC}"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo -e "\n${CYAN}[3/5] 同步前端静态资源 dist/ 并编译 Go 单体二进制...${NC}"
CURRENT_FRONTEND_HASH=$(compute_frontend_hash)
SAVED_FRONTEND_HASH=""
[ -f "dist/.frontend-hash" ] && SAVED_FRONTEND_HASH=$(cat "dist/.frontend-hash" 2>/dev/null || true)

CURRENT_PREBUILT_HASH=""
PREBUILT_INNER_HASH=""
PREBUILT_BUNDLE=""
if [ -f "prebuilt/dist-core.tar.gz" ] && tar -tzf prebuilt/dist-core.tar.gz >/dev/null 2>&1; then
  CURRENT_PREBUILT_HASH=$(calc_text_hash < "prebuilt/dist-core.tar.gz")
  PREBUILT_INNER_HASH=$(tar -xOf prebuilt/dist-core.tar.gz dist/.frontend-hash 2>/dev/null | tr -d '[:space:]' || true)
  PREBUILT_BUNDLE=$(tar -xOf prebuilt/dist-core.tar.gz dist/index.html 2>/dev/null | grep -oE 'index-[A-Za-z0-9_-]+\.js' | head -n 1 || true)
fi

SAVED_PREBUILT_HASH=""
[ -f "dist/.prebuilt-hash" ] && SAVED_PREBUILT_HASH=$(cat "dist/.prebuilt-hash" 2>/dev/null || true)

DIST_BUNDLE=""
[ -f "dist/index.html" ] && DIST_BUNDLE=$(grep -oE 'index-[A-Za-z0-9_-]+\.js' dist/index.html 2>/dev/null | head -n 1 || true)

NEED_DIST_CHECK=false
if [ "$UPDATE_DIST" = true ] || [ ! -f "dist/index.html" ]; then
  NEED_DIST_CHECK=true
elif [ -z "$SAVED_FRONTEND_HASH" ] || [ "$CURRENT_FRONTEND_HASH" != "$SAVED_FRONTEND_HASH" ]; then
  NEED_DIST_CHECK=true
elif [ -n "$CURRENT_PREBUILT_HASH" ] && [ "$CURRENT_PREBUILT_HASH" != "$SAVED_PREBUILT_HASH" ] && [ "$PREBUILT_INNER_HASH" = "$CURRENT_FRONTEND_HASH" ]; then
  NEED_DIST_CHECK=true
elif [ "$PREBUILT_INNER_HASH" = "$CURRENT_FRONTEND_HASH" ] && [ -n "$PREBUILT_BUNDLE" ] && [ "$DIST_BUNDLE" != "$PREBUILT_BUNDLE" ]; then
  NEED_DIST_CHECK=true
fi

if [ "$NEED_DIST_CHECK" = true ]; then
  DIST_UPDATED=false

  if [ "$UPDATE_DIST" = false ] && [ -n "$PREBUILT_INNER_HASH" ] && [ "$PREBUILT_INNER_HASH" = "$CURRENT_FRONTEND_HASH" ]; then
    unpack_prebuilt_dist "$PREBUILT_INNER_HASH" "$CURRENT_PREBUILT_HASH"
    echo -e "${GREEN}  -> 仓库内置预编译包 prebuilt/dist-core.tar.gz 与当前源码完全一致 (${PREBUILT_BUNDLE:-ok})，已更新 dist/！${NC}"
    DIST_UPDATED=true
  fi

  if [ "$DIST_UPDATED" = false ]; then
    REMOTE_URL=$(git config --get remote.origin.url 2>/dev/null || true)
    REPO_SLUG=""
    if [[ "$REMOTE_URL" =~ github\.com[:/]([^/]+/[^/]+?)(\.git)?$ ]]; then
      REPO_SLUG="${BASH_REMATCH[1]}"
      REPO_SLUG="${REPO_SLUG%.git}"
    fi
    if [ -n "$REPO_SLUG" ]; then
      DL_URL="https://github.com/${REPO_SLUG}/releases/download/dist-latest/dist.tar.gz"
      REMOTE_ETAG=$(curl -fsSLI --connect-timeout 8 --max-time 15 "$DL_URL" 2>/dev/null | awk 'tolower($1)=="etag:"{print $2}' | tr -d '\r' | tail -n 1 || true)
      echo -e "${AMBER}  -> 正在下载最新前端静态包 dist.tar.gz...${NC}"
      rm -f dist.tar.gz.tmp
      DL_OK=false
      if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
        gh release download dist-latest -R "$REPO_SLUG" -p "dist.tar.gz" -O dist.tar.gz.tmp >/dev/null 2>&1 && DL_OK=true || DL_OK=false
      fi
      if [ "$DL_OK" = false ]; then
        CURL_ARGS=(-fsSL --connect-timeout 10 --max-time 45)
        [ -n "${GITHUB_TOKEN:-}" ] && CURL_ARGS+=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
        curl "${CURL_ARGS[@]}" "$DL_URL" -o dist.tar.gz.tmp 2>/dev/null && DL_OK=true || DL_OK=false
      fi
      if [ "$DL_OK" = true ] && tar -tzf dist.tar.gz.tmp >/dev/null 2>&1; then
        REMOTE_INNER_HASH=$(tar -xOf dist.tar.gz.tmp dist/.frontend-hash 2>/dev/null | tr -d '[:space:]' || true)
        REMOTE_BUNDLE=$(tar -xOf dist.tar.gz.tmp dist/index.html 2>/dev/null | grep -oE 'index-[A-Za-z0-9_-]+\.js' | head -n 1 || true)
        if [ "$REMOTE_INNER_HASH" = "$CURRENT_FRONTEND_HASH" ]; then
          rm -rf dist
          tar -xzf dist.tar.gz.tmp
          rm -f dist.tar.gz.tmp
          mkdir -p dist
          rm -rf dist/assets/aistudio dist/*.apk dist/.prebuilt-hash
          printf '%s' "$CURRENT_FRONTEND_HASH" > dist/.frontend-hash
          [ -n "$REMOTE_ETAG" ] && printf '%s' "$REMOTE_ETAG" > dist/.release-etag
          DIST_UPDATED=true
        elif [ "$PREBUILT_INNER_HASH" = "$CURRENT_FRONTEND_HASH" ]; then
          rm -f dist.tar.gz.tmp
          unpack_prebuilt_dist "$PREBUILT_INNER_HASH" "$CURRENT_PREBUILT_HASH"
          DIST_UPDATED=true
        elif ! command -v npm >/dev/null 2>&1; then
          rm -rf dist
          tar -xzf dist.tar.gz.tmp
          rm -f dist.tar.gz.tmp
          mkdir -p dist
          rm -rf dist/assets/aistudio dist/*.apk dist/.prebuilt-hash
          printf '%s' "${REMOTE_INNER_HASH:-stale-remote}" > dist/.frontend-hash
          [ -n "$REMOTE_ETAG" ] && printf '%s' "$REMOTE_ETAG" > dist/.release-etag
          DIST_UPDATED=true
        else
          rm -f dist.tar.gz.tmp
        fi
      else
        rm -f dist.tar.gz.tmp
      fi
    fi
  fi

  if [ "$DIST_UPDATED" = false ]; then
    if command -v npm >/dev/null 2>&1; then
      [ ! -d "node_modules" ] && npm install --no-audit --no-fund
      rm -rf dist && npx vite build
      rm -rf dist/assets/aistudio dist/*.apk dist/.prebuilt-hash dist/.release-etag
      mkdir -p dist
      printf '%s' "$CURRENT_FRONTEND_HASH" > dist/.frontend-hash
    elif [ -f "prebuilt/dist-core.tar.gz" ] && tar -tzf prebuilt/dist-core.tar.gz >/dev/null 2>&1; then
      unpack_prebuilt_dist "$PREBUILT_INNER_HASH" "$CURRENT_PREBUILT_HASH"
      echo -e "${GREEN}  -> 已启用仓库内置预编译前端包 prebuilt/dist-core.tar.gz + public/ 覆盖旧产物${NC}"
    elif [ -f "go-server/dist/index.html" ]; then
      rm -rf dist && mkdir -p dist && cp -r go-server/dist/. dist/
    fi
  fi
else
  echo -e "${GREEN}  -> 前端静态包 dist/index.html (${DIST_BUNDLE:-ok}) 已是最新，跳过重复拉取${NC}"
fi

if [ ! -f "dist/index.html" ]; then
  echo -e "${RED}[错误] 缺少 dist/index.html，请从 GitHub Releases 下载 dist.tar.gz 或保留 prebuilt/dist-core.tar.gz${NC}"
  exit 1
fi

rm -rf dist/assets/aistudio dist/*.apk
mkdir -p go-server/dist
find go-server/dist -mindepth 1 ! -name '.gitkeep' -delete 2>/dev/null || true
cp -r dist/. go-server/dist/

CURRENT_GO_HASH=$(compute_go_hash)
SAVED_GO_HASH=""
[ -f "go-server/.go-build-hash" ] && SAVED_GO_HASH=$(cat "go-server/.go-build-hash" 2>/dev/null || true)

if [ "$FORCE_BUILD" = true ] || [ ! -x "go-server/mingju-single-app" ] || [ -z "$SAVED_GO_HASH" ] || [ "$CURRENT_GO_HASH" != "$SAVED_GO_HASH" ]; then
  echo -e "${AMBER}  -> 正在编译纯 Go 单二进制 (go-server/mingju-single-app)...${NC}"
  (cd go-server && CGO_ENABLED=0 go build -ldflags="-s -w" -o mingju-single-app .)
  chmod +x go-server/mingju-single-app
  printf '%s' "$CURRENT_GO_HASH" > go-server/.go-build-hash
else
  echo -e "${GREEN}  -> 复用现有 go-server/mingju-single-app${NC}"
fi

echo -e "\n${CYAN}[4/5] 检查环境变量 (.env) 与数据目录...${NC}"
if [ ! -f ".env" ] && [ ! -f "$HOME/.env" ]; then
  if [ -f ".env.example" ]; then
    cp .env.example .env
  else
    cat << 'EOF' > .env
URL=""
APP_URL=""
BOT_MODE="auto"
TELEGRAM_BOT_TOKEN=""
ADMIN_USERNAMES="admin_username"
TELEGRAM_WEBHOOK_SECRET=""
ADMIN_API_SECRET=""
PORT=3000
HOST="0.0.0.0"
GO_ENV="production"
EOF
  fi
  echo -e "${AMBER}  -> 已生成 .env，请编辑填入 TELEGRAM_BOT_TOKEN${NC}"
fi

mkdir -p data
if [ ! -f "data/game_database.json" ]; then
  echo '{"profiles":{},"records":[],"authorizedPhones":[],"adminPhones":[],"revokedPhones":[],"adminLogs":[],"systemAnnouncements":[]}' > data/game_database.json
fi

PORT=$(read_port_from_env)

echo -e "\n${CYAN}[5/5] 使用 tmux 启动纯 Go 单体全栈服务 (端口 ${PORT})...${NC}"
if command -v pm2 >/dev/null 2>&1; then
  pm2 delete chess-server 2>/dev/null || true
fi
tmux kill-session -t chess-ubuntu 2>/dev/null || true
command -v pkill >/dev/null 2>&1 && { pkill -f '\.run_ubuntu_server\.sh' 2>/dev/null || true; }
if command -v lsof >/dev/null 2>&1; then
  OLD_PID=$(lsof -t -i:"$PORT" 2>/dev/null || true)
  [ -n "$OLD_PID" ] && kill -9 $OLD_PID 2>/dev/null || true
fi
command -v pkill >/dev/null 2>&1 && { pkill -f 'mingju-single-app' 2>/dev/null || true; }
command -v killall >/dev/null 2>&1 && { killall mingju-single-app 2>/dev/null || true; }
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  pid="${p##*/}"
  [ "$pid" = "$$" ] && continue
  if tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -qE 'mingju-single-app|\.run_ubuntu_server\.sh'; then
    kill -9 "$pid" 2>/dev/null || true
  fi
done
sleep 1

cat << 'EOF' > "$SCRIPT_DIR/.run_ubuntu_server.sh"
#!/usr/bin/env bash
trap 'exit 0' INT TERM HUP
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
if [ -z "${PORT:-}" ]; then
  _has_env_port=false
  for _ef in "$SCRIPT_DIR/.env" "$SCRIPT_DIR/../.env" "$HOME/.env"; do
    if [ -f "$_ef" ] && grep -Eq '^[[:space:]]*(export[[:space:]]+)?PORT=[[:space:]]*[^#[:space:]]+' "$_ef"; then
      _has_env_port=true
      break
    fi
  done
  [ "$_has_env_port" = false ] && export PORT=3000
fi
while true; do
  ./go-server/mingju-single-app
  sleep 2
done
EOF
chmod +x "$SCRIPT_DIR/.run_ubuntu_server.sh"

tmux new-session -d -s chess-ubuntu -n server "bash \"$SCRIPT_DIR/.run_ubuntu_server.sh\""

EXPECTED_BUNDLE=$(grep -oE 'index-[A-Za-z0-9_-]+\.js' dist/index.html 2>/dev/null | head -n 1 || echo "unknown")
LIVE_BUNDLE=""
BUNDLE_MATCH=false
for _try in 1 2 3 4 5 6 7 8 9 10; do
  LIVE_HTML=$(curl -fsS --connect-timeout 2 "http://127.0.0.1:${PORT}/" 2>/dev/null || true)
  if printf '%s' "$LIVE_HTML" | grep -q 'id="app"'; then
    LIVE_BUNDLE=$(printf '%s' "$LIVE_HTML" | grep -oE 'index-[A-Za-z0-9_-]+\.js' | head -n 1 || true)
    if [ -z "$EXPECTED_BUNDLE" ] || [ "$EXPECTED_BUNDLE" = "unknown" ] || [ "$LIVE_BUNDLE" = "$EXPECTED_BUNDLE" ]; then
      BUNDLE_MATCH=true
      break
    fi
  fi
  sleep 1
done

if [ "$BUNDLE_MATCH" = false ]; then
  echo -e "${RED}[错误] 端口 ${PORT} 实测前端包 (${LIVE_BUNDLE:-none}) 与预期 (${EXPECTED_BUNDLE}) 不符！${NC}"
  exit 1
fi

LAN_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{print $7}' | head -n 1 || hostname -I | awk '{print $1}')

echo -e "\n${GREEN}==================================================================${NC}"
echo -e "${GREEN}  🎉 国粹棋牌 (纯 Go 单体全栈) 已在 Termux Ubuntu 启动成功！${NC}"
echo -e "${GREEN}  📦 实测在线前端包: ${LIVE_BUNDLE:-$EXPECTED_BUNDLE}${NC}"
echo -e "${GREEN}  📱 手机本机访问:   http://127.0.0.1:${PORT}${NC}"
echo -e "${GREEN}  🏠 局域网好友对战: http://${LAN_IP:-192.168.1.x}:${PORT}${NC}"
echo -e "${AMBER}  🛠️ 常用指令:${NC}"
echo -e "     - 代码更新刷新: bash deploy_ubuntu.sh"
echo -e "     - 查看实时日志: tmux attach -t chess-ubuntu"
echo -e "${GREEN}==================================================================${NC}"
