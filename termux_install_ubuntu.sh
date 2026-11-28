#!/data/data/com.termux/files/usr/bin/bash
# ==============================================================================
# 📱 Android Termux 宿主系统 - Ubuntu 容器辅助安装脚本
# 说明: 本项目已全面升级为【纯 Go 单体全栈】，推荐直接在 Termux 原生终端运行:
#       ./deploy_termux_native.sh (无需安装 Ubuntu 容器，2秒极速编译运行)
# 如仍需使用 Ubuntu proot-distro 容器环境，可运行本脚本。
# ==============================================================================

set -e

GREEN='\033[0;32m'
AMBER='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${AMBER}==================================================================${NC}"
echo -e "${AMBER}  📱 Android Termux -> proot-distro Ubuntu 容器向导 (纯 Go 版)${NC}"
echo -e "${AMBER}  💡 提示: 本项目纯 Go 单二进制已可直接运行在 Termux 原生环境！${NC}"
echo -e "${AMBER}     推荐直接使用: bash deploy_termux_native.sh${NC}"
echo -e "${AMBER}==================================================================${NC}"

echo -e "\n${CYAN}[1/4] 申请 Android 唤醒锁...${NC}"
if command -v termux-wake-lock >/dev/null 2>&1; then
  termux-wake-lock
  echo -e "${GREEN}  -> 已开启 termux-wake-lock 唤醒守护${NC}"
fi

echo -e "\n${CYAN}[2/4] 安装 proot-distro 与基础工具...${NC}"
pkg update -y
pkg install -y proot-distro git curl jq

echo -e "\n${CYAN}[3/4] 检查并安装 Ubuntu 容器...${NC}"
if proot-distro list | grep -q "ubuntu (installed)"; then
  echo -e "${GREEN}  -> Ubuntu 已安装，直接复用${NC}"
else
  proot-distro install ubuntu
fi

echo -e "\n${CYAN}[4/4] 创建容器快捷启动脚本...${NC}"
cat << 'EOF' > "$HOME/start_chess.sh"
#!/data/data/com.termux/files/usr/bin/bash
termux-wake-lock 2>/dev/null || true
echo "正在进入 Ubuntu 容器并启动纯 Go 棋牌服务端..."
proot-distro login ubuntu -- bash -c "cd ~/chess-lobby && bash deploy_ubuntu.sh"
EOF
chmod +x "$HOME/start_chess.sh"

echo -e "\n${GREEN}==================================================================${NC}"
echo -e "${GREEN}  🎉 Ubuntu 容器已就绪！${NC}"
echo -e "${AMBER}  👉 进入 Ubuntu 并启动纯 Go 服务:${NC}"
echo -e "${CYAN}     proot-distro login ubuntu${NC}"
echo -e "${CYAN}     cd ~/chess-lobby && bash deploy_ubuntu.sh${NC}"
echo -e "${GREEN}==================================================================${NC}"
