#!/data/data/com.termux/files/usr/bin/bash
# ==============================================================================
# 🀄 国粹棋牌全功能服务 - Android Termux 纯 Go 单体全栈一键部署 / 增量更新脚本
# 适用环境: Android 手机原生 Termux (直接 git clone 后运行即可，无需 Node.js / 容器)
# 架构特性:
#   - 100% 纯 Go 单体全栈服务端 (//go:embed all:dist 内嵌前端与全部音频资源)
#   - 零 Node.js、零 npm、零 PM2 依赖，内存占用约 15~30MB，秒级原生编译
#   - 严格校验源码指纹与前端包内嵌指纹，杜绝旧 Release 假标记覆盖新界面
#   - 保持已有 Cloudflare Tunnel 隧道不断线，无竞态热重启 Go 后端并校验实际响应包
# 可选参数:
#   --force-build  强制重新编译 Go 单体二进制
#   --update-dist  强制重新检查并拉取 GitHub Releases 最新 dist.tar.gz
#   --restart-all  强制重建 tmux 会话（同时重启 Go 服务与隧道）
# ==============================================================================

set -e

GREEN='\033[0;32m'
AMBER='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

FORCE_BUILD=false
UPDATE_DIST=false
RESTART_ALL=false

for arg in "$@"; do
  case "$arg" in
    --force-build|--rebuild) FORCE_BUILD=true ;;
    --update-dist) UPDATE_DIST=true ;;
    --restart-all) RESTART_ALL=true ;;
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
  # 0. 清理任何历史 PM2 残留
  if command -v pm2 >/dev/null 2>&1; then
    pm2 delete chess-server 2>/dev/null || true
  fi

  # 1. 先停外层守护脚本，防止拉起旧二进制竞态
  command -v pkill >/dev/null 2>&1 && { pkill -f '\.run_termux_server\.sh' 2>/dev/null || true; }
  kill_matching_procs '\.run_termux_server\.sh'

  # 2. 再停占用端口及所有 mingju-single-app 实例
  if command -v lsof >/dev/null 2>&1; then
    pids=$(lsof -t -i:"$port" 2>/dev/null || true)
    if [ -n "$pids" ]; then
      kill $pids 2>/dev/null || true
      sleep 1
      pids=$(lsof -t -i:"$port" 2>/dev/null || true)
      [ -n "$pids" ] && kill -9 $pids 2>/dev/null || true
    fi
  fi
  command -v fuser >/dev/null 2>&1 && { fuser -k "${port}/tcp" 2>/dev/null || true; }
  command -v pkill >/dev/null 2>&1 && { pkill -f 'mingju-single-app' 2>/dev/null || true; }
  command -v killall >/dev/null 2>&1 && { killall mingju-single-app 2>/dev/null || true; }
  kill_matching_procs 'mingju-single-app'

  # 3. 确认端口已彻底释放
  for _w in 1 2 3 4 5; do
    if command -v lsof >/dev/null 2>&1; then
      pids=$(lsof -t -i:"$port" 2>/dev/null || true)
      [ -z "$pids" ] && break
      kill -9 $pids 2>/dev/null || true
    fi
    sleep 1
  done
}

echo -e "${AMBER}==================================================================${NC}"
echo -e "${AMBER}  📱 Android Termux 纯 Go 单体全栈部署 (零 Node.js · 秒级编译)${NC}"
echo -e "${AMBER}==================================================================${NC}"

if [ -z "$PREFIX" ] || [[ "$PREFIX" != *"com.termux"* ]]; then
  echo -e "${RED}[提示] 当前似乎不在 Termux 终端中。若是 Linux 电脑或云服务器，请改用 deploy_linux.sh！${NC}"
fi

# 1. 唤醒锁
echo -e "\n${CYAN}[1/6] 申请 Termux 唤醒锁...${NC}"
if command -v termux-wake-lock >/dev/null 2>&1; then
  termux-wake-lock 2>/dev/null || true
  echo -e "${GREEN}  -> 已激活 termux-wake-lock 唤醒守护${NC}"
else
  echo -e "${AMBER}  -> 未检测到 termux-wake-lock，请在系统设置中关闭 Termux 电池优化${NC}"
fi

