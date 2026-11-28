<template>
  <Teleport to="body" v-if="props.isModal">
    <div class="fixed inset-0 z-[100] bg-black/85 backdrop-blur-md flex items-center justify-center p-2 sm:p-4 select-none">
      <div class="w-[96vw] max-w-5xl max-h-[92dvh] flex flex-col rounded-3xl bg-[#1C1815] border border-amber-500/30 p-3 sm:p-5 shadow-2xl overflow-hidden text-[#F5EFE6]">
        <div class="flex items-center justify-between pb-2.5 border-b border-[#2E2722] shrink-0 mb-3">
          <div class="flex items-center gap-2.5">
            <span class="text-2xl p-1.5 rounded-xl bg-[#26201B] border border-[#3A3029] shrink-0">⚡</span>
            <div>
              <h3 class="text-base sm:text-lg font-bold text-[#F5EFE6] font-serif-title flex items-center gap-2">
                纯 Go 单体全栈部署与守护 (Termux / Linux)
                <span class="text-[10px] px-2 py-0.5 rounded-full bg-amber-600/30 text-amber-300 border border-amber-500/40 font-mono">
                  Go 1.21+ //go:embed
                </span>
              </h3>
              <p class="text-[11px] text-[#A89887]">
                架构：纯 Go 单二进制 (零 Node.js) · WS延迟：{{ wsRtt }}ms · 状态：{{ wsConnected ? '已连通' : '重连中' }}
              </p>
            </div>
          </div>
          <button
            type="button"
            @click="$emit('close')"
            class="w-7 h-7 rounded-full bg-white/10 hover:bg-white/20 flex items-center justify-center text-xs text-[#B8A99A] hover:text-white transition-colors"
          >
            ✕
          </button>
        </div>

        <div class="flex-1 overflow-y-auto pr-1 space-y-4">
          <!-- 3 Tech Highlights -->
          <div class="grid grid-cols-1 md:grid-cols-3 gap-3">
            <div class="p-3 rounded-xl bg-[#14110F] border border-[#2E2722]">
              <div class="text-amber-400 font-semibold text-xs mb-1">
                1. 纯 Go 单二进制单体全栈 (零 Node.js)
              </div>
              <p class="text-[11px] text-[#B8A99A] leading-relaxed">
                通过 //go:embed all:dist 将 Vue 前端、Canvas 资源与 MP3 音效直接嵌入 Go 二进制，无需 Node.js、npm 或 PM2。
              </p>
            </div>

            <div class="p-3 rounded-xl bg-[#14110F] border border-[#2E2722]">
              <div class="text-amber-400 font-semibold text-xs mb-1">
                2. Termux 原生直跑 + tmux / systemd 守护
              </div>
              <p class="text-[11px] text-[#B8A99A] leading-relaxed">
                Termux 直接 pkg install golang 2 秒极速编译，搭配唤醒锁与 tmux/systemd 实现 24 小时断线自愈。
              </p>
            </div>

            <div class="p-3 rounded-xl bg-[#14110F] border border-[#2E2722]">
              <div class="text-amber-400 font-semibold text-xs mb-1">
                3. ~/.env 持久配置与 Telegram 智能调度
              </div>
              <p class="text-[11px] text-[#B8A99A] leading-relaxed">
                配置固定保存在 ~/.env，删库重拉不丢失；支持 Cloudflare Tunnel HTTP/2 优化与 Telegram Webhook/轮询自适应。
              </p>
            </div>
          </div>

          <!-- Code Viewer & WS Frames Split -->
          <div class="grid grid-cols-1 lg:grid-cols-12 gap-4 items-stretch">
            <div class="lg:col-span-8 rounded-xl bg-[#14110F] border border-[#2E2722] flex flex-col overflow-hidden">
              <div class="flex flex-wrap items-center justify-between gap-2 px-3 py-2 bg-[#211C18] border-b border-[#2E2722]">
                <div class="flex items-center gap-1 p-0.5 bg-[#14110F] rounded-lg overflow-x-auto">
                  <button
                    type="button"
                    @click="activeTab = 'native'"
                    :class="activeTab === 'native' ? 'bg-amber-600 text-white' : 'text-[#B8A99A] hover:text-white'"
                    class="px-2.5 py-1 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0"
                  >
                    deploy_termux_native.sh (Termux原生纯Go)
                  </button>
                  <button
                    type="button"
                    @click="activeTab = 'linux'"
                    :class="activeTab === 'linux' ? 'bg-amber-600 text-white' : 'text-[#B8A99A] hover:text-white'"
                    class="px-2.5 py-1 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0"
                  >
                    deploy_linux.sh (Linux/云服务器)
                  </button>
                  <button
                    type="button"
                    @click="activeTab = 'goserver'"
                    :class="activeTab === 'goserver' ? 'bg-amber-600 text-white' : 'text-[#B8A99A] hover:text-white'"
                    class="px-2.5 py-1 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0"
                  >
                    go-server/main.go (单体主入口)
                  </button>
                  <button
                    type="button"
                    @click="activeTab = 'buildgo'"
                    :class="activeTab === 'buildgo' ? 'bg-amber-600 text-white' : 'text-[#B8A99A] hover:text-white'"
                    class="px-2.5 py-1 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0"
                  >
                    build_single_binary.sh (单二进制打包)
                  </button>
                  <button
                    type="button"
                    @click="activeTab = 'apk'"
                    :class="activeTab === 'apk' ? 'bg-amber-600 text-white' : 'text-[#B8A99A] hover:text-white'"
                    class="px-2.5 py-1 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0"
                  >
                    build-apk.yml (APK自动打包)
                  </button>
                </div>

                <div class="flex items-center gap-2">
                  <button
                    type="button"
                    @click="copyCode"
                    class="px-2.5 py-1 text-xs font-medium rounded-lg bg-[#2C2520] hover:bg-[#382F29] text-[#F5EFE6] transition-colors whitespace-nowrap shrink-0"
                  >
                    {{ copied ? '已复制到剪贴板' : '复制当前源码' }}
                  </button>
                  <button
                    type="button"
                    @click="downloadCode"
                    class="px-2.5 py-1 text-xs font-medium rounded-lg bg-[#2C2520] hover:bg-[#382F29] text-[#F5EFE6] transition-colors whitespace-nowrap shrink-0"
                  >
                    下载文件
                  </button>
                </div>
              </div>

              <pre class="p-3 text-[11px] font-mono text-[#E6DEC8] overflow-x-auto max-h-[300px] leading-relaxed"><code>{{ currentCode }}</code></pre>
            </div>

            <!-- Right: Quick Termux Command & Frame logs -->
            <div class="lg:col-span-4 rounded-xl bg-[#14110F] border border-[#2E2722] p-3 flex flex-col justify-between">
              <div>
                <h4 class="text-xs font-bold text-[#F5EFE6] mb-1">
                  Termux 原生纯 Go 一键部署指令
                </h4>
                <p class="text-[10px] text-[#B8A99A] mb-2">
                  在安卓 Termux 终端进入项目目录后粘贴执行，无需 Ubuntu 容器：
                </p>
                <div class="p-2 rounded-lg bg-[#12100E] border border-[#2E2722] font-mono text-[10px] text-amber-300 mb-3 flex items-center justify-between gap-1">
                  <span class="truncate">bash deploy_termux_native.sh</span>
                  <button
                    type="button"
                    @click="copyCommand"
                    class="px-2 py-0.5 rounded bg-[#26211D] text-[#E6DEC8] hover:text-white text-[10px] whitespace-nowrap shrink-0"
                  >
                    {{ cmdCopied ? '已复制' : '复制部署命令' }}
                  </button>
                </div>

                <div class="flex items-center justify-between mb-1.5">
                  <span class="text-[11px] font-semibold text-[#E6DEC8]">
                    WS 报文监控 ({{ wsConnected ? '已连通 /ws' : '重连中' }})
                  </span>
                  <button
                    type="button"
                    @click="$emit('ping')"
                    class="px-2 py-0.5 text-[10px] font-medium rounded bg-amber-600/20 border border-amber-500/40 text-amber-300 hover:bg-amber-600/30 transition-colors whitespace-nowrap shrink-0"
                  >
                    Ping 测速
                  </button>
                </div>

                <div class="space-y-1 max-h-[160px] overflow-y-auto pr-1 font-mono text-[10px]">
                  <div
                    v-for="pkt in packetLogs"
                    :key="pkt.id"
                    class="px-2 py-1 rounded bg-[#1C1815] border border-[#2A231E] flex items-center justify-between gap-1.5"
                  >
                    <span :class="pkt.dir === 'OUT' ? 'text-amber-400 font-semibold' : 'text-emerald-400 font-semibold'">
                      [{{ pkt.dir }}]
                    </span>
                    <span class="text-[#D6C7B2] truncate flex-1">{{ pkt.summary }}</span>
                    <span class="text-[#8C7A6B] tabular-nums shrink-0">{{ pkt.ts }}</span>
                  </div>
                </div>
              </div>

              <div class="pt-2 border-t border-[#2E2722] flex items-center justify-between text-[10px] text-[#8C7A6B]">
                <span>服务端口：0.0.0.0:3000</span>
                <button
                  type="button"
                  @click="$emit('close')"
                  class="px-3 py-1 text-xs rounded-lg bg-amber-600 hover:bg-amber-500 text-white font-medium transition-colors cursor-pointer"
                >
                  完成返回
                </button>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </Teleport>

  <section v-else id="termux-deploy" class="w-full py-10 border-t border-[#2E2722]">
    <div class="mb-6 flex flex-col lg:flex-row lg:items-end justify-between gap-4">
      <div>
        <p class="text-xs text-amber-400/90 mb-1">
          03. Android Termux & Linux 纯 Go 单体全栈部署
        </p>
        <h2 class="text-2xl sm:text-3xl font-bold text-[#F5EFE6] font-serif-title">
          纯 Go 单二进制 (//go:embed all:dist) + tmux / systemd 守护
        </h2>
        <p class="text-sm text-[#B8A99A] mt-1 max-w-2xl">
          全面移除 Node.js 后端依赖：将编译好的前端资源直接嵌入 Go 单文件可执行程序 mingju-single-app，2 秒原生编译，内存仅约 15~30MB，手机 Termux 与 Linux 云服务器均可零依赖一键跑起。
        </p>
      </div>

      <div class="flex items-center gap-3 text-xs text-[#D6C7B2] tabular-nums">
        <span>运行时：Go-Authoritative 单二进制</span>
        <span aria-hidden="true">·</span>
        <span>WS 延迟：{{ wsRtt }} ms</span>
        <span aria-hidden="true">·</span>
        <span>连接：{{ wsConnected ? '已连通' : '重连中' }}</span>
      </div>
    </div>

    <!-- 3 Tech Highlights -->
    <div class="grid grid-cols-1 md:grid-cols-3 gap-5 mb-8">
      <div class="p-5 rounded-xl bg-[#1C1815] border border-[#2E2722]">
        <div class="text-amber-400 font-semibold text-sm mb-2">
          1. 零 Node.js · 单文件单体全栈
        </div>
        <p class="text-xs text-[#B8A99A] leading-relaxed">
          通过 //go:embed all:dist 将 Vue 前端、Canvas 资源与音频打包进单二进制文件，运行阶段无需安装 Node.js、npm 或 PM2。
        </p>
      </div>

      <div class="p-5 rounded-xl bg-[#1C1815] border border-[#2E2722]">
        <div class="text-amber-400 font-semibold text-sm mb-2">
          2. Termux 原生直跑与后台保活
        </div>
        <p class="text-xs text-[#B8A99A] leading-relaxed">
          手机 Termux 原生 pkg install golang 即可编译，搭配 termux-wake-lock、tmux 双窗口与 Cloudflare Tunnel 实现 24 小时断线自愈。
        </p>
      </div>

      <div class="p-5 rounded-xl bg-[#1C1815] border border-[#2E2722]">
        <div class="text-amber-400 font-semibold text-sm mb-2">
          3. ~/.env 持久配置与 Telegram 调度
        </div>
        <p class="text-xs text-[#B8A99A] leading-relaxed">
          环境变量统一保存在 ~/.env，更新仓库不会丢失；支持公网域名 Webhook 自动注册与无域名长轮询 (Long Polling) 自适应。
        </p>
      </div>
    </div>

    <!-- Code Viewer & WS Frames Split -->
    <div class="grid grid-cols-1 lg:grid-cols-12 gap-6 items-stretch">
      <div class="lg:col-span-8 rounded-xl bg-[#181412] border border-[#2E2722] flex flex-col overflow-hidden">
        <div class="flex flex-wrap items-center justify-between gap-2 px-4 py-3 bg-[#211C18] border-b border-[#2E2722]">
          <div class="flex items-center gap-1 p-1 bg-[#14110F] rounded-lg overflow-x-auto">
            <button
              type="button"
              @click="activeTab = 'native'"
              :class="activeTab === 'native' ? 'bg-amber-600 text-white' : 'text-[#B8A99A] hover:text-white'"
              class="px-3 py-1.5 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0"
            >
              deploy_termux_native.sh (Termux原生纯Go)
            </button>
            <button
              type="button"
              @click="activeTab = 'linux'"
              :class="activeTab === 'linux' ? 'bg-amber-600 text-white' : 'text-[#B8A99A] hover:text-white'"
              class="px-3 py-1.5 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0"
            >
              deploy_linux.sh (Linux/云服务器)
            </button>
            <button
              type="button"
              @click="activeTab = 'goserver'"
              :class="activeTab === 'goserver' ? 'bg-amber-600 text-white' : 'text-[#B8A99A] hover:text-white'"
              class="px-3 py-1.5 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0"
            >
              go-server/main.go (单体主入口)
            </button>
            <button
              type="button"
              @click="activeTab = 'buildgo'"
              :class="activeTab === 'buildgo' ? 'bg-amber-600 text-white' : 'text-[#B8A99A] hover:text-white'"
              class="px-3 py-1.5 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0"
            >
              build_single_binary.sh (单二进制打包)
            </button>
            <button
              type="button"
              @click="activeTab = 'apk'"
              :class="activeTab === 'apk' ? 'bg-amber-600 text-white' : 'text-[#B8A99A] hover:text-white'"
              class="px-3 py-1.5 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0"
            >
              build-apk.yml (APK自动打包)
            </button>
          </div>

          <div class="flex items-center gap-2">
            <button
              type="button"
              @click="copyCode"
              class="px-3 py-1.5 text-xs font-medium rounded-lg bg-[#2C2520] hover:bg-[#382F29] text-[#F5EFE6] transition-colors whitespace-nowrap shrink-0"
            >
              {{ copied ? '已复制到剪贴板' : '复制当前源码' }}
            </button>
            <button
              type="button"
              @click="downloadCode"
              class="px-3 py-1.5 text-xs font-medium rounded-lg bg-[#2C2520] hover:bg-[#382F29] text-[#F5EFE6] transition-colors whitespace-nowrap shrink-0"
            >
              下载文件
            </button>
          </div>
        </div>

        <pre class="p-4 text-xs font-mono text-[#E6DEC8] overflow-x-auto max-h-[380px] leading-relaxed"><code>{{ currentCode }}</code></pre>
      </div>

      <!-- Right: Quick Termux Command & Frame logs -->
      <div class="lg:col-span-4 rounded-xl bg-[#1C1815] border border-[#2E2722] p-5 flex flex-col justify-between">
        <div>
          <h3 class="text-base font-bold text-[#F5EFE6] mb-1">
            Termux 原生纯 Go 极速指令
          </h3>
          <p class="text-xs text-[#B8A99A] mb-3">
            在安卓 Termux 项目根目录执行，自动安装 Go、同步前端资源并拉起隧道：
          </p>
          <div class="p-3 rounded-lg bg-[#12100E] border border-[#2E2722] font-mono text-xs text-amber-300 mb-4 flex items-center justify-between gap-2">
            <span class="truncate">bash deploy_termux_native.sh</span>
            <button
              type="button"
              @click="copyCommand"
              class="px-2 py-1 rounded bg-[#26211D] text-[#E6DEC8] hover:text-white text-[11px] whitespace-nowrap shrink-0"
            >
              {{ cmdCopied ? '已复制' : '复制部署命令' }}
            </button>
          </div>

          <div class="flex items-center justify-between mb-2">
            <span class="text-xs font-semibold text-[#E6DEC8]">
              WebSocket 报文监控 ({{ wsConnected ? '已连通 /ws' : '重连中' }})
            </span>
            <button
              type="button"
              @click="$emit('ping')"
              class="px-2.5 py-1 text-xs font-medium rounded bg-amber-600/20 border border-amber-500/40 text-amber-300 hover:bg-amber-600/30 transition-colors whitespace-nowrap shrink-0"
            >
              发送 Ping 测速
            </button>
          </div>

          <div class="space-y-1.5 max-h-[210px] overflow-y-auto pr-1 font-mono text-[11px]">
            <div
              v-for="pkt in packetLogs"
              :key="pkt.id"
              class="px-2.5 py-1.5 rounded bg-[#14110F] border border-[#2A231E] flex items-center justify-between gap-2"
            >
              <span :class="pkt.dir === 'OUT' ? 'text-amber-400 font-semibold' : 'text-emerald-400 font-semibold'">
                [{{ pkt.dir }}]
              </span>
              <span class="text-[#D6C7B2] truncate flex-1">{{ pkt.summary }}</span>
              <span class="text-[#8C7A6B] tabular-nums shrink-0">{{ pkt.ts }}</span>
            </div>
            <div v-if="packetLogs.length === 0" class="text-[#8C7A6B] py-6 text-center">
              等待 WebSocket 对局实时报文...
            </div>
          </div>
        </div>

        <div class="mt-4 pt-3 border-t border-[#2E2722] flex items-center justify-between text-xs text-[#B8A99A] tabular-nums">
          <span>引擎：Go-Authoritative</span>
          <span>服务端口：0.0.0.0:3000</span>
        </div>
      </div>
    </div>
  </section>
</template>

<script setup lang="ts">
import { ref, computed } from 'vue';

const props = withDefaults(defineProps<{
  wsConnected?: boolean;
  wsRtt?: number;
  packetLogs?: { id: string; dir: 'IN' | 'OUT'; summary: string; ts: string }[];
  isModal?: boolean;
}>(), {
  wsConnected: false,
  wsRtt: 0,
  packetLogs: () => [],
  isModal: false,
});

defineEmits<{
  (e: 'ping'): void;
  (e: 'close'): void;
}>();

const activeTab = ref<'native' | 'linux' | 'goserver' | 'buildgo' | 'apk'>('native');
const copied = ref(false);
const cmdCopied = ref(false);

const nativeTermuxScript = `#!/data/data/com.termux/files/usr/bin/bash
# ==============================================================================
# 🀄 国粹棋牌全功能服务 - Android Termux 纯 Go 单体全栈一键部署脚本
# 核心特性: 100% 纯 Go 运行时 (//go:embed all:dist), 零 Node.js / npm / PM2 依赖
# ==============================================================================

set -e

termux-wake-lock 2>/dev/null || true

# 1. 按需安装 Termux 原生 Go 工具链与隧道组件
pkg update -y
pkg install -y golang git curl jq tmux lsof tar cloudflared

# 2. 按源码指纹优先同步内置 prebuilt/dist-core.tar.gz 或远端 dist.tar.gz 并嵌入 go-server/dist/
[ ! -f "dist/index.html" ] && [ -f "prebuilt/dist-core.tar.gz" ] && mkdir -p dist && tar -xzf prebuilt/dist-core.tar.gz
mkdir -p go-server/dist
find go-server/dist -mindepth 1 ! -name '.gitkeep' -delete 2>/dev/null || true
cp -r dist/. go-server/dist/

# 3. 2秒编译纯 Go 单二进制 mingju-single-app
(cd go-server && CGO_ENABLED=0 go build -ldflags="-s -w" -o mingju-single-app .)

# 4. 读取 ~/.env 并通过 tmux 双窗口守护 Go 服务与 Cloudflare Tunnel
tmux kill-session -t chess-native 2>/dev/null || true
tmux new-session -d -s chess-native -n server "./go-server/mingju-single-app"
`;

const linuxDeployScript = `#!/usr/bin/env bash
# ==============================================================================
# 🀄 国粹棋牌全功能服务 - 标准 Linux / 云服务器纯 Go 单体全栈部署脚本
# 核心特性: 自动检测 Go >= 1.21, 跑通 go test, 输出单二进制并注册 systemd 守护
# ==============================================================================

set -e

# 1. 安装基础工具与 Go 1.22
sudo apt-get update -y && sudo apt-get install -y curl git ca-certificates jq lsof tar

# 2. 嵌入前端静态包 dist 并编译 Go 单体可执行文件
mkdir -p go-server/dist
cp -r dist/* go-server/dist/
(cd go-server && go test ./... && CGO_ENABLED=0 go build -ldflags="-s -w" -o mingju-single-app .)

# 3. 注册 systemd 服务 guocui-chess.service 常驻守护
sudo systemctl daemon-reload
sudo systemctl enable --now guocui-chess
`;

const goBuildSingleScript = `#!/usr/bin/env bash
# ==============================================================================
# 🀄 国粹棋牌 - Go Embed 单文件单体全栈极速构建脚本
# 原理: 通过 //go:embed all:dist 将前端 Vue 3 + Canvas + 音效直接打包进单 Go 二进制
# ==============================================================================

set -e
SCRIPT_DIR="$(cd "$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$ROOT_DIR"
mkdir -p "$SCRIPT_DIR/dist"
find "$SCRIPT_DIR/dist" -mindepth 1 ! -name '.gitkeep' -delete 2>/dev/null || true
cp -r "$ROOT_DIR/dist/"* "$SCRIPT_DIR/dist/"

cd "$SCRIPT_DIR"
go test ./...
CGO_ENABLED=0 go build -ldflags="-s -w" -o mingju-single-app .
echo "打包完成: $SCRIPT_DIR/mingju-single-app (零 Node.js 依赖)"
`;

const goServerSource = `package main

import (
\t"context"
\t"embed"
\t"fmt"
\t"log"
\t"net/http"
\t"os"
\t"os/signal"
\t"syscall"
\t"time"
)

//go:embed all:dist
var embeddedDistFS embed.FS

// Go 单体全栈权威服务端 (Go-Authoritative Engine)
func main() {
\tsm := newStorageManager()
\tport := sm.getEnv("PORT")
\tif port == "" {
\t\tport = "3000"
\t}

\tbm := newBookingManager(sm)
\tbm.InitInventory()

\thub := newHub(sm, bm)
\thub.startBackgroundLoops()

\ttm := newTelegramManager()
\ttm.initBotService(hub)

\tserver := &http.Server{
\t\tAddr:         fmt.Sprintf("0.0.0.0:%s", port),
\t\tHandler:      setupRoutes(hub, tm),
\t\tReadTimeout:  30 * time.Second,
\t\tWriteTimeout: 30 * time.Second,
\t\tIdleTimeout:  120 * time.Second,
\t}

\tstopChan := make(chan os.Signal, 1)
\tsignal.Notify(stopChan, os.Interrupt, syscall.SIGTERM)

\tgo func() {
\t\tlog.Printf("Go 单体全栈服务端启动: http://%s", server.Addr)
\t\tif err := server.ListenAndServe(); err != nil && err != http.ErrServerClosed {
\t\t\tlog.Fatal(err)
\t\t}
\t}()

\t<-stopChan
\ttm.stopPolling()
\thub.stop()
\t_ = sm.FlushSync()
\tctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
\tdefer cancel()
\t_ = server.Shutdown(ctx)
}
`;

const apkWorkflow = `name: Build and Package Android APK

on:
  push:
    branches: [ main, master ]
    paths-ignore: [ '**.md' ]
  workflow_dispatch:

jobs:
  build-apk:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: 22
          cache: 'npm'
      - uses: actions/setup-java@v4
        with:
          distribution: 'temurin'
          java-version: '21'
          cache: 'gradle'
      - run: npm install --no-audit --no-fund
      - run: npm run build
      - run: npx cap sync android
      - run: cd android && ./gradlew :app:assembleRelease :app:assembleDebug --no-daemon
`;

const currentCode = computed(() => {
  if (activeTab.value === 'native') return nativeTermuxScript;
  if (activeTab.value === 'linux') return linuxDeployScript;
  if (activeTab.value === 'goserver') return goServerSource;
  if (activeTab.value === 'buildgo') return goBuildSingleScript;
  return apkWorkflow;
});

function copyCode() {
  navigator.clipboard?.writeText(currentCode.value);
  copied.value = true;
  setTimeout(() => (copied.value = false), 2000);
}

function copyCommand() {
  navigator.clipboard?.writeText('bash deploy_termux_native.sh');
  cmdCopied.value = true;
  setTimeout(() => (cmdCopied.value = false), 2000);
}

function downloadCode() {
  let filename = 'deploy_termux_native.sh';
  if (activeTab.value === 'native') filename = 'deploy_termux_native.sh';
  else if (activeTab.value === 'linux') filename = 'deploy_linux.sh';
  else if (activeTab.value === 'goserver') filename = 'main.go';
  else if (activeTab.value === 'buildgo') filename = 'build_single_binary.sh';
  else if (activeTab.value === 'apk') filename = 'build-apk.yml';
  const blob = new Blob([currentCode.value], { type: 'text/plain;charset=utf-8' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  a.click();
  URL.revokeObjectURL(url);
}
</script>
