# 📱 国粹棋牌 · Android Termux 原生纯 Go 单体全栈部署教程

> 本教程面向 **直接在 Android 手机 Termux 原生终端**部署：**无需安装 Ubuntu 容器，也无需安装 Node.js / npm / PM2**。  
> 服务端采用 **100% 纯 Go 单二进制 (`//go:embed all:dist`)**，2 秒即可在手机原生编译，内存占用仅约 15～30MB。  
> 环境变量统一存放在 **Termux 根目录 (`~/.env`)**，升级或重拉仓库代码时配置完全不会丢失。

---

## 一、 手机与 Termux 前期准备

1. **安装最新版 Termux**：请从 **F-Droid** 或 **GitHub Releases** 下载安装最新版 Termux（切勿使用 Google Play 停止维护的旧版）。
2. **关闭系统省电限制**（避免锁屏断网与延迟飙升）：
   - 手机系统设置 → 应用管理 → Termux → 电池策略设为 **“无限制 / 允许完全后台运行”**；
   - 在手机多任务卡片界面将 Termux **锁定**；
   - 建议连接 **5GHz Wi-Fi 并保持插电** 运行。

---

## 二、 第一步：拉取仓库代码

打开 Termux（默认位于 `~`，即 `/data/data/com.termux/files/home`），依次执行：

```bash
termux-wake-lock
pkg update -y && pkg upgrade -y
pkg install -y git
git clone https://github.com/你的用户名/你的仓库名.git ~/chess-lobby
```

---

## 三、 第二步：在 Termux 根目录配置 `.env` 文件

将环境变量文件固定放在 **Termux 根目录 (`~/.env`)**，Go 服务端与隧道守护脚本都会自动优先加载它。

### 方式 1：从仓库模板一键复制并编辑（推荐）
```bash
cp ~/chess-lobby/.env.example ~/.env
nano ~/.env
```

### 方式 2：直接新建完整 `.env` 模板
```bash
cat << 'EOF' > ~/.env
# ==============================================================================
# 🀄 国粹棋牌纯 Go 服务 - Termux 根目录环境变量配置 (~/.env)
# ==============================================================================

# 1. 公网访问 HTTPS 域名 (填写你在 Cloudflare Tunnel 绑定的域名，末尾不要加 /)
URL="https://你的域名.com"
APP_URL="https://你的域名.com"

# 2. Cloudflare Tunnel 隧道 Token (只粘贴 eyJ... 开头的纯 Token 字符串)
CLOUDFLARED_TUNNEL_TOKEN="你的Cloudflare_Tunnel_Token"

# 隧道协议调优 (针对手机/运营商禁用 QUIC UDP 场景，强制 IPv4 + HTTP/2)
CLOUDFLARED_PROTOCOL="http2"
CLOUDFLARED_EDGE_IP="4"
CLOUDFLARED_HA_CONNECTIONS="2"

# 3. Telegram Bot 机器人与管理员设置
TELEGRAM_BOT_TOKEN="你的Telegram_Bot_Token"
ADMIN_USERNAMES="你的TG用户名"
TELEGRAM_API_BASE=""

# 运行模式: webhook (有公网域名推荐) / polling (无公网域名备用)
BOT_MODE="webhook"
WEBHOOK_URL=""
TELEGRAM_WEBHOOK_SECRET=""

# 4. 后台管理 API 密钥 (用于管理接口与导出鉴权，建议设置强密码)
ADMIN_API_SECRET="请设置一个高强度随机密钥"

# 5. 服务监听端口与环境
PORT=3000
HOST="0.0.0.0"
GO_ENV="production"
EOF
```