# 2. 按需安装 Termux 原生 Go 工具链与隧道组件
echo -e "\n${CYAN}[2/6] 检测 Termux 原生软件包 (golang / cloudflared / tmux)...${NC}"
PKG_CHECKS=(
  "go:golang"
  "git:git"
  "curl:curl"
  "jq:jq"
  "tmux:tmux"
  "lsof:lsof"
  "tar:tar"
  "cloudflared:cloudflared"
)
MISSING_PKGS=()
for entry in "${PKG_CHECKS[@]}"; do
  cmd="${entry%%:*}"
  pkg="${entry##*:}"
  if ! command -v "$cmd" >/dev/null 2>&1 && ! dpkg -s "$pkg" >/dev/null 2>&1; then
    MISSING_PKGS+=("$pkg")
  fi
done

if [ ${#MISSING_PKGS[@]} -gt 0 ]; then
  echo -e "${AMBER}  -> 缺少软件包: ${MISSING_PKGS[*]}，正在按需安装...${NC}"
  pkg update -y
  pkg install -y "${MISSING_PKGS[@]}"
  pkg clean >/dev/null 2>&1 || true
  echo -e "${GREEN}  -> 缺失软件包安装完成，并已清理 pkg 缓存${NC}"
else
  echo -e "${GREEN}  -> 所有必备软件包均已安装，跳过 pkg update / pkg install${NC}"
fi
echo -e "${GREEN}  -> Go: $(go version)${NC}"
if command -v cloudflared >/dev/null 2>&1; then
  echo -e "${GREEN}  -> cloudflared: $(cloudflared --version | head -n 1)${NC}"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# 3. 同步前端静态包 dist/ (校验源码指纹与包内实际指纹，严禁旧包假标记)
echo -e "\n${CYAN}[3/6] 检测并同步前端静态资源 (dist/index.html)...${NC}"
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
  echo -e "${AMBER}  -> 检测到前端源码指纹变更，准备更新 dist/ 静态产物...${NC}"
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

  # 优先命中与当前源码指纹完全一致的仓库内置 prebuilt/dist-core.tar.gz（零网络误差，百分百匹配 src/）
  if [ "$UPDATE_DIST" = false ] && [ -n "$PREBUILT_INNER_HASH" ] && [ "$PREBUILT_INNER_HASH" = "$CURRENT_FRONTEND_HASH" ]; then
    unpack_prebuilt_dist "$PREBUILT_INNER_HASH" "$CURRENT_PREBUILT_HASH"
    echo -e "${GREEN}  -> 仓库内置预编译包 prebuilt/dist-core.tar.gz 与当前源码完全一致 (${PREBUILT_BUNDLE:-ok})，已更新 dist/！${NC}"
    DIST_UPDATED=true
  fi

  # 若未直接命中本地精确预编译包（或显式指定 --update-dist），检查远端 GitHub Releases dist.tar.gz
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

      echo -e "${AMBER}  -> 正在检查远端 GitHub Releases (dist-latest/dist.tar.gz)...${NC}"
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
          echo -e "${GREEN}  -> 远端前端包 dist.tar.gz 指纹与当前源码完全一致 (${REMOTE_BUNDLE:-ok})，已更新 dist/！${NC}"
          DIST_UPDATED=true
        elif [ "$PREBUILT_INNER_HASH" = "$CURRENT_FRONTEND_HASH" ]; then
          rm -f dist.tar.gz.tmp
          echo -e "${AMBER}  -> [提示] 远端 dist-latest (${REMOTE_BUNDLE:-unknown}) 尚未同步到最新源码，自动改用与源码精确匹配的内置 prebuilt/dist-core.tar.gz (${PREBUILT_BUNDLE:-ok})！${NC}"
          unpack_prebuilt_dist "$PREBUILT_INNER_HASH" "$CURRENT_PREBUILT_HASH"
          DIST_UPDATED=true
        else
          echo -e "${AMBER}  -> [注意] 远端 dist.tar.gz (${REMOTE_BUNDLE:-unknown}) 指纹与当前 src/ 不完全一致 (${REMOTE_INNER_HASH:-none} != ${CURRENT_FRONTEND_HASH:0:12})。${NC}"
          if ! command -v npm >/dev/null 2>&1; then
            rm -rf dist
            tar -xzf dist.tar.gz.tmp
            rm -f dist.tar.gz.tmp
            mkdir -p dist
            rm -rf dist/assets/aistudio dist/*.apk dist/.prebuilt-hash
            printf '%s' "${REMOTE_INNER_HASH:-stale-remote}" > dist/.frontend-hash
            [ -n "$REMOTE_ETAG" ] && printf '%s' "$REMOTE_ETAG" > dist/.release-etag
            echo -e "${AMBER}  -> 已暂用远端 dist.tar.gz（保留其真实指纹标记，待 Actions 编译完成后再次运行脚本将自动升级）。${NC}"
            DIST_UPDATED=true
          else
            rm -f dist.tar.gz.tmp
          fi
        fi
      else
        rm -f dist.tar.gz.tmp
      fi
    fi
  fi

  # 若远端未命中精确版本且本机有 npm，优先本地 Vite 构建
  if [ "$DIST_UPDATED" = false ] && command -v npm >/dev/null 2>&1; then
    echo -e "${AMBER}  -> 尝试使用本地 npm 执行 Vite 构建最新前端...${NC}"
    set +e
    [ ! -d "node_modules" ] && npm install --no-audit --no-fund
    rm -rf dist && npx vite build
    BUILD_RES=$?
    set -e
    if [ $BUILD_RES -eq 0 ] && [ -f "dist/index.html" ]; then
      rm -rf dist/assets/aistudio dist/*.apk dist/.prebuilt-hash dist/.release-etag
      printf '%s' "$CURRENT_FRONTEND_HASH" > dist/.frontend-hash
      echo -e "${GREEN}  -> 本地 Vite 构建成功！${NC}"
      DIST_UPDATED=true
    else
      echo -e "${RED}  -> [警告] npm 编译失败或因移动端架构受限，回退使用 prebuilt/dist-core.tar.gz...${NC}"
    fi
  fi

  # 最终离线/回退使用 prebuilt/dist-core.tar.gz
  if [ "$DIST_UPDATED" = false ] && [ -f "prebuilt/dist-core.tar.gz" ] && tar -tzf prebuilt/dist-core.tar.gz >/dev/null 2>&1; then
    unpack_prebuilt_dist "$PREBUILT_INNER_HASH" "$CURRENT_PREBUILT_HASH"
    echo -e "${GREEN}  -> 已启用仓库内置预编译前端包 prebuilt/dist-core.tar.gz + public/ (${PREBUILT_BUNDLE:-ok})！${NC}"
    DIST_UPDATED=true
  fi

  if [ "$DIST_UPDATED" = false ] && [ -f "go-server/dist/index.html" ] && [ ! -f "dist/index.html" ]; then
    rm -rf dist && mkdir -p dist
    cp -r go-server/dist/. dist/
    echo -e "${AMBER}  -> [回退] 从 go-server/dist 恢复前端静态资源${NC}"
    DIST_UPDATED=true
  fi
else
  echo -e "${GREEN}  -> 前端静态包 dist/index.html (${DIST_BUNDLE:-ok}) 与当前源码指纹一致，跳过更新${NC}"
fi

if [ ! -f "dist/index.html" ]; then
  echo -e "${RED}[错误] 缺少 dist/index.html，无法嵌入 Go 单二进制。请确认仓库 Actions 已生成 dist-latest 或存在 prebuilt/dist-core.tar.gz${NC}"
  exit 1
fi

# 4. 同步 dist -> go-server/dist 并增量编译 Go 单体二进制
echo -e "\n${CYAN}[4/6] 嵌入静态资源并编译 Go 单体全栈二进制...${NC}"
rm -rf dist/assets/aistudio dist/*.apk
mkdir -p go-server/dist
find go-server/dist -mindepth 1 ! -name '.gitkeep' -delete 2>/dev/null || true
cp -r dist/. go-server/dist/

CURRENT_GO_HASH=$(compute_go_hash)
SAVED_GO_HASH=""
[ -f "go-server/.go-build-hash" ] && SAVED_GO_HASH=$(cat "go-server/.go-build-hash" 2>/dev/null || true)

if [ "$FORCE_BUILD" = true ] || [ ! -x "go-server/mingju-single-app" ] || [ -z "$SAVED_GO_HASH" ] || [ "$CURRENT_GO_HASH" != "$SAVED_GO_HASH" ]; then
  echo -e "${AMBER}  -> 正在编译纯 Go 单二进制 (go-server/mingju-single-app)...${NC}"
  (
    cd go-server
    CGO_ENABLED=0 go build -ldflags="-s -w" -o mingju-single-app .
  )
  chmod +x go-server/mingju-single-app
  printf '%s' "$CURRENT_GO_HASH" > go-server/.go-build-hash
  echo -e "${GREEN}  -> 编译完成: go-server/mingju-single-app ($(du -h go-server/mingju-single-app | awk '{print $1}'))${NC}"
else
  echo -e "${GREEN}  -> Go 源码与嵌入资源无变化，复用现有 go-server/mingju-single-app${NC}"
fi

# 5. 初始化 Termux 根目录 ~/.env 与 data 目录
echo -e "\n${CYAN}[5/6] 检查环境变量 (优先 Termux 根目录 ~/.env) 与数据目录...${NC}"
TERMUX_ENV="$HOME/.env"
LOCAL_ENV="$SCRIPT_DIR/.env"

if [ -f "$TERMUX_ENV" ]; then
  echo -e "${GREEN}  -> 已检测到 Termux 根目录配置: ~/.env${NC}"
elif [ -f "$LOCAL_ENV" ]; then
  echo -e "${GREEN}  -> 已检测到项目目录配置: $LOCAL_ENV${NC}"
  echo -e "${AMBER}  -> 提示: 建议执行 mv \"$LOCAL_ENV\" \"$TERMUX_ENV\" 移至 Termux 根目录，删库重拉也不会丢失配置${NC}"
else
  if [ -f ".env.example" ]; then
    cp .env.example "$TERMUX_ENV"
  else
    cat << 'EOF' > "$TERMUX_ENV"
URL=""
APP_URL=""
CLOUDFLARED_TUNNEL_TOKEN=""
CLOUDFLARED_PROTOCOL="http2"
CLOUDFLARED_EDGE_IP="4"
CLOUDFLARED_HA_CONNECTIONS="2"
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
  echo -e "${AMBER}  -> 已在 Termux 根目录生成配置文件: ~/.env${NC}"
  echo -e "${AMBER}  -> 请执行 nano ~/.env 填写 CLOUDFLARED_TUNNEL_TOKEN、URL 与机器人密钥${NC}"
fi

mkdir -p data
if [ ! -f "data/game_database.json" ]; then
  echo '{"profiles":{},"records":[],"authorizedPhones":[],"adminPhones":[],"revokedPhones":[],"adminLogs":[],"systemAnnouncements":[]}' > data/game_database.json
fi

PORT=$(read_port_from_env)

# 6. 使用 tmux 启动/无竞态平滑重启纯 Go 服务与隧道
echo -e "\n${CYAN}[6/6] 配置并启动 tmux 常驻守护 (chess-native)...${NC}"

cat << 'EOF' > "$SCRIPT_DIR/.run_termux_server.sh"
#!/data/data/com.termux/files/usr/bin/bash
trap 'exit 0' INT TERM HUP
termux-wake-lock 2>/dev/null || true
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
  echo "[$(date '+%F %T')] 🚀 启动国粹棋牌 Go 单体全栈服务端 (./go-server/mingju-single-app)..."
  ./go-server/mingju-single-app
  echo "[$(date '+%F %T')] ⚠️ Go 服务端退出，2 秒后自动拉起..."
  sleep 2
done
EOF
chmod +x "$SCRIPT_DIR/.run_termux_server.sh"

OLD_TUNNEL_HASH=""
[ -f "$SCRIPT_DIR/.run_termux_tunnel.sh" ] && OLD_TUNNEL_HASH=$(calc_text_hash < "$SCRIPT_DIR/.run_termux_tunnel.sh")

cat << 'EOF' > "$SCRIPT_DIR/.run_termux_tunnel.sh"
#!/data/data/com.termux/files/usr/bin/bash
trap 'exit 0' INT TERM HUP
termux-wake-lock 2>/dev/null || true
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 按与 Go 服务端一致的优先级加载环境变量 (Termux 根目录 ~/.env 优先)
for env_file in "$SCRIPT_DIR/.env" "$SCRIPT_DIR/../.env" "$HOME/.env"; do
  if [ -f "$env_file" ]; then
    set -a
    . "$env_file"
    set +a
  fi
done

PORT="${PORT:-3000}"
TOKEN="${CLOUDFLARED_TUNNEL_TOKEN:-$TUNNEL_TOKEN}"
CF_PROTO="${CLOUDFLARED_PROTOCOL:-http2}"
CF_EDGE_IP="${CLOUDFLARED_EDGE_IP:-4}"
CF_HA="${CLOUDFLARED_HA_CONNECTIONS:-2}"

if [ -n "$TOKEN" ]; then
  while true; do
    echo "[$(date '+%F %T')] 🌐 读取 ~/.env Token 启动 Cloudflare Tunnel (协议: ${CF_PROTO}, IPv${CF_EDGE_IP}, 连接数: ${CF_HA})..."
    cloudflared tunnel --edge-ip-version "$CF_EDGE_IP" --protocol "$CF_PROTO" --ha-connections "$CF_HA" run --token "$TOKEN"
    echo "[$(date '+%F %T')] ⚠️ 隧道断开，3 秒后自动重连..."
    sleep 3
  done
elif [ -f "$HOME/.cloudflared/config.yml" ]; then
  while true; do
    echo "[$(date '+%F %T')] 🌐 启动配置文件模式 Cloudflare Tunnel (协议: ${CF_PROTO}, IPv${CF_EDGE_IP}, 连接数: ${CF_HA})..."
    cloudflared tunnel --edge-ip-version "$CF_EDGE_IP" --protocol "$CF_PROTO" --ha-connections "$CF_HA" run
    echo "[$(date '+%F %T')] ⚠️ 隧道断开，3 秒后自动重连..."
    sleep 3
  done
else
  echo "[提示] 未在 ~/.env 中检测到 CLOUDFLARED_TUNNEL_TOKEN，且不存在 ~/.cloudflared/config.yml。"
  echo "请编辑 ~/.env 填入 CLOUDFLARED_TUNNEL_TOKEN=\"你的Token\" 后执行："
  echo "  ./deploy_termux_native.sh --restart-all"
  echo "或直接在此窗口运行临时测试域名："
  echo "  cloudflared tunnel --edge-ip-version 4 --protocol http2 --url http://127.0.0.1:${PORT}"
  exec bash
fi
EOF
chmod +x "$SCRIPT_DIR/.run_termux_tunnel.sh"
NEW_TUNNEL_HASH=$(calc_text_hash < "$SCRIPT_DIR/.run_termux_tunnel.sh")

if [ "$RESTART_ALL" = false ] && tmux has-session -t chess-native 2>/dev/null && [ "$OLD_TUNNEL_HASH" = "$NEW_TUNNEL_HASH" ]; then
  echo -e "${GREEN}  -> 检测到隧道会话已在运行，无竞态热重启 Go 单体后端服务（保持隧道不断线）...${NC}"
  if tmux list-windows -t chess-native -F '#{window_name}' 2>/dev/null | grep -qx 'server'; then
    tmux respawn-window -k -t chess-native:server "sleep 60" 2>/dev/null || true
  fi
  stop_existing_server "$PORT"
  if tmux list-windows -t chess-native -F '#{window_name}' 2>/dev/null | grep -qx 'server'; then
    tmux respawn-window -k -t chess-native:server "bash \"$SCRIPT_DIR/.run_termux_server.sh\""
  else
    tmux new-window -t chess-native -n server "bash \"$SCRIPT_DIR/.run_termux_server.sh\""
  fi
else
  tmux kill-session -t chess-native 2>/dev/null || true
  stop_existing_server "$PORT"
  tmux new-session -d -s chess-native -n server "bash \"$SCRIPT_DIR/.run_termux_server.sh\""
  tmux new-window -t chess-native -n tunnel "bash \"$SCRIPT_DIR/.run_termux_tunnel.sh\""
fi

EXPECTED_BUNDLE=$(grep -oE 'index-[A-Za-z0-9_-]+\.js' dist/index.html 2>/dev/null | head -n 1 || echo "unknown")

verify_live_bundle() {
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
          return 0
        fi
      fi
    fi
    sleep 1
  done
  return 1
}

if ! verify_live_bundle && [ "$HEALTH_OK" = true ] && [ "$ROOT_OK" = true ] && [ "$BUNDLE_MATCH" = false ]; then
  echo -e "${AMBER}  -> [自愈] 检测到端口 ${PORT} 仍有旧版进程响应 (${LIVE_BUNDLE:-unknown} != ${EXPECTED_BUNDLE})，正在强制清理并拉起新服务...${NC}"
  if tmux list-windows -t chess-native -F '#{window_name}' 2>/dev/null | grep -qx 'server'; then
    tmux respawn-window -k -t chess-native:server "sleep 60" 2>/dev/null || true
  fi
  stop_existing_server "$PORT"
  if tmux list-windows -t chess-native -F '#{window_name}' 2>/dev/null | grep -qx 'server'; then
    tmux respawn-window -k -t chess-native:server "bash \"$SCRIPT_DIR/.run_termux_server.sh\""
  else
    tmux new-window -t chess-native -n server "bash \"$SCRIPT_DIR/.run_termux_server.sh\""
  fi
  verify_live_bundle || true
fi

if [ "$HEALTH_OK" = true ] && [ "$ROOT_OK" = true ] && [ "$BUNDLE_MATCH" = true ]; then
  echo -e "${GREEN}  -> 本地 Go 服务真实响应校验通过 (http://127.0.0.1:${PORT}/ · 实测前端包: ${LIVE_BUNDLE:-$EXPECTED_BUNDLE})${NC}"
elif [ "$HEALTH_OK" = true ] && [ "$ROOT_OK" = true ] && [ "$BUNDLE_MATCH" = false ]; then
  echo -e "${RED}  -> [错误] 本地 http://127.0.0.1:${PORT}/ 实测返回的仍是旧前端 (${LIVE_BUNDLE:-unknown})，预期应为 (${EXPECTED_BUNDLE})！${NC}"
  echo -e "${RED}  -> 请执行 tmux capture-pane -pt chess-native:server -S -30 检查是否仍有残留进程占用端口 ${PORT}。${NC}"
  exit 1
elif [ "$HEALTH_OK" = true ]; then
  echo -e "${RED}  -> [警告] /api/health 正常，但 http://127.0.0.1:${PORT}/ 未返回前端页面 (当前状态: $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:${PORT}/))！${NC}"
  tmux capture-pane -pt chess-native:server -S -20 2>/dev/null || true
  exit 1
else
  echo -e "${RED}  -> [警告] 端口 ${PORT} 尚未检测到健康响应，请查看服务端输出:${NC}"
  tmux capture-pane -pt chess-native:server -S -15 2>/dev/null || true
  exit 1
fi

LAN_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{print $7}' | head -n 1 || true)

echo -e "\n${GREEN}==================================================================${NC}"
echo -e "${GREEN}  🎉 国粹棋牌 (纯 Go 单体全栈) 已在 Termux 部署/增量更新完成！${NC}"
echo -e "${GREEN}  📦 实测在线前端包: ${LIVE_BUNDLE:-$EXPECTED_BUNDLE}${NC}"
echo -e "${GREEN}  📱 手机本机访问:   http://127.0.0.1:${PORT}${NC}"
echo -e "${GREEN}  🏠 局域网直连对战: http://${LAN_IP:-192.168.1.x}:${PORT}${NC}"
echo -e "${AMBER}  💡 浏览器提示: 若手机浏览器/PWA 曾缓存旧页面，请下拉刷新或强刷网页。${NC}"
echo -e "${AMBER}  🛠️ 日常守护与更新指令:${NC}"
echo -e "     - 代码更新增量刷新: git pull && ./deploy_termux_native.sh"
echo -e "     - 强制重编 Go 后端: ./deploy_termux_native.sh --force-build"
echo -e "     - 强制重拉前端包:   ./deploy_termux_native.sh --update-dist"
echo -e "     - 进入实时控制台:   tmux attach -t chess-native"
echo -e "     - 切换窗口(服务/隧道): Ctrl+b 后按 n"
echo -e "     - 退出面板保持后台: Ctrl+b 后按 d"
echo -e "     - 查看隧道连线机房: tmux capture-pane -pt chess-native:tunnel -S -50 | grep location"
echo -e "${GREEN}==================================================================${NC}"
