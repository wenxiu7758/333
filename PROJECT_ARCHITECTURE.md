# 国粹棋牌项目完整架构图与代码功能说明文档 (Project Architecture & Code Directory)

本着“**高内聚、低耦合、零运行时外部依赖**”的架构设计原则，本项目（含三大国粹棋牌：经典烟三、水镜十三水、经典国标麻将）已全面升级为 **纯 Go 单体全栈服务端 (`go-server/`) + 前端 Vue 3 / TypeScript / Tailwind CSS / HTML5 Canvas** 架构。

所有前端构建产物 (`dist/`) 通过 `//go:embed all:dist` 直接内嵌到单个静态 Go 二进制 (`mingju-single-app`) 中，彻底移除了旧版 Node.js 后端与 PM2 依赖，实现 Android Termux、Linux 云服务器与 Capacitor Android APK 全平台极速部署。

---

## 目录导航 (Table of Contents)
- [一、 项目总体架构拓扑图](#一-项目总体架构拓扑图)
- [二、 核心 Go 服务端与构建配置文件](#二-核心-go-服务端与构建配置文件)
- [三、 三大游戏前端逻辑子系统 (`/src/games/`)](#三-三大游戏前端逻辑子系统-srcgames)
- [四、 UI 视图与交互组件 (`/src/components/`)](#四-ui-视图与交互组件-srccomponents)
- [五、 前端通用工具库 (`/src/utils/`)](#五-前端通用工具库-srcutils)
- [六、 移动端原生与 CI/CD 自动化构建 (`/android/` & `.github/`)](#六-移动端原生与-cicd-自动化构建-android--github)

---

## 一、 项目总体架构拓扑图

```text
                               ┌──────────────────────────────────────────────┐
                               │       Web / Capacitor Android Native App     │
                               └──────────────────────┬───────────────────────┘
                                                      │
                                           HTTP / WebSocket (JSON)
                                                      │
                                                      ▼
 ┌────────────────────────────────────────────────────────────────────────────────────────────────────────┐
 │                        纯 Go 单体全栈权威服务层 (`go-server/`, 零 Node.js 依赖)                        │
 │  ┌────────────────────────┐    ┌────────────────────────┐    ┌──────────────────────────────────────┐  │
 │  │   go-server/main.go    │    │    go-server/api.go    │    │        go-server/telegram.go         │  │
 │  │ 单二进制入口 & go:embed │    │ REST API & CORS 安全网关│    │ Telegram Webhook/长轮询控制与防XSS页 │  │
 │  └───────────┬────────────┘    └───────────┬────────────┘    └──────────────────┬───────────────────┘  │
 │              │                             │                                    │                      │
 │              ▼                             ▼                                    ▼                      │
 │  ┌────────────────────────┐    ┌────────────────────────┐    ┌──────────────────────────────────────┐  │
 │  │    go-server/hub.go    │    │  go-server/storage.go  │    │  go-server/yansan.go / shisanshui.go │  │
 │  │ WSHub 房间/席位/在线追踪 │    │ JSON库 & ~/.env 分层载入│    │       / mahjong.go / booking.go      │  │
 │  └────────────────────────┘    └────────────────────────┘    └──────────────────────────────────────┘  │
 └────────────────────────────────────────────────────────────────────────────────────────────────────────┘
                                                      ▲
                                                      │ //go:embed all:dist (生产单文件内嵌)
 ┌────────────────────────────────────────────────────┴───────────────────────────────────────────────────┐
 │                                 前端展现层 (Frontend Presentation)                                      │
 │                                           src/App.vue                                                  │
 │                               (App Container & Navigation Router)                                      │
 ├────────────────────────────────────────┬───────────────────────────────────────┬───────────────────────┤
 │                                        │                                       │                       │
 │  ┌──────────────────────────────────┐  │  ┌─────────────────────────────────┐  │  ┌─────────────────┐  │
 │  │        src/components/           │  │  │     src/components/canvas/      │  │  │   src/utils/    │  │
 │  │   TeahouseChatroom.vue           │  │  │   - YansanCanvas.vue (烟三)     │  │  │  - sound.ts     │  │
 │  │   SceneWaitingRoom.vue           │  │  │   - ShisanshuiCanvas.vue(十三水)│  │  │  - haptics.ts   │  │
 │  │   YansanSceneModal.vue...        │  │  │   - MahjongCanvas.vue (麻将)    │  │  │  - storage.ts   │  │
 │  └──────────────────────────────────┘  │  └─────────────────────────────────┘  │  └─────────────────┘  │
 └────────────────────────────────────────┴───────────────────────────────────────┴───────────────────────┘
```

---

## 二、 核心 Go 服务端与构建配置文件

| 文件路径 | 文件类型 | 核心功能与职责描述 |
| :--- | :--- | :--- |
| `/go-server/main.go` | Go 单体主入口 | **唯一生产服务端入口**。通过 `//go:embed all:dist` 内嵌静态资源，初始化存储、预约专列库存、WebSocket Hub 与 Telegram Bot，支持优雅停机落盘。 |
| `/go-server/api.go` | HTTP API & 安全网关 | 提供 `/api/health`、`auth`、积分流水、预约专列、管理接口、TTS 与 APK 下载；内置分级 CORS 策略与 PBKDF2 密码校验。 |
| `/go-server/hub.go` | WebSocket 实时中心 | 纯标准库 RFC6455 WebSocket 升级与多协程消息枢纽，负责茶馆聊天、语音广播、匹配大厅、房间重连与断线托管。 |
| `/go-server/storage.go` | 持久化与环境配置 | 并发安全的 `data/game_database.json` 读写引擎，按 `.env` -> `../.env` -> `~/.env` 覆盖顺序加载配置并支持自动路径解析。 |
| `/go-server/yansan.go` | Go 烟三权威引擎 | 烟三服务器权威洗发牌、出牌合法性校验、暗盟识别、提示及 4 阶段结算推演。 |
| `/go-server/shisanshui.go` | Go 十三水权威引擎 | 4人/8人水镜十三水比牌、倒水检测、自动理牌与打枪/全垒打/大满贯算分。 |
| `/go-server/mahjong.go` | Go 国标麻将权威引擎 | 136 张牌墙洗牌、双骰定庄、摸打/吃碰杠胡听校验与红中/抓码结算。 |
| `/go-server/booking.go` | Go 十三水预约专列 | 管理 10 桌在线专列车厢预发牌、选桌占位、摆牌与 `data/booking_carriages_v2.json` 持久化。 |
| `/go-server/telegram.go` | Go Telegram Bot 服务 | 支持公网 Webhook 自动注册、国内反代支持、`Accept: text/html` 防 XSS 激活页与无域名长轮询模式。 |
| `/go-server/server_test.go` | Go 单元测试套件 | 验证环境变量覆盖优先级、`/api/health` 引擎标识、CORS 白名单隔离与用户鉴权全链路。 |
| `/go-server/build_single_binary.sh` | Go 单二进制构建 | 清理并同步 `dist/` 至 `go-server/dist/`，运行 `go test ./...` 并编译 `mingju-single-app`。 |
| `/deploy_termux_native.sh` | Termux 原生部署 | Android Termux 纯 Go 一键部署脚本：安装 `golang` + `cloudflared` + `tmux`，零 Node.js 运行。 |
| `/deploy_linux.sh` | Linux 主机部署 | Ubuntu / Debian / 通用 Linux 纯 Go 部署脚本，内置 Go 1.22 自动安装与 `systemd` 守护注册。 |
| `/vite.config.ts` | 前端开发构建配置 | Vite 前端开发服务器配置，将开发期 `/api` 与 `/ws` 请求反向代理至 Go 后端 (`127.0.0.1:3001`)。 |

---

## 三、 三大游戏前端逻辑子系统 (`/src/games/`)

### 1. 经典烟三独立子系统 (`/src/games/yansan/`)
- `types.ts`、`deck.ts`、`rules.ts`、`scenes.ts`、`settlement.ts`、`audioMap.ts`、`index.ts`

### 2. 水镜十三水独立子系统 (`/src/games/shisanshui/`)
- `types.ts`、`deck.ts`、`rules.ts`、`bookingTrain.ts`、`scenes.ts`、`settlement.ts`、`audioMap.ts`、`index.ts`

### 3. 经典国标麻将独立子系统 (`/src/games/mahjong/`)
- `types.ts`、`deck.ts`、`rules.ts`、`scenes.ts`、`settlement.ts`、`audioMap.ts`、`index.ts`

### 4. 通用适配调度层 (`/src/games/common/`)
- `types.ts`、`boardState.ts`、`sceneCoins.ts`、`dealService.ts`、`settlement.ts`、`modulesConfig.ts`

---

## 四、 UI 视图与交互组件 (`/src/components/`)

- **核心根路由**：`src/App.vue`
- **HTML5 Canvas 舞台**：`YansanCanvas.vue`、`ShisanshuiCanvas.vue`、`MahjongCanvas.vue`、`ShisanshuiBookingTrainModal.vue`
- **场景与社交大厅**：`YansanSceneModal.vue`、`ShisanshuiSceneModal.vue`、`MahjongSceneModal.vue`、`TeahouseChatroom.vue`、`SceneWaitingRoom.vue`
- **系统弹窗与运维视图**：`AuthModal.vue`、`UserProfileModal.vue`、`PointsManageModal.vue`、`AchievementModal.vue`、`TermuxDeploySection.vue`、`ApkDownloadModal.vue`、`VictoryPosterModal.vue`、`InsufficientCoinsModal.vue`、`ServerConfigModal.vue`

---

## 五、 前端通用工具库 (`/src/utils/`)

- `src/utils/sound.ts`：基于 Web Audio API 的音效、真人方言配音与背景音乐管理。
- `src/utils/haptics.ts`：触觉震动反馈工具。
- `src/utils/storage.ts`：浏览器本地会话、战绩缓存与主题设置持久化。
- `src/utils/theme.ts`：桌面配色与牌桌主题定义。
- `src/utils/networkConfig.ts`：自适应识别 Web / Capacitor Native 环境的 API 与 WS 端点解析器。

---

## 六、 移动端原生与 CI/CD 自动化构建 (`/android/` & `.github/`)

- `.github/workflows/build.yml`：构建前端 `dist/`、同步至 `go-server/dist/`、运行 `go test -v ./...`，并交叉编译输出 `mingju-single-app-linux-amd64` 与 `mingju-single-app-linux-arm64` 发布到 `dist-latest`。
- `.github/workflows/build-apk.yml`：自动递增 `versionCode`、构建前端产物并打包 Capacitor Android Release/Debug APK。
- `android/`、`capacitor.config.json`、`apk/apk-build-info.json`：Android 原生容器工程与构建元数据。