### 关键配置项获取说明
| 变量名 | 说明与获取方法 |
| :--- | :--- |
| `CLOUDFLARED_TUNNEL_TOKEN` | 登录 [Cloudflare Zero Trust](https://one.dash.cloudflare.com/) → **Networks** → **Tunnels** → 复制 `--token` 后的 `eyJhIjoi...` 字符串，并将 **Public Hostname** 指向 `http://127.0.0.1:3000`。 |
| `URL` / `APP_URL` | 上一步绑定的公网 HTTPS 域名（如 `https://m.my66.cc.cd`）。 |
| `TELEGRAM_BOT_TOKEN` | 在 Telegram 中向 `@BotFather` 发送 `/newbot` 获取的机器人 Token。 |
| `ADMIN_USERNAMES` | 你的 Telegram 用户名（不带 `@`），多个管理员用英文逗号分隔。 |
| `ADMIN_API_SECRET` | 自定义管理密钥，防止管理与数据导出接口被未授权调用。 |

---

## 四、 第三步：一键原生部署并同时拉起 Go 服务与隧道

进入仓库目录并运行原生部署脚本：

```bash
cd ~/chess-lobby
chmod +x deploy_termux_native.sh
./deploy_termux_native.sh
```

脚本会自动完成以下全部工作（**内置智能检测，已安装内容绝不重复安装或编译**）：
1. **按需检查 Termux 软件包**：逐项检测 `golang`、`cloudflared`、`tmux`、`jq`、`curl`、`lsof`、`tar`，已安装直接跳过 `pkg update/install`。
2. **自动同步前端静态包**：检查 `dist/`，首次缺少或源码更新时自动从 GitHub Releases (`dist-latest`) 拉取最新 `dist.tar.gz`。
3. **2 秒增量编译纯 Go 单二进制**：将 `dist/` 同步到 `go-server/dist/` 进行 `//go:embed all:dist` 嵌入，比对源码指纹无变化时跳过编译，否则编译 `go-server/mingju-single-app`。
4. **自动读取 `~/.env` 启动双窗口守护 (`chess-native`)**：
   - `server` 窗口：常驻运行 `./go-server/mingju-single-app`（意外退出 2 秒自动拉起）；
   - `tunnel` 窗口：自动读取 `~/.env` 中的 `CLOUDFLARED_TUNNEL_TOKEN` 并以低延迟参数连接 Cloudflare 隧道（断线 3 秒自动重连）。

---

## 五、 隧道排查与激活 Telegram Bot

### 1. 查看隧道实际连线机房
```bash
tmux capture-pane -pt chess-native:tunnel -S -80 | grep -i "location="
```
- 若牌友与主机在同一路由器 Wi-Fi 下，可在客户端右上角【服务器配置】切换为页面提示的局域网 IP（如 `http://192.168.x.x:3000`），延迟通常仅 **5～30ms**。

### 2. 修改 `~/.env` 后如何生效
- 如果修改了机器人 Token、密钥或 `URL`：直接执行 `./deploy_termux_native.sh` 热重启 Go 后端即可（不断开隧道）；
- 如果修改了 `CLOUDFLARED_TUNNEL_TOKEN` 或隧道参数：执行 `./deploy_termux_native.sh --restart-all`。

### 3. 激活 Telegram Bot Webhook（解决国内网络下机器人无反应）
1. 确保 `~/.env` 已填好 `URL="https://你的域名.com"` 和 `TELEGRAM_BOT_TOKEN` 并已启动服务；
2. 用**能正常打开 Telegram 的浏览器**访问：`https://你的域名.com/api/telegram/set-webhook`；
3. 点击页面蓝色按钮 **「👉 在当前浏览器中直连官方激活 Webhook」**，弹出 `{"ok":true,"result":true,"description":"Webhook was set"}` 即激活成功。

---

## 六、 日常运维与代码增量更新

```bash
# 打开 tmux 实时控制台
tmux attach -t chess-native
# 切换 server / tunnel 窗口：先按 Ctrl+b，松开后再按 n
# 退出控制台但保持后台运行：先按 Ctrl+b，松开后再按 d

# 代码更新一键增量刷新（自动热重启 Go 服务，不断开隧道）
cd ~/chess-lobby && git pull && ./deploy_termux_native.sh

# 常用进阶参数
./deploy_termux_native.sh --force-build   # 强制重新编译 Go 单二进制
./deploy_termux_native.sh --update-dist   # 强制重拉最新前端 dist.tar.gz
./deploy_termux_native.sh --restart-all   # 同时重启 Go 服务与隧道
```
