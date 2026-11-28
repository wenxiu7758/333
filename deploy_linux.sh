#!/usr/bin/env bash
# ==============================================================================
# 🀄 国粹棋牌全功能服务 - 标准 Linux PC / 云服务器纯 Go 单体全栈部署脚本
# 适用环境: Ubuntu / Debian / 通用 Linux 主机与云服务器 (x86_64 / ARM64)
# 核心架构:
#   1. 100% 纯 Go 运行时 (//go:embed all:dist 单二进制)，零 Node.js、零 PM2 依赖
#   2. 自动检测 Go >= 1.21（不足时自动安装官方 Go 工具链）与基础工具
#   3. 按需拉取 GitHub Releases 最新 dist.tar.gz 或复用本地 dist/ 嵌入二进制
#   4. 自动运行 Go 单元测试并编译 CGO_ENABLED=0 静态单二进制 mingju-single-app
#   5. 优先通过 systemd 守护进程实现开机自启；无 systemd 环境自动降级为后台守护
# 可选参数:
#   --force-build  强制重新编译 Go 单体二进制
#   --update-dist  强制重新检查并拉取 GitHub Releases 最新 dist.tar.gz
#   --skip-test    跳过 go test 单元测试
# ==============================================================================

set -e

GREEN='\033[0;32m'
AMBER='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

FORCE_BUILD=false
UPDATE_DIST=false
SKIP_TEST=false

for arg in "$@"; do
  case "$arg" in
    --force-build|--rebuild) FORCE_BUILD=true ;;
    --update-dist) UPDATE_DIST=true ;;
    --skip-test) SKIP_TEST=true ;;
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

kill_matching_procs() {
  local pattern="$1"
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    local pid="${p##*/}"
    [ "$pid" = "$$" ] && continue
    if tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -q "$pattern"; then
      kill "$pid" 2>/dev/null || true
    fi
  done
  sleep 1
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    local pid="${p##*/}"
    [ "$pid" = "$$" ] && continue
    if tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -q "$pattern"; then
      kill -9 "$pid" 2>/dev/null || true
    fi
  done
}

