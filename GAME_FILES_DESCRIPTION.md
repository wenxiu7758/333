# 游戏源码结构与文件说明 (Game Files Description)

本项目专注三大经典国粹棋牌（经典烟三、水镜十三水、经典国标麻将），采用 **纯 Go 单体全栈后端 (`go-server/`) + 前端 Vue 3 / TypeScript / Canvas (`src/`)** 模块化设计。为了保障系统长期稳定维护升级，后端各引擎与前端三大游戏逻辑均拆分为独立文件与子目录。

---

## 一、 纯 Go 单体全栈服务端 (`/go-server/`)

- `go-server/main.go`：单二进制入口，`//go:embed all:dist` 嵌入前端静态资源并监听 HTTP/WebSocket。
- `go-server/api.go`：REST API 路由网关、Pbkdf2 用户认证、分级 CORS 校验、积分账本与 APK 下载。
- `go-server/hub.go`：纯标准库 RFC6455 WebSocket Hub，驱动房间创建、候场匹配、茶馆聊天与断线重连。
- `go-server/storage.go`：并发安全的 JSON 存储引擎（`data/game_database.json`）与 `~/.env` 环境变量加载。
- `go-server/yansan.go`：经典烟三 Go 权威规则引擎（洗发牌、♦4 先手、暗盟、智能提示与结算）。
- `go-server/shisanshui.go`：水镜十三水 Go 权威规则引擎（4人/8人牌力评估、倒水校验、打枪/全垒打/大满贯）。
- `go-server/mahjong.go`：经典国标麻将 Go 权威规则引擎（136 张牌墙、双色子定庄、吃碰杠胡听与抓码结算）。
- `go-server/booking.go`：十三水预约专列 10 桌预发牌、选桌与 `booking_carriages_v2.json` 持久化引擎。
- `go-server/telegram.go`：Telegram Bot Webhook / 长轮询控制与管理指令处理。
- `go-server/types.go`：前后端互通的核心数据结构与协议类型定义。
- `go-server/server_test.go`：Go 服务端核心单元测试套件（环境覆盖、健康检查、CORS 与登录链路）。
- `go-server/build_single_binary.sh`：自动同步 `dist/` 并输出 `mingju-single-app` 单可执行文件脚本。

---

## 二、 三大游戏前端独立逻辑模块目录 (`/src/games/`)

### 1. 经典烟三独立模块 (`/src/games/yansan/`)
- `types.ts`、`deck.ts`、`rules.ts`、`scenes.ts`、`settlement.ts`、`audioMap.ts`、`index.ts`

### 2. 水镜十三水独立模块 (`/src/games/shisanshui/`)
- `types.ts`、`deck.ts`、`rules.ts`、`bookingTrain.ts`、`scenes.ts`、`settlement.ts`、`audioMap.ts`、`index.ts`

### 3. 经典国标麻将独立模块 (`/src/games/mahjong/`)
- `types.ts`、`deck.ts`、`rules.ts`、`scenes.ts`、`settlement.ts`、`audioMap.ts`、`index.ts`

### 4. 通用调度与适配层 (`/src/games/common/`)
- `types.ts`、`boardState.ts`、`sceneCoins.ts`、`dealService.ts`、`settlement.ts`、`modulesConfig.ts`、`src/games/index.ts`

---

## 三、 界面与视图组件文件 (`/src/components/`)

1. **全局主入口与视图调度**：`src/App.vue`
2. **游戏舞台画布组件 (`/src/components/canvas/`)**：
   - `YansanCanvas.vue`：经典烟三游戏主舞台
   - `ShisanshuiCanvas.vue`：水镜十三水游戏舞台
   - `MahjongCanvas.vue`：经典国标麻将舞台
   - `ShisanshuiBookingTrainModal.vue`：十三水预约专列 10 桌车厢弹窗
3. **场景选择弹窗组件**：`YansanSceneModal.vue`、`ShisanshuiSceneModal.vue`、`MahjongSceneModal.vue`
4. **系统与功能弹窗组件**：`AuthModal.vue`、`UserProfileModal.vue`、`PointsManageModal.vue`、`AchievementModal.vue`、`TermuxDeploySection.vue`（纯 Go 单体全栈部署面板）、`ApkDownloadModal.vue`、`ServerConfigModal.vue`

---

## 四、 Android APK 与跨平台单二进制 CI/CD (`.github/workflows/`)

- `.github/workflows/build.yml`：构建前端 `dist/`、运行 `go test -v ./...`，并打包输出 `dist.tar.gz` 与 Linux `amd64`/`arm64` Go 单二进制。
- `.github/workflows/build-apk.yml`：自动编译打包 Capacitor Android Release/Debug APK 并更新 `apk/apk-build-info.json`。
- `capacitor.config.json` & `android/`：Android 原生容器工程（包名 `com.guocui.chess`）。
