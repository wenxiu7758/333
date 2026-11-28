# 📱 Android Termux 部署纯 Go 单体全栈棋牌与 Telegram 机器人指南

> ⭐️ **架构重大升级（纯 Go 单体全栈，零 Node.js 依赖）**：
> 本项目已**全面移除 Node.js 后端与 PM2 依赖**，采用 **100% 纯 Go (`go-server/`) 单二进制单体全栈架构**：
> - **首选方案（推荐）**：直接在 **Android Termux 原生终端** 运行 `./deploy_termux_native.sh`（详见 [TERMUX_NATIVE_GUIDE.md](./TERMUX_NATIVE_GUIDE.md)），无需安装任何 Ubuntu 容器！`pkg install golang` 即可在 2 秒内编译 `mingju-single-app`，内嵌全部前端与音效资源，内存占用仅约 15～30MB。
> - **备选方案（Ubuntu 容器）**：若习惯标准 Debian/Ubuntu 工具链，仍可通过 `proot-distro Ubuntu` + `./deploy_ubuntu.sh` 运行同一套纯 Go 单二进制 + `tmux` 守护。

---

## 一、 首选：Termux 原生直接部署（无需容器、最省内存）

```bash
termux-wake-lock
pkg update -y && pkg install -y git
git clone https://github.com/你的用户名/你的仓库名.git ~/chess-lobby
cd ~/chess-lobby
cp .env.example ~/.env && nano ~/.env
chmod +x deploy_termux_native.sh
./deploy_termux_native.sh
```

执行后会自动完成：
1. 按需安装 `golang`、`cloudflared`、`tmux`、`jq`、`curl`、`lsof`、`tar`；
2. 拉取 GitHub Releases (`dist-latest`) 中的前端产物 `dist.tar.gz` 并同步至 `go-server/dist/`；
3. 2 秒编译静态单二进制 `./go-server/mingju-single-app` (`//go:embed all:dist`)；
4. 拉起 `tmux` 双窗口 (`chess-native:server` 跑 Go 单二进制、`chess-native:tunnel` 跑 Cloudflare Tunnel)。

---

## 二、 备选：Termux proot-distro Ubuntu 容器纯 Go 部署

如因个人习惯希望在 `proot-distro Ubuntu` 中部署：

### 1. Termux 宿主安装 Ubuntu 容器
```bash
pkg update -y && pkg install -y proot-distro git curl jq
proot-distro install ubuntu
proot-distro login ubuntu
```

### 2. 在 Ubuntu 容器内拉取仓库并运行纯 Go 部署脚本
```bash
apt-get update -y && apt-get install -y git curl
git clone https://github.com/你的用户名/你的仓库名.git ~/chess-lobby
cd ~/chess-lobby
bash deploy_ubuntu.sh
```
`deploy_ubuntu.sh` 会自动安装 Go 1.22、拉取 `dist.tar.gz`、编译 `go-server/mingju-single-app`，并使用 `tmux` 会话 (`chess-ubuntu`) 24 小时稳定守护（彻底规避 proot 下 PM2 假死问题）。

---

## 三、 Telegram 机器人配置与公网激活

### 1. 创建机器人并配置 `~/.env`
1. 在 Telegram 向 `@BotFather` 发送 `/newbot` 获取 `TELEGRAM_BOT_TOKEN`；
2. 编辑 `~/.env`（或项目内 `.env`）：
```env
URL="https://你的域名.com"
APP_URL="https://你的域名.com"
CLOUDFLARED_TUNNEL_TOKEN="eyJh..."
TELEGRAM_BOT_TOKEN="7890123456:AAFd44-xxxxxxxxxx"
ADMIN_USERNAMES="your_tg_username"
BOT_MODE="webhook"
ADMIN_API_SECRET="请设置高强度随机密钥"
PORT=3000
HOST="0.0.0.0"
GO_ENV="production"
```

### 2. 激活 Webhook（国内网络免代理收指令）
1. 在 Cloudflare Zero Trust 中将隧道域名指向 `http://127.0.0.1:3000`；
2. 用**可访问 Telegram 的浏览器**打开 `https://你的域名.com/api/telegram/set-webhook`；
3. 点击激活按钮返回 `Webhook was set` 即可。之后手机无需代理即可秒收管理员菜单：
   - `/start`、`/help`、`/addpoints`、`/subpoints`、`/setpoints`、`/users`、`/rooms`、`/broadcast`。

---

## 四、 手机 24 小时后台防杀保活建议

1. **唤醒锁与通知**：执行 `termux-wake-lock`，推荐搭配 `pkg install -y termux-api` 发送常驻通知栏提示。
2. **系统设置**：将 Termux 电池策略设为 **“无限制”**，并在多任务视图中 **加锁**。
3. **WLAN 策略**：在系统设置中开启 **休眠状态下始终保持 Wi-Fi 连接**。
4. **常用 `tmux` 命令**：
   - 查看后台面板：`tmux attach -t chess-native`（或 Ubuntu 方案下的 `chess-ubuntu`）
   - 切换服务/隧道窗口：`Ctrl + b` 后按 `n`
   - 退出查看保留后台：`Ctrl + b` 后按 `d`
   - 停止全部服务：`tmux kill-session -t chess-native`