stop_existing_server() {
  local port="$1"
  local pids=""
  command -v pkill >/dev/null 2>&1 && { pkill -f '\.run_linux_guard\.sh' 2>/dev/null || true; }
  kill_matching_procs '\.run_linux_guard\.sh'
  if command -v lsof >/dev/null 2>&1; then
    pids=$(lsof -t -i:"$port" 2>/dev/null || true)
    if [ -n "$pids" ]; then
      $SUDO kill $pids 2>/dev/null || kill $pids 2>/dev/null || true
      sleep 1
      pids=$(lsof -t -i:"$port" 2>/dev/null || true)
      [ -n "$pids" ] && { $SUDO kill -9 $pids 2>/dev/null || kill -9 $pids 2>/dev/null || true; }
    fi
  fi
  command -v pkill >/dev/null 2>&1 && { pkill -f 'mingju-single-app' 2>/dev/null || true; }
  command -v killall >/dev/null 2>&1 && { killall mingju-single-app 2>/dev/null || true; }
  kill_matching_procs 'mingju-single-app'
  for _w in 1 2 3 4 5; do
    if command -v lsof >/dev/null 2>&1; then
      pids=$(lsof -t -i:"$port" 2>/dev/null || true)
      [ -z "$pids" ] && break
      $SUDO kill -9 $pids 2>/dev/null || kill -9 $pids 2>/dev/null || true
    fi
    sleep 1
  done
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
echo -e "${AMBER}  🐧 Linux 主机 / 云服务器 · 纯 Go 单体全栈部署 (零 Node.js)${NC}"
echo -e "${AMBER}==================================================================${NC}"

SUDO=""
if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
fi

# 1. 检测基础网络与系统工具
echo -e "\n${CYAN}[1/6] 检测基础系统软件包...${NC}"
if command -v apt-get >/dev/null 2>&1; then
  REQUIRED_PKGS=(curl git ca-certificates jq lsof tar)
  MISSING_PKGS=()
  for pkg in "${REQUIRED_PKGS[@]}"; do
    if ! dpkg -s "$pkg" >/dev/null 2>&1; then
      MISSING_PKGS+=("$pkg")
    fi
  done

  if [ ${#MISSING_PKGS[@]} -gt 0 ]; then
    echo -e "${AMBER}  -> 缺少系统软件包: ${MISSING_PKGS[*]}，正在按需安装...${NC}"
    $SUDO apt-get update -y
    $SUDO apt-get install -y --no-install-recommends "${MISSING_PKGS[@]}"
    $SUDO apt-get clean >/dev/null 2>&1 || true
    echo -e "${GREEN}  -> 缺失软件包安装完成${NC}"
  else
    echo -e "${GREEN}  -> 所有基础系统软件包均已安装，跳过 apt-get${NC}"
  fi
else
  for cmd in curl git tar; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
      echo -e "${RED}[错误] 缺少必备命令 $cmd，请先使用系统包管理器安装！${NC}"
      exit 1
    fi
  done
fi

# 2. 检测并按需安装 Go >= 1.21
echo -e "\n${CYAN}[2/6] 检测 Go 编译器环境 (要求 >= 1.21)...${NC}"
export PATH="/usr/local/go/bin:$PATH"
GO_OK=false
if command -v go >/dev/null 2>&1; then
  GO_VER=$(go version | awk '{print $3}' | sed 's/^go//')
  if version_ge_121 "$GO_VER"; then
    GO_OK=true
    echo -e "${GREEN}  -> Go 已就绪: go${GO_VER} (满足 >= 1.21，跳过安装)${NC}"
  else
    echo -e "${AMBER}  -> 当前系统 Go 版本较旧 (go${GO_VER} < 1.21)，将自动安装官方 Go 1.22...${NC}"
  fi
fi

if [ "$GO_OK" = false ]; then
  ARCH=$(uname -m)
  case "$ARCH" in
    x86_64|amd64) GO_ARCH="amd64" ;;
    aarch64|arm64) GO_ARCH="arm64" ;;
    *)
      echo -e "${RED}[错误] 不支持的 CPU 架构: $ARCH，请手动安装 Go 1.21+ 后重试。${NC}"
      exit 1
      ;;
  esac
  GO_TAR="go1.22.10.linux-${GO_ARCH}.tar.gz"
  echo -e "${AMBER}  -> 正在下载官方 ${GO_TAR}...${NC}"
  curl -fsSL "https://go.dev/dl/${GO_TAR}" -o "/tmp/${GO_TAR}"
  $SUDO rm -rf /usr/local/go
  $SUDO tar -C /usr/local -xzf "/tmp/${GO_TAR}"
  rm -f "/tmp/${GO_TAR}"
  export PATH="/usr/local/go/bin:$PATH"
  echo -e "${GREEN}  -> Go 安装完成: $(go version)${NC}"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# 3. 检查并同步前端静态包 dist/
echo -e "\n${CYAN}[3/6] 检测前端静态资源 (dist/index.html)...${NC}"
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
  echo -e "${AMBER}  -> 检测到前端源码较上次部署有更新，准备覆盖旧静态产物...${NC}"
  NEED_DIST_CHECK=true
elif [ -n "$CURRENT_PREBUILT_HASH" ] && [ "$CURRENT_PREBUILT_HASH" != "$SAVED_PREBUILT_HASH" ] && [ "$PREBUILT_INNER_HASH" = "$CURRENT_FRONTEND_HASH" ]; then
  echo -e "${AMBER}  -> 检测到仓库内置 prebuilt/dist-core.tar.gz 已更新，准备刷新 dist/...${NC}"
  NEED_DIST_CHECK=true
