# 🐧 国粹棋牌 · 家里旧电脑 Linux / 云服务器纯 Go 部署教程

> 本教程面向 **标准 Linux 系统**（包括**家里旧电脑重装 Ubuntu/Debian**，或**Linux 云服务器**），采用 **100% 纯 Go 单体全栈架构 (`//go:embed all:dist`)**，**零 Node.js、零 npm、零 PM2 依赖**。与 Termux 手机端共享完全一致的 `data/` 数据与 `.env` 配置。

---

## 一、 一键拉取与部署（两大场景通用）

在你的 Linux 主机（Ubuntu / Debian / 通用 Linux）执行：

```bash
sudo apt-get update -y && sudo apt-get install -y git curl
git clone https://github.com/你的用户名/你的仓库名.git ~/chess-lobby
cd ~/chess-lobby
chmod +x deploy_linux.sh
./deploy_linux.sh
```

脚本会自动完成（**智能检测，已安装内容绝不重复安装**）：
1. 检测基础网络工具与 **Go >= 1.21**（若系统未安装 Go 或版本低于 1.21，会自动安装官方 Go 1.22 工具链）；
2. 自动同步前端静态产物 `dist/`（优先从 GitHub Releases `dist-latest` 拉取最新 `dist.tar.gz`）；
3. 将 `dist/` 嵌入 `go-server/dist/`，运行 `go test ./...` 单元测试，并编译静态单二进制 `go-server/mingju-single-app`；
4. 初始化 `.env` 与 `data/game_database.json`，优先注册 **`systemd` 系统服务 (`guocui-chess.service`)** 实现开机自启与毫秒级崩溃自愈（无 systemd 环境会自动降级为后台守护进程）。

常用维护指令：
```bash
# 编辑配置 (Telegram Bot Token、域名、管理员密钥)
nano ~/chess-lobby/.env
sudo systemctl restart guocui-chess

# 查看 Go 单体服务实时日志
sudo journalctl -u guocui-chess -f
```

---

## 二、 场景 A：家里旧电脑改造成 Linux 服务器

适合：利用淘汰台式机/笔记本接入家里路由器网线，24 小时低成本挂机。

1. **安装推荐系统**：Ubuntu Server LTS（无桌面版最省内存）或 Debian，插上网线并在路由器后台绑定 **静态局域网 IP**（如 `192.168.1.50`）。
2. **公网接入方式选择**：
   - **① 公网直连（延迟最低，20～60ms）**：路由器端口映射 + Caddy/Nginx 自动签发 HTTPS 证书。
   - **② 轻量中转（60～120ms）**：用低配境内/香港机器通过 `frp` 或 `rathole` 映射 `3000` 端口。
   - **③ Cloudflare Tunnel（零公网端口门槛）**：运行官方 `cloudflared` 指向 `http://127.0.0.1:3000`。
3. **局域网本地玩**：同 Wi-Fi 下客户端填 `http://192.168.1.50:3000`，延迟 **1～10ms**。

---

## 三、 场景 B：购买 Linux 云服务器部署（终极低延迟）

1. **防火墙放行端口**：云厂商控制台放行 `80`、`443`（建议搭配 Caddy/Nginx 反代，避免直接暴露 `3000` 端口）。
2. **域名 HTTPS + WebSocket 反向代理（以极简的 Caddy 为例）**：
   ```bash
   sudo apt-get install -y caddy
   ```
   编辑 `/etc/caddy/Caddyfile`：
   ```caddyfile
   你的域名.com {
       reverse_proxy 127.0.0.1:3000
   }
   ```
   重载生效：
   ```bash
   sudo systemctl reload caddy
   ```
3. **快速免编译运行（可选）**：GitHub Releases 的 `dist-latest` 也会自动产出跨平台单二进制 `mingju-single-app-linux-amd64` 和 `mingju-single-app-linux-arm64`，可直接下载赋予 `+x` 权限运行，连 Go 编译器都无需安装。

---

## 四、 从手机迁移老数据到 Linux（可选）

只需将手机 Termux 项目目录下的 **`data/` 整个文件夹** 和 **`~/.env`** 复制到 Linux 主机的 `~/chess-lobby/` 目录，然后执行：
```bash
sudo systemctl restart guocui-chess
```
即可原样接管全部玩家账号、积分流水与对局记录。

---

## 五、 Linux 日常增量更新命令

```bash
cd ~/chess-lobby
git pull
./deploy_linux.sh
```
- 强制重编 Go 单二进制：`./deploy_linux.sh --force-build`
- 强制拉取最新前端资源：`./deploy_linux.sh --update-dist`
- 跳过单元测试快速编译：`./deploy_linux.sh --skip-test`
