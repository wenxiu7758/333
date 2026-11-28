#!/data/data/com.termux/files/usr/bin/bash
# ==============================================================================
# 🀄 国粹棋牌 - Android Termux 纯 Go 单体全栈一键部署入口
# 说明: 统一委托根目录 deploy_termux_native.sh (纯 Go + cloudflared + tmux，零 Node.js)
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -x "$ROOT_DIR/deploy_termux_native.sh" ] || [ -f "$ROOT_DIR/deploy_termux_native.sh" ]; then
  exec bash "$ROOT_DIR/deploy_termux_native.sh" "$@"
fi

echo "未找到根目录 deploy_termux_native.sh，请确认仓库完整性。"
exit 1
