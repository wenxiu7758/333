#!/usr/bin/env bash
# ==============================================================================
# 🀄 国粹棋牌 - Go Embed 单文件单体全栈极速构建脚本
# 原理: 通过 //go:embed all:dist 将前端 Vue 3 + Canvas + 音效直接打包进单 Go 二进制
# 成果: 生成单个独立二进制可执行程序，目标手机或服务器无需安装 Node.js、无需 npm！
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "=================================================================="
echo "  🀄 开始打包 Go 单体全栈独立二进制 (Single-Binary Fullstack)..."
echo "=================================================================="

# 1. 确保前端静态包是最新的
cd "$ROOT_DIR"
NEED_FRONTEND_BUILD=false
EXPECTED_HASH=""
if [ -f "scripts/build_prebuilt_dist.sh" ]; then
  EXPECTED_HASH=$(bash scripts/build_prebuilt_dist.sh --hash-only 2>/dev/null || true)
fi
SAVED_HASH=$(cat dist/.frontend-hash 2>/dev/null || true)
if [ ! -d "dist" ] || [ ! -f "dist/index.html" ]; then
  NEED_FRONTEND_BUILD=true
elif [ -n "$EXPECTED_HASH" ] && [ "$SAVED_HASH" != "$EXPECTED_HASH" ]; then
  NEED_FRONTEND_BUILD=true
else
  NEWER_SRC=$(find index.html vite.config.ts tsconfig.json package.json server_url.txt src public -type f \
    ! -path 'public/assets/aistudio/*' ! -name 'app-config.json' ! -name '*.apk' -newer dist/index.html 2>/dev/null | head -n 1 || true)
  [ -n "$NEWER_SRC" ] && NEED_FRONTEND_BUILD=true
fi

if [ "$NEED_FRONTEND_BUILD" = true ]; then
  PREBUILT_HASH=""
  [ -f "prebuilt/dist-core.tar.gz" ] && PREBUILT_HASH=$(tar -xOf prebuilt/dist-core.tar.gz dist/.frontend-hash 2>/dev/null | tr -d '[:space:]' || true)
  if [ -n "$EXPECTED_HASH" ] && [ "$PREBUILT_HASH" = "$EXPECTED_HASH" ] && tar -tzf prebuilt/dist-core.tar.gz >/dev/null 2>&1; then
    echo "[1/4] 正在解压与当前源码一致的预编译前端包 prebuilt/dist-core.tar.gz..."
    rm -rf dist && mkdir -p dist
    tar -xzf prebuilt/dist-core.tar.gz
    if [ -d "public" ]; then
      while IFS= read -r rel; do
        [ -n "$rel" ] || continue
        [ "$rel" = "app-config.json" ] && [ -f "dist/app-config.json" ] && continue
        mkdir -p "dist/$(dirname "$rel")"
        cp -f "public/$rel" "dist/$rel"
      done < <(find public -type f ! -path 'public/assets/aistudio/*' ! -name '*.apk' ! -name '.DS_Store' 2>/dev/null | sed 's#^public/##')
    fi
    printf '%s' "$EXPECTED_HASH" > dist/.frontend-hash
  elif command -v npm >/dev/null 2>&1; then
    echo "[1/4] 正在使用 Vite 编译最新前端静态资源并覆盖旧产物..."
    bash scripts/build_prebuilt_dist.sh dist
  elif [ -f "prebuilt/dist-core.tar.gz" ] && tar -tzf prebuilt/dist-core.tar.gz >/dev/null 2>&1; then
    echo "[1/4] 正在解压内置预编译前端包 prebuilt/dist-core.tar.gz + public/..."
    rm -rf dist && mkdir -p dist
    tar -xzf prebuilt/dist-core.tar.gz
    if [ -d "public" ]; then
      while IFS= read -r rel; do
        [ -n "$rel" ] || continue
        [ "$rel" = "app-config.json" ] && [ -f "dist/app-config.json" ] && continue
        mkdir -p "dist/$(dirname "$rel")"
        cp -f "public/$rel" "dist/$rel"
      done < <(find public -type f ! -path 'public/assets/aistudio/*' ! -name '*.apk' ! -name '.DS_Store' 2>/dev/null | sed 's#^public/##')
    fi
    [ -n "$PREBUILT_HASH" ] && printf '%s' "$PREBUILT_HASH" > dist/.frontend-hash
  elif [ ! -f "dist/index.html" ]; then
    echo "[错误] 未找到 dist/index.html 且本机未安装 npm，亦无 prebuilt/dist-core.tar.gz。"
    exit 1
  fi
fi

# 2. 同步 dist 至 go-server/dist 准备进行 //go:embed 嵌入
echo "[2/4] 同步前端资源到 go-server/dist..."
rm -rf dist/assets/aistudio dist/*.apk
mkdir -p "$SCRIPT_DIR/dist"
find "$SCRIPT_DIR/dist" -mindepth 1 ! -name '.gitkeep' -delete 2>/dev/null || true
cp -r "$ROOT_DIR/dist/." "$SCRIPT_DIR/dist/"

# 3. 检查 Go 环境并运行单元测试
cd "$SCRIPT_DIR"
if ! command -v go >/dev/null 2>&1; then
  echo "[提示] 当前环境未安装 Go 编译器 (golang)。"
  echo "       在 Android Termux 请执行: pkg install -y golang"
  echo "       在 Ubuntu/Debian 请执行: apt install -y golang"
  echo "       在 Mac 请执行: brew install go"
  echo "       安装完成后重新执行本脚本即可瞬间输出单二进制！"
  exit 0
fi

echo "[3/4] 运行 Go 单元测试..."
go test ./...

echo "[4/4] 极速编译单一可执行文件 (裁剪调试符号减小体积)..."
CGO_ENABLED=0 go build -ldflags="-s -w" -o mingju-single-app .

# 若传入 all 参数，则同时输出 Android Termux ARM64 与 x86_64 云服务器通用二进制
if [ "$1" = "all" ] || [ "$1" = "--all" ]; then
  echo "  -> 正在交叉编译 Android Termux ARM64 单二进制..."
  CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -ldflags="-s -w" -o mingju-single-app-arm64 .
  echo "  -> 正在交叉编译 Linux x86_64 云服务器单二进制..."
  CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -ldflags="-s -w" -o mingju-single-app-amd64 .
  echo "  -> 正在交叉编译 Windows x86_64 单二进制..."
  CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build -ldflags="-s -w" -o mingju-single-app.exe .
fi

echo "=================================================================="
echo "  🎉 单体全栈二进制打包完成！"
echo "  📁 输出文件: $SCRIPT_DIR/mingju-single-app"
if [ -f "$SCRIPT_DIR/mingju-single-app-arm64" ]; then
  echo "  📱 安卓/ARM64 专版: $SCRIPT_DIR/mingju-single-app-arm64"
  echo "  ☁️  云服务器 x86 专版: $SCRIPT_DIR/mingju-single-app-amd64"
fi
echo "  🚀 部署特性:"
echo "     1. 彻底摆脱 Node.js、npm、pm2 运行时依赖！"
echo "     2. 只需要复制 mingju-single-app 一个文件到任意设备即可运行！"
echo "     3. 运行示例: ./go-server/mingju-single-app"
echo "=================================================================="