elif [ "$PREBUILT_INNER_HASH" = "$CURRENT_FRONTEND_HASH" ] && [ -n "$PREBUILT_BUNDLE" ] && [ "$DIST_BUNDLE" != "$PREBUILT_BUNDLE" ]; then
  echo -e "${AMBER}  -> 自愈校准: 检测到本地 dist/ (${DIST_BUNDLE:-empty}) 与当前源码预编译包 (${PREBUILT_BUNDLE}) 不一致，立即覆盖修复...${NC}"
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
    if echo "$REMOTE_URL" | grep -q "github.com"; then
      REPO_SLUG=$(echo "$REMOTE_URL" | sed -E 's#.*github\.com[:/]([^/]+/[^/]+)$#\1#' | tr -d '[:space:]')
      REPO_SLUG="${REPO_SLUG%.git}"
    fi
    if [ -n "$REPO_SLUG" ] && [ "$REPO_SLUG" != "$REMOTE_URL" ]; then
      DL_URL="https://github.com/${REPO_SLUG}/releases/download/dist-latest/dist.tar.gz"
      REMOTE_ETAG=$(curl -fsSLI --connect-timeout 8 --max-time 15 "$DL_URL" 2>/dev/null | awk 'tolower($1)=="etag:"{print $2}' | tr -d '\r' | tail -n 1 || true)
      echo -e "${AMBER}  -> 正在检查并下载远端前端静态包 dist.tar.gz...${NC}"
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
          echo -e "${GREEN}  -> 前端静态包 dist.tar.gz (${REMOTE_BUNDLE:-ok}) 校验通过并覆盖完成${NC}"
          DIST_UPDATED=true
        elif [ "$PREBUILT_INNER_HASH" = "$CURRENT_FRONTEND_HASH" ]; then
          rm -f dist.tar.gz.tmp
          echo -e "${AMBER}  -> 远端 dist-latest (${REMOTE_BUNDLE:-unknown}) 尚未同步到最新源码，改用与源码匹配的内置 prebuilt/dist-core.tar.gz！${NC}"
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
          echo -e "${AMBER}  -> 已暂用远端 dist.tar.gz (${REMOTE_BUNDLE:-unknown})，待 Actions 更新后重跑将自动刷新${NC}"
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
      echo -e "${AMBER}  -> 检测到本地存在 npm，重新执行前端 Vite 构建覆盖旧产物...${NC}"
      [ ! -d "node_modules" ] && npm install --no-audit --no-fund
      rm -rf dist
      npx vite build
      rm -rf dist/assets/aistudio dist/*.apk dist/.prebuilt-hash dist/.release-etag
      mkdir -p dist
      printf '%s' "$CURRENT_FRONTEND_HASH" > dist/.frontend-hash
    elif [ -f "prebuilt/dist-core.tar.gz" ] && tar -tzf prebuilt/dist-core.tar.gz >/dev/null 2>&1; then
      unpack_prebuilt_dist "$PREBUILT_INNER_HASH" "$CURRENT_PREBUILT_HASH"
      echo -e "${GREEN}  -> 已启用仓库内置预编译前端包 prebuilt/dist-core.tar.gz + public/ 覆盖旧产物${NC}"
    elif [ -f "go-server/dist/index.html" ]; then
      rm -rf dist && mkdir -p dist
      cp -r go-server/dist/. dist/
      echo -e "${AMBER}  -> [回退] 仅当无新构建源时从 go-server/dist 恢复静态资源${NC}"
    fi
  fi
else
  echo -e "${GREEN}  -> 前端静态包 dist/index.html (${DIST_BUNDLE:-ok}) 已就绪，跳过拉取${NC}"
fi

if [ ! -f "dist/index.html" ]; then
  echo -e "${RED}[错误] 缺少 dist/index.html，请确认仓库 Actions 已生成 dist-latest 或存在 prebuilt/dist-core.tar.gz${NC}"
  exit 1
fi

# 4. 嵌入 dist 至 go-server/dist，运行测试并编译单一静态二进制
echo -e "\n${CYAN}[4/6] 嵌入静态资源、测试并编译 Go 单二进制...${NC}"
rm -rf dist/assets/aistudio dist/*.apk
mkdir -p go-server/dist
find go-server/dist -mindepth 1 ! -name '.gitkeep' -delete 2>/dev/null || true
cp -r dist/. go-server/dist/

CURRENT_GO_HASH=$(compute_go_hash)
SAVED_GO_HASH=""
[ -f "go-server/.go-build-hash" ] && SAVED_GO_HASH=$(cat "go-server/.go-build-hash" 2>/dev/null || true)

if [ "$FORCE_BUILD" = true ] || [ ! -x "go-server/mingju-single-app" ] || [ -z "$SAVED_GO_HASH" ] || [ "$CURRENT_GO_HASH" != "$SAVED_GO_HASH" ]; then
  (
    cd go-server
    if [ "$SKIP_TEST" = false ]; then
      echo -e "${AMBER}  -> 运行 Go 单元测试 (go test ./...)...${NC}"
      go test ./...
    fi
    echo -e "${AMBER}  -> 编译单文件静态可执行程序 (CGO_ENABLED=0)...${NC}"
    CGO_ENABLED=0 go build -ldflags="-s -w" -o mingju-single-app .
  )
  chmod +x go-server/mingju-single-app
  printf '%s' "$CURRENT_GO_HASH" > go-server/.go-build-hash
  echo -e "${GREEN}  -> 编译完成: go-server/mingju-single-app ($(du -h go-server/mingju-single-app | awk '{print $1}'))${NC}"
else
  echo -e "${GREEN}  -> Go 源码与嵌入资源无变化，复用现有 go-server/mingju-single-app${NC}"
fi

# 5. 检查 .env 与 data 目录
echo -e "\n${CYAN}[5/6] 检查环境变量 (.env) 与数据目录...${NC}"
if [ -f "$HOME/.env" ]; then
  echo -e "${GREEN}  -> 检测到用户根目录配置: ~/.env${NC}"
elif [ -f ".env" ]; then
  echo -e "${GREEN}  -> 检测到项目目录已有 .env 配置文件${NC}"
else
  if [ -f ".env.example" ]; then
    cp .env.example .env
  else
    cat << 'EOF' > .env
URL=""
APP_URL=""
CLOUDFLARED_TUNNEL_TOKEN=""
TELEGRAM_BOT_TOKEN=""
ADMIN_USERNAMES="admin_username"
TELEGRAM_API_BASE=""
BOT_MODE="webhook"
WEBHOOK_URL=""
TELEGRAM_WEBHOOK_SECRET=""
ADMIN_API_SECRET=""
PORT=3000
HOST="0.0.0.0"
GO_ENV="production"
EOF
  fi
  echo -e "${AMBER}  -> 已生成 .env，请编辑填入 TELEGRAM_BOT_TOKEN、URL 及 ADMIN_API_SECRET${NC}"
fi

mkdir -p data
if [ ! -f "data/game_database.json" ]; then
  echo '{"profiles":{},"records":[],"authorizedPhones":[],"adminPhones":[],"revokedPhones":[],"adminLogs":[],"systemAnnouncements":[]}' > data/game_database.json
fi

PORT=$(read_port_from_env)

# 6. 启动/平滑重启纯 Go 守护服务 (清除任何历史 Node/PM2 残留)
echo -e "\n${CYAN}[6/6] 配置并启动 Go 单体守护服务 (端口 ${PORT})...${NC}"
if command -v pm2 >/dev/null 2>&1; then
  pm2 delete chess-server 2>/dev/null || true
fi

cat << 'EOF' > "$SCRIPT_DIR/.run_linux_server.sh"
#!/usr/bin/env bash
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
exec ./go-server/mingju-single-app
EOF
chmod +x "$SCRIPT_DIR/.run_linux_server.sh"

if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
  SERVICE_FILE="/etc/systemd/system/guocui-chess.service"
  RUN_USER=$(id -un)
  $SUDO tee "$SERVICE_FILE" >/dev/null << EOF
[Unit]
Description=Guocui Chess Go Monolithic Fullstack Server
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=${RUN_USER}
WorkingDirectory=${SCRIPT_DIR}
ExecStart=${SCRIPT_DIR}/.run_linux_server.sh
Restart=always
RestartSec=2
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
EOF
  $SUDO systemctl stop guocui-chess 2>/dev/null || true
  stop_existing_server "$PORT"
  $SUDO systemctl daemon-reload
  $SUDO systemctl enable guocui-chess >/dev/null 2>&1 || true
  $SUDO systemctl restart guocui-chess
  DAEMON_MODE="systemd (guocui-chess.service)"
else
  # 无 systemd 环境（如容器）降级为 nohup 守护循环
  if [ -f "$SCRIPT_DIR/.go_server.pid" ]; then
    OLD_GUARD_PID=$(cat "$SCRIPT_DIR/.go_server.pid" 2>/dev/null || true)
    [ -n "$OLD_GUARD_PID" ] && kill "$OLD_GUARD_PID" 2>/dev/null || true
  fi
  stop_existing_server "$PORT"
  cat << 'EOF' > "$SCRIPT_DIR/.run_linux_guard.sh"
#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
while true; do
  "$SCRIPT_DIR/.run_linux_server.sh"
  sleep 2
done
EOF
  chmod +x "$SCRIPT_DIR/.run_linux_guard.sh"
  nohup "$SCRIPT_DIR/.run_linux_guard.sh" > "$SCRIPT_DIR/go-server.log" 2>&1 &
  echo "$!" > "$SCRIPT_DIR/.go_server.pid"
  DAEMON_MODE="nohup 守护进程 (日志: ${SCRIPT_DIR}/go-server.log)"
fi

EXPECTED_BUNDLE=$(grep -oE 'index-[A-Za-z0-9_-]+\.js' dist/index.html 2>/dev/null | head -n 1 || echo "unknown")
HEALTH_OK=false
ROOT_OK=false
BUNDLE_MATCH=false
LIVE_BUNDLE=""
for _try in 1 2 3 4 5 6 7 8 9 10; do
  if curl -fsS --connect-timeout 2 "http://127.0.0.1:${PORT}/api/health" >/dev/null 2>&1; then
    HEALTH_OK=true
    LIVE_HTML=$(curl -fsS --connect-timeout 2 "http://127.0.0.1:${PORT}/" 2>/dev/null || true)
    if printf '%s' "$LIVE_HTML" | grep -q 'id="app"'; then
      ROOT_OK=true
      LIVE_BUNDLE=$(printf '%s' "$LIVE_HTML" | grep -oE 'index-[A-Za-z0-9_-]+\.js' | head -n 1 || true)
      if [ -z "$EXPECTED_BUNDLE" ] || [ "$EXPECTED_BUNDLE" = "unknown" ] || [ "$LIVE_BUNDLE" = "$EXPECTED_BUNDLE" ]; then
        BUNDLE_MATCH=true
        break
      fi
    fi
  fi
  sleep 1
done

ACTIVE_BUNDLE="${LIVE_BUNDLE:-$EXPECTED_BUNDLE}"
LAN_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{print $7}' | head -n 1 || hostname -I | awk '{print $1}')

if [ "$HEALTH_OK" = true ] && [ "$ROOT_OK" = true ] && [ "$BUNDLE_MATCH" = false ]; then
  echo -e "${RED}  -> [错误] 端口 ${PORT} 仍在响应旧前端 (${LIVE_BUNDLE:-unknown})，预期为 ${EXPECTED_BUNDLE}！${NC}"
  exit 1
elif [ "$HEALTH_OK" = true ] && [ "$ROOT_OK" = false ]; then
  echo -e "${RED}  -> [警告] /api/health 正常，但 http://127.0.0.1:${PORT}/ 返回异常状态 ($(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:${PORT}/))！${NC}"
  exit 1
elif [ "$HEALTH_OK" = false ]; then
  echo -e "${RED}  -> [警告] 端口 ${PORT} 尚未检测到健康响应，请查看日志！${NC}"
  exit 1
fi

echo -e "\n${GREEN}==================================================================${NC}"
echo -e "${GREEN}  🎉 国粹棋牌 (纯 Go 单体全栈) 已在 Linux 完成部署/增量更新！${NC}"
echo -e "${GREEN}  📦 当前前端静态包: ${ACTIVE_BUNDLE}${NC}"
echo -e "${GREEN}  ⚙️  运行守护方式: ${DAEMON_MODE}${NC}"
echo -e "${GREEN}  🖥️  本机访问地址: http://127.0.0.1:${PORT}${NC}"
echo -e "${GREEN}  🏠 局域网访问:   http://${LAN_IP:-192.168.1.x}:${PORT}${NC}"
echo -e "${AMBER}  🛠️ 常用管理与更新指令:${NC}"
echo -e "     - 拉取更新重编: git pull && ./deploy_linux.sh"
echo -e "     - 强制重编 Go:  ./deploy_linux.sh --force-build"
echo -e "     - 强制更新前端: ./deploy_linux.sh --update-dist"
if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
  echo -e "     - 查看实时日志: sudo journalctl -u guocui-chess -f"
  echo -e "     - 重启/查看状态: sudo systemctl restart guocui-chess && sudo systemctl status guocui-chess"
else
  echo -e "     - 查看实时日志: tail -f ${SCRIPT_DIR}/go-server.log"
fi
echo -e "${GREEN}==================================================================${NC}"
