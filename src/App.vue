<template>
  <div
    :class="isRotated90 ? 'app-rotated-90' : 'app-standard'"
    class="bg-[#EFE5D3] text-[#3C2C1E] selection:bg-[#DECBA4] selection:text-[#2C1D11] select-none overflow-hidden"
  >

    <!-- 3D Hardware-Accelerated Special Effects & Particle Engine -->
    <Game3DEffects ref="fxRef" />

    <!-- Top-level Global Toast Speech Bubble -->
    <Transition name="fade">
      <div
        v-if="activeSpeechBubble"
        class="fixed top-3 left-1/2 -translate-x-1/2 z-[120] pointer-events-none flex flex-col items-center animate-bounce-once"
      >
        <div class="px-4 py-1.5 rounded-2xl bg-gradient-to-r from-[#2A180E]/95 via-[#3D2314]/95 to-[#2A180E]/95 border border-amber-500/60 shadow-[0_8px_25px_rgba(0,0,0,0.9)] flex items-center gap-2 text-xs font-serif text-amber-200">
          <span class="text-sm">🏮</span>
          <span class="tracking-wider">{{ activeSpeechBubble }}</span>
          <span class="text-xs text-amber-400">🔊</span>
        </div>
      </div>
    </Transition>

    <!-- ======================================================== -->
    <!-- TOP NAVIGATION BAR (LOBBY MODE)                          -->
    <!-- ======================================================== -->
    <!-- TOP NAVIGATION BAR (LOBBY MODE - 典雅大气高横幅规格)              -->
    <!-- ======================================================== -->
    <header
      v-if="currentView === 'lobby'"
      class="w-full px-4 sm:px-6 safe-area-x py-3 sm:py-3.5 bg-[#FAF4E8] border-b border-[#D8C7B0] shadow-xs shrink-0"
    >
      <div class="max-w-[1360px] mx-auto flex items-center justify-between gap-1.5 sm:gap-2">
        <!-- 全部功能按钮组 (统一均等间隔 gap-1.5) -->
        <div class="flex items-center gap-1.5 sm:gap-2 flex-wrap">
          <!-- 1. 账号/登录按钮 -->
          <button
            type="button"
            @click="showAuthModal = true"
            class="h-9 sm:h-9.5 px-3 sm:px-3.5 rounded-xl bg-gradient-to-r from-amber-600 to-amber-500 hover:from-amber-500 hover:to-amber-400 text-white font-serif font-bold text-xs flex items-center gap-1 shadow-sm transition-all active:scale-95 border border-amber-400/50 cursor-pointer whitespace-nowrap"
            title="账号中心与登录切换"
          >
            <span class="text-xs">👤</span>
            <span>{{ userProfile.isLoggedIn ? userProfile.name : '登录' }}</span>
          </button>

          <!-- 2. 💬 牌友聊天室按钮 -->
          <button
            type="button"
            @click="enterTeahouseChatroom"
            class="h-9 sm:h-9.5 px-3 sm:px-3.5 rounded-xl bg-gradient-to-r from-[#241B14] via-[#2F2218] to-[#201711] hover:from-[#32251B] hover:to-[#2B1F17] text-amber-300 font-serif font-bold text-xs flex items-center gap-1 shadow-sm transition-all active:scale-95 border border-amber-500/60 hover:border-amber-400 cursor-pointer whitespace-nowrap"
            title="进入牌友聊天室，语音交流与牌友组局"
          >
            <span class="text-xs">💬</span>
            <span>聊天室</span>
          </button>

          <!-- 3. 单机试玩按钮 -->
          <button
            type="button"
            @click="showOfflineSoloModal = true"
            class="h-9 sm:h-9.5 px-3 sm:px-3.5 rounded-xl bg-gradient-to-r from-[#5C4533] to-[#433022] hover:from-[#4E3929] hover:to-[#38271A] text-[#FAF4E8] font-serif font-bold text-xs flex items-center gap-1 shadow-sm transition-all active:scale-95 border border-[#7D6049] cursor-pointer whitespace-nowrap"
            title="无需联网，随时体验本地人机对弈"
          >
            <span class="text-xs">🎮</span>
            <span>试玩</span>
          </button>

          <!-- 4. 安卓APK下载按钮 -->
          <a
            :href="directApkDownloadUrl"
            download="chess-game-release.apk"
            @click="handleDirectDownloadApk($event)"
            class="h-9 sm:h-9.5 px-3 sm:px-3.5 rounded-xl bg-gradient-to-r from-emerald-800 to-emerald-700 hover:from-emerald-700 hover:to-emerald-600 text-white font-serif font-bold text-xs flex items-center gap-1 shadow-sm transition-all active:scale-95 border border-emerald-500/50 cursor-pointer text-decoration-none select-none whitespace-nowrap"
            :class="{ 'opacity-80 pointer-events-none': isDownloadingApk }"
            title="点击直接下载最新 Android APK 安装包"
          >
            <span class="text-xs">{{ isDownloadingApk ? '⏳' : '📲' }}</span>
            <span>{{ isDownloadingApk ? downloadProgressText : 'APK' }}</span>
          </a>

          <!-- 5. 实时网络网速状态按钮 (普通玩家仅静默检测状态，管理员可打开配置) -->
          <button
            type="button"
            @click="handleNetworkStatusClick"
            class="h-9 sm:h-9.5 px-2.5 sm:px-3 rounded-xl border text-xs font-mono font-bold flex items-center gap-1 shadow-sm whitespace-nowrap select-none cursor-pointer transition-all active:scale-95 hover:brightness-95"
            :class="networkStatusColorClass"
            :title="userProfile.isAdmin ? `实时网络状态：${networkStatusText} (${wsRtt}ms) · 管理员配置服务器` : `实时网络状态：${networkStatusText} (${wsRtt}ms)`"
          >
            <span class="relative flex h-2 w-2 items-center justify-center shrink-0">
              <span
                v-if="!wsConnected"
                class="animate-ping absolute inline-flex h-full w-full rounded-full opacity-75"
                :class="networkDotBgClass"
              ></span>
              <span
                class="relative inline-flex rounded-full h-2 w-2"
                :class="networkDotBgClass"
              ></span>
            </span>
            <span class="text-xs">📶</span>
            <span>{{ networkStatusLabel }}</span>
          </button>
        </div>

        <!-- 右侧：积分管理钱庄按钮 (保持固定在最右侧) -->
        <div class="flex items-center shrink-0 pl-2">
          <button
            type="button"
            @click="openPointsModal"
            class="h-9 sm:h-9.5 px-3 sm:px-3.5 rounded-xl bg-gradient-to-r from-[#241B14] via-[#2F2218] to-[#201711] hover:from-[#32251B] hover:to-[#2B1F17] text-amber-300 font-serif font-bold text-xs flex items-center gap-1 shadow-sm transition-all active:scale-95 border border-amber-500/50 hover:border-amber-400 cursor-pointer whitespace-nowrap"
            title="钱庄账户与积分管理"
          >
            <span class="text-xs text-amber-400">🪙</span>
            <span>钱庄 ({{ userProfile.coins.toLocaleString() }}分)</span>
          </button>
        </div>
      </div>
    </header>

    <!-- ======================================================== -->
    <!-- VIEW 1: GAME HALL LOBBY (仅显示所有游戏板块，横屏3列)         -->
    <!-- ======================================================== -->
    <main v-if="currentView === 'lobby'" class="flex-1 w-full max-w-[1200px] mx-auto px-4 sm:px-8 py-3 flex flex-col justify-center overflow-hidden">
      <!-- 所有游戏板块 (三大经典国粹游戏，横屏三列沉浸式卡片) -->
      <div class="grid grid-cols-3 gap-3.5 sm:gap-5 w-full h-[calc(100%-8px)] max-h-[310px] items-stretch">
        <div
          v-for="g in GAME_MODULES"
          :key="g.id"
          @click="enterGame(g.id)"
          class="game-compact-card group relative rounded-2xl p-3 border transition-all duration-300 flex flex-col justify-between overflow-hidden cursor-pointer hover:-translate-y-1 hover:shadow-xl active:scale-[0.98]"
          :class="[g.cardBg, g.cardBorder]"
          :style="{
            boxShadow: `0 8px 24px -4px ${g.glowColor}, 0 12px 18px -4px rgba(0,0,0,0.5)`
          }"
        >
          <!-- 3D 光泽高光覆盖层 -->
          <div
            class="absolute inset-0 bg-gradient-to-tr from-white/0 via-white/5 to-white/15 opacity-40 group-hover:opacity-100 transition-opacity pointer-events-none rounded-2xl"
          ></div>

          <!-- 背景光晕 -->
          <div
            class="absolute -right-6 -bottom-6 w-32 h-32 rounded-full blur-2xl opacity-25 group-hover:opacity-50 transition-opacity pointer-events-none"
            :style="{ backgroundColor: g.accentColor }"
          ></div>

          <!-- 卡片内容 -->
          <div class="relative z-10 flex flex-col justify-between h-full space-y-1.5">
            <!-- 顶部：游戏名称与说明，及右上角专属规则按钮 -->
            <div class="min-w-0 flex items-start justify-between gap-1">
              <div class="min-w-0 flex-1">
                <h3 class="text-lg sm:text-xl md:text-2xl font-black text-[#3C2C1E] font-serif-title tracking-tight group-hover:text-[#2A1E14] transition-colors truncate">
                  {{ g.name }}
                </h3>
                <p class="text-[10px] sm:text-[11px] text-[#6B5744] mt-0.5 truncate leading-tight">
                  {{ g.tagline }}
                </p>
              </div>

              <!-- 三大游戏板块右上角规则按钮 -->
              <button
                type="button"
                @click.stop="openGameRules(g.id)"
                class="px-2 py-0.5 sm:px-2.5 sm:py-1 rounded-lg bg-gradient-to-r from-amber-700 via-amber-600 to-amber-700 hover:from-amber-600 hover:to-amber-500 text-amber-100 font-serif font-bold text-[10px] sm:text-xs shadow-xs border border-amber-400/60 transition-all active:scale-90 cursor-pointer shrink-0 flex items-center gap-0.5 z-20"
                :title="`查看【${g.name}】玩法规则与计分细则`"
              >
                <span>📜</span>
                <span>规则</span>
              </button>
            </div>

            <!-- 中部：SVG图片展示区 (烟三固定显示，十三张扇形显示同花顺) -->
            <div class="flex items-center justify-center py-1">
              <template v-if="g.id === 'yansan'">
                <div class="flex items-center gap-2">
                  <div class="w-16 h-24 sm:w-20 sm:h-30 rounded-md overflow-hidden shadow-md flex items-center justify-center transition-transform duration-500 group-hover:scale-105 border border-[#D8C7B0] bg-[#FFFDF8]">
                    <img src="/cards/ace_of_spades.svg" alt="黑桃A" class="w-full h-full object-cover" />
                  </div>
                  <div class="w-16 h-24 sm:w-20 sm:h-30 rounded-md overflow-hidden shadow-md flex items-center justify-center transition-transform duration-500 group-hover:scale-105 border border-[#D8C7B0] bg-[#FFFDF8]">
                    <img src="/cards/3_of_spades.svg" alt="黑桃3" class="w-full h-full object-cover" />
                  </div>
                </div>
              </template>
              <template v-else-if="g.id === 'shisanshui'">
                <div class="flex flex-col items-center justify-center gap-1.5 py-0.5 scale-100 sm:scale-105">
                  <!-- 黑桃同花顺 10 J Q K A 扇形 -->
                  <div class="flex items-center -space-x-3.5 group-hover:-space-x-2.5 transition-all duration-300">
                    <div
                      v-for="(card, idx) in ['10_of_spades', 'jack_of_spades', 'queen_of_spades', 'king_of_spades', 'ace_of_spades']"
                      :key="card"
                      class="w-[39px] h-[57px] sm:w-[45px] sm:h-[65px] rounded-[4px] overflow-hidden shadow-md border border-[#D8C7B0] bg-white flex items-center justify-center transition-all duration-300 group-hover:scale-105"
                      :style="{
                        transform: `rotate(${(idx - 2) * 5}deg) translateY(${Math.abs(idx - 2) * 2}px)`,
                        zIndex: idx
                      }"
                    >
                      <img :src="`/cards/${card}.svg`" :alt="card" class="w-full h-full object-cover scale-[1.03]" />
                    </div>
                  </div>
                  <!-- 红桃同花顺 10 J Q K A 扇形 -->
                  <div class="flex items-center -space-x-3.5 group-hover:-space-x-2.5 transition-all duration-300">
                    <div
                      v-for="(card, idx) in ['10_of_hearts', 'jack_of_hearts', 'queen_of_hearts', 'king_of_hearts', 'ace_of_hearts']"
                      :key="card"
                      class="w-[39px] h-[57px] sm:w-[45px] sm:h-[65px] rounded-[4px] overflow-hidden shadow-md border border-[#D8C7B0] bg-white flex items-center justify-center transition-all duration-300 group-hover:scale-105"
                      :style="{
                        transform: `rotate(${(idx - 2) * 5}deg) translateY(${Math.abs(idx - 2) * 2}px)`,
                        zIndex: idx
                      }"
                    >
                      <img :src="`/cards/${card}.svg`" :alt="card" class="w-full h-full object-cover scale-[1.03]" />
                    </div>
                  </div>
                </div>
              </template>
              <template v-else-if="g.id === 'mahjong'">
                <div class="flex items-center gap-2">
                  <div class="w-16 h-24 sm:w-20 sm:h-30 rounded-md overflow-hidden shadow-md flex items-center justify-center transition-transform duration-500 group-hover:scale-105 border border-[#D8C7B0] bg-[#FFFDF8]">
                    <img src="/mahjong/03-red-dragon.svg" alt="红中" class="w-full h-full object-cover" />
                  </div>
                  <div class="w-16 h-24 sm:w-20 sm:h-30 rounded-md overflow-hidden shadow-md flex items-center justify-center transition-transform duration-500 group-hover:scale-105 border border-[#D8C7B0] bg-[#FFFDF8]">
                    <img src="/mahjong/02-green-dragon.svg" alt="发财" class="w-full h-full object-cover" />
                  </div>
                </div>
              </template>
              <template v-else>
                <div class="w-16 h-22 sm:w-20 sm:h-28 rounded-xl overflow-hidden shadow-md border border-[#D8C7B0] bg-[#FFFDF8] flex items-center justify-center transition-transform duration-500 group-hover:scale-105 p-1.5">
                  <img
                    :src="getGameSvg(g.id)"
                    alt="Game SVG Asset"
                    class="w-full h-full object-contain transition-all duration-700"
                  />
                </div>
              </template>
            </div>

            <!-- 专属在线人数状态微缩条 -->
            <div
              class="w-full py-1 px-2.5 rounded-lg border flex items-center justify-between text-[10px] sm:text-[11px] shadow-xs transition-transform group-hover:scale-[1.02] bg-[#FAF4E8] border-[#D8C7B0]"
            >
              <span class="font-bold text-[#3C2C1E] flex items-center gap-1 font-serif">
                <span class="text-amber-600">🔥</span>
                <span>当前在线人数</span>
              </span>
              <span class="text-[#5C4533] font-mono font-bold shrink-0 flex items-center gap-1.5">
                <span class="w-1.5 h-1.5 rounded-full bg-emerald-500"></span>
                <span>{{ g.onlinePlayers.toLocaleString() }} 人</span>
              </span>
            </div>
          </div>

          <!-- 底部动作栏：准入与一键入座 -->
          <div class="relative z-10 pt-2 mt-2 border-t border-[#D8C7B0] flex items-center justify-between">
            <span class="text-[10px] sm:text-[11px] font-mono font-bold text-[#5C4533]">
              🪙 准入 {{ g.baseStake }} 分
            </span>
            <div class="flex items-center">
              <button
                type="button"
                @click.stop="enterGame(g.id)"
                class="px-2.5 sm:px-3 py-1 text-[11px] font-bold rounded-lg text-[#FAF4E8] shadow-sm transition-all duration-300 group-hover:scale-105 active:scale-95 flex items-center gap-1 cursor-pointer bg-gradient-to-r from-[#5C4533] to-[#433022] hover:from-[#4E3929] hover:to-[#38271A] border border-[#7D6049]"
              >
                <span>入座</span>
                <span class="text-[10px]">→</span>
              </button>
            </div>
          </div>
        </div>
      </div>
    </main>

    <!-- ======================================================== -->
    <!-- VIEW 2: DEDICATED LANDSCAPE GAME ARENA (横屏竞技舞台)        -->
    <!-- ======================================================== -->
    <div
      v-else-if="currentView === 'arena'"
      class="relative w-full h-full flex flex-col select-none overflow-hidden"
      :style="{
        backgroundColor: currentTheme.feltColor,
        background: `radial-gradient(ellipse at 50% 45%, ${currentTheme.highlightColor || currentTheme.feltColor} 0%, ${currentTheme.feltColor} 55%, ${currentTheme.edgeColor || '#3F1803'} 100%)`
      }"
    >
      <!-- Overhead Ambient Table Light Spotlight Overlay -->
      <div class="absolute inset-0 pointer-events-none bg-[radial-gradient(ellipse_at_50%_40%,rgba(255,255,255,0.12)_0%,rgba(255,255,255,0)_65%)] z-1"></div>

      <!-- In-Table Top Panoramic Felt HUD (全透明无遮挡顶沿栏) -->
      <div
        class="absolute top-0 left-0 right-0 h-10 px-3 sm:px-5 safe-area-x flex items-center justify-between z-30 transition-all bg-transparent border-b border-transparent"
      >
        <!-- Left: Game Scene Display / Voice Broadcast (左上角展示；语音播放中时暂时遮挡场景名称，播放结束后自动恢复，绝不遮挡中央牌桌与牌型) -->
        <div class="relative flex items-center min-h-[34px]">
          <!-- Normal Scene Display (when no voice is currently playing) -->
          <div
            v-if="!activePlayingVoice"
            class="flex items-center gap-1.5 px-2.5 py-1 rounded-xl bg-black/45 border border-amber-500/30 backdrop-blur-md shadow-sm transition-all"
          >
            <span class="text-base sm:text-lg filter drop-shadow">{{ activeModuleInfo?.icon }}</span>
            <span class="font-bold text-xs sm:text-sm text-amber-200 font-serif-title drop-shadow whitespace-nowrap">
              {{ currentSceneDisplayName || activeModuleInfo?.name }}
            </span>
            <button
              v-if="isPracticeMode"
              type="button"
              @click="returnToLobby(true)"
              class="px-2 py-0.5 rounded-lg bg-gradient-to-r from-red-950/90 via-[#3B0D0B]/90 to-amber-950/90 hover:from-red-900 hover:to-rose-800 border border-red-500/80 text-red-100 text-[10px] sm:text-xs font-serif font-bold flex items-center gap-1 shadow-sm active:scale-95 cursor-pointer transition-all whitespace-nowrap shrink-0 group"
              title="点击退出单机试玩模式并返回游戏大厅"
            >
              <span class="text-xs filter drop-shadow group-hover:rotate-12 transition-transform">🚪</span>
              <span class="tracking-wider">退出试玩</span>
            </button>
          </div>

          <!-- Real-Time Voice Broadcast Banner (显示在左上角暂时遮挡游戏场景名称，播放完毕后自动恢复，避免遮挡牌桌牌面) -->
          <div
            v-else
            class="flex items-center gap-2 px-3 sm:px-3.5 py-1 rounded-xl bg-gradient-to-r from-emerald-950/95 via-black/95 to-emerald-950/95 border-2 border-emerald-400 shadow-[0_0_25px_rgba(16,185,129,0.7)] backdrop-blur-md animate-pulse z-40"
          >
            <span class="text-emerald-400 text-sm animate-bounce">🔊</span>
            <span class="text-xs font-black text-amber-300 font-serif-title truncate max-w-[90px] sm:max-w-[140px]">{{ activePlayingVoice.sender }}</span>
            <span class="text-[11px] text-[#E6DEC8] whitespace-nowrap">语音广播中 ({{ activePlayingVoice.duration }}s)</span>
            <div class="flex items-center gap-0.5 h-3 pl-1">
              <span class="w-1 bg-emerald-400 rounded-full h-2 animate-pulse"></span>
              <span class="w-1 bg-emerald-300 rounded-full h-3 animate-pulse"></span>
              <span class="w-1 bg-emerald-400 rounded-full h-1.5 animate-pulse"></span>
              <span class="w-1 bg-emerald-300 rounded-full h-2.5 animate-pulse"></span>
            </div>
          </div>
        </div>

        <!-- Right: Actions, Fullscreen, Coins, Audio, Danmaku & Chat -->
        <div class="flex items-center gap-1 sm:gap-1.5">

          <!-- Coins Badge (Click opens Points Management) -->
          <button
            type="button"
            @click="openPointsModal"
            class="px-2 sm:px-2.5 py-1 rounded-xl bg-black/60 border border-amber-500/50 text-amber-300 font-mono font-bold text-xs flex items-center gap-1 shadow-sm active:scale-95 cursor-pointer shrink-0"
            title="钱庄账户"
          >
            <span>🪙</span>
            <span class="tabular-nums font-bold">{{ userProfile.coins }}</span>
          </button>

          <!-- 语音聊天按钮 (原麦克风按钮改名为语音聊天，始终可见) -->
          <div class="relative flex items-center shrink-0">
            <!-- 待机状态：点击开始录音 -->
            <button
              v-if="!isRecordingVoice"
              type="button"
              @click="startVoiceRecording"
              class="px-2.5 sm:px-3 py-1 rounded-xl bg-gradient-to-r from-amber-950/80 via-black/80 to-amber-950/80 hover:bg-black/90 border border-amber-500/60 hover:border-amber-400 text-amber-300 text-xs font-bold flex items-center gap-1.5 shadow-sm active:scale-95 cursor-pointer transition-all shrink-0"
              title="点击开始语音聊天录音 (最长20秒，发送后全员收听)"
            >
              <span class="text-xs sm:text-sm">🎙️</span>
              <span class="font-serif">语音聊天</span>
            </button>

            <!-- 录音中状态：点击发送语音或20秒倒计时结束自动发送 -->
            <div v-else class="flex items-center gap-1 shrink-0">
              <button
                type="button"
                @click="stopAndSendVoiceRecording"
                class="px-2.5 sm:px-3 py-1 rounded-xl bg-gradient-to-r from-red-600 via-rose-600 to-red-500 border border-red-300 text-white text-xs font-bold flex items-center gap-1.5 shadow-lg shadow-red-600/50 animate-pulse active:scale-95 cursor-pointer transition-all whitespace-nowrap"
                title="点击发送语音聊天，或20秒倒计时结束自动发送"
              >
                <span class="w-2 h-2 rounded-full bg-white animate-ping shrink-0"></span>
                <span>发送语音 ({{ 20 - recordingSeconds }}s)</span>
              </button>

              <button
                type="button"
                @click="cancelVoiceRecording"
                class="w-6 h-6 rounded-lg bg-black/80 hover:bg-black border border-white/20 text-[#D8C7B5] hover:text-white text-[10px] flex items-center justify-center cursor-pointer shrink-0"
                title="取消录音"
              >
                ✕
              </button>
            </div>

            <!-- 麦克风权限 / 异常提示气泡 -->
            <div
              v-if="micErrorTip"
              class="absolute top-10 right-0 z-50 px-2.5 py-1.5 rounded-xl bg-gradient-to-r from-red-950 via-stone-900 to-red-950 border border-red-400 text-red-200 text-[10px] font-bold shadow-2xl backdrop-blur-md flex items-center gap-1.5 whitespace-nowrap animate-bounce"
            >
              <span>⚠️</span>
              <span>{{ micErrorTip }}</span>
              <button
                type="button"
                @click="micErrorTip = ''"
                class="w-4 h-4 rounded bg-white/20 text-white flex items-center justify-center text-[9px] cursor-pointer ml-1"
              >
                ✕
              </button>
            </div>
          </div>

          <!-- 卫星天线按钮 (点击打开茶楼台词语音抽屉，纯图标不显示文字) -->
          <button
            type="button"
            @click="showChatDrawer = !showChatDrawer"
            class="w-7 h-7 sm:w-8 sm:h-8 rounded-xl border flex items-center justify-center text-xs transition-all active:scale-95 cursor-pointer shrink-0"
            :class="showChatDrawer ? 'bg-amber-600/50 text-amber-300 border-amber-500/80 shadow-[0_0_10px_rgba(245,158,11,0.4)]' : 'bg-black/60 text-white/80 border-white/15 hover:border-amber-400 hover:text-white'"
            title="茶楼台词语音与弹幕"
          >
            📡
          </button>

          <!-- Quick Audio Mute -->
          <button
            type="button"
            @click="toggleSound"
            class="w-7 h-7 sm:w-8 sm:h-8 rounded-xl bg-black/60 border border-white/15 flex items-center justify-center text-xs text-white/90 active:scale-90 cursor-pointer shrink-0"
            title="静音开关"
          >
            {{ soundOn ? '🔊' : '🔇' }}
          </button>

          <!-- Fullscreen Toggle Button -->
          <button
            type="button"
            @click="toggleFullscreen"
            class="w-7 h-7 sm:w-8 sm:h-8 rounded-xl bg-black/60 border border-white/15 flex items-center justify-center text-xs text-white/90 active:scale-90 hover:text-white cursor-pointer shrink-0"
            title="点击切换全屏沉浸对战模式"
          >
            ⛶
          </button>
        </div>
      </div>

      <!-- Center Fullscreen Table Stage Area (全屏无黑边牌桌舞台) -->
      <div class="w-full h-full absolute inset-0 overflow-hidden flex flex-col items-center justify-center p-0">

        <!-- Fullscreen Floating Danmaku Stream Layer (书法古风雅致弹幕) -->
        <div v-if="danmakuEnabled" class="absolute inset-0 pointer-events-none z-35 overflow-hidden">
          <div
            v-for="dm in danmakuItems"
            :key="dm.id"
            class="danmaku-item absolute flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-gradient-to-r from-black/95 via-[#22160F]/95 to-black/95 border border-amber-500/40 backdrop-blur-md whitespace-nowrap shadow-[0_4px_20px_rgba(0,0,0,0.85)] text-xs"
            :style="{
              top: `${dm.top}%`,
              animationDuration: `${dm.duration}s`
            }"
          >
            <span class="text-sm filter drop-shadow">{{ dm.avatar || '🏮' }}</span>
            <span class="font-serif font-bold text-amber-300 text-[11px]">{{ dm.sender }}:</span>
            <span class="text-[#FDFBF7] font-serif tracking-wide">“{{ dm.text }}”</span>
            <span class="text-[10px] text-amber-400/90 animate-pulse">🔊</span>
          </div>
        </div>


        <!-- Central Panoramic Game Table Frame (全屏伸展自适应，无多余外框挤压) -->
        <div class="w-full h-full flex flex-col items-center justify-center relative transition-all min-h-0">
          <!-- 3 Canvas Game Engines Inheriting Matching Color & Real Players -->
          <YansanCanvas
            v-if="activeGameType === 'yansan'"
            :table-theme="currentTheme"
            :is-rotated-90="isRotated90"
            :scene-mode="activeYansanScene"
            :room-players="currentWaitingRoomPlayers"
            :current-user="currentUserForTable"
            :room-id="activeRoomId"
            :initial-deal="currentRoomDeal"
            :reconnect-snapshot="lastSceneReconnectSnapshot"
            :ws="wsRef"
            :is-practice-mode="isPracticeMode"
            @move="onGameMove"
            @restart="onGameRestart"
            @fx="onGameFx"
            @exit="returnToLobby(true)"
          />
          <ShisanshuiCanvas
            v-else-if="activeGameType === 'shisanshui'"
            :table-theme="currentTheme"
            :is-rotated-90="isRotated90"
            :scene-mode="activeShisanshuiScene"
            :room-players="currentWaitingRoomPlayers"
            :current-user="currentUserForTable"
            :room-id="activeRoomId"
            :initial-deal="currentRoomDeal"
            :reconnect-snapshot="lastSceneReconnectSnapshot"
            :ws="wsRef"
            :is-practice-mode="isPracticeMode"
            @move="onGameMove"
            @restart="onGameRestart"
            @fx="onGameFx"
            @exit="returnToLobby(true)"
          />
          <MahjongCanvas
            v-else-if="activeGameType === 'mahjong'"
            :table-theme="currentTheme"
            :is-rotated-90="isRotated90"
            :scene-mode="activeMahjongScene"
            :room-players="currentWaitingRoomPlayers"
            :current-user="currentUserForTable"
            :room-id="activeRoomId"
            :initial-deal="currentRoomDeal"
            :reconnect-snapshot="lastSceneReconnectSnapshot"
            :ws="wsRef"
            :is-practice-mode="isPracticeMode"
            @move="onGameMove"
            @restart="onGameRestart"
            @fx="onGameFx"
            @exit="returnToLobby(true)"
          />
        </div>

        <!-- Redesigned Classical Teahouse Dialogue Drawer (Voice Catchphrases & Danmaku Only) -->
        <div
          v-if="showChatDrawer"
          class="absolute right-0 top-0 bottom-0 w-84 sm:w-96 bg-gradient-to-b from-[#1C130D]/98 via-[#130C07]/98 to-[#0C0704]/98 backdrop-blur-2xl border-l border-amber-900/60 p-3.5 z-50 flex flex-col justify-between shadow-[0_0_60px_rgba(0,0,0,0.95)] animate-slide-left"
        >
          <div class="flex-1 flex flex-col overflow-hidden">
            <!-- Teahouse Drawer Header with Danmaku Toggle Switch -->
            <div class="flex items-center justify-between pb-3 mb-2.5 border-b border-amber-900/40 shrink-0">
              <div class="flex items-center gap-2">
                <span class="text-xl filter drop-shadow">🏮</span>
                <div>
                  <h3 class="font-bold text-sm text-[#F5EFE6] font-serif tracking-wider">茶楼台词 · 经典对白原声</h3>
                  <p class="text-[10px] text-amber-300/70 font-serif">真人发音 · 飞屏弹幕 · 牌桌交锋</p>
                </div>
              </div>
              <div class="flex items-center gap-2">
                <!-- Danmaku Global Toggle Button -->
                <button
                  type="button"
                  @click="danmakuEnabled = !danmakuEnabled"
                  class="px-2 py-0.5 rounded-full border text-[10px] font-medium transition-all flex items-center gap-1 cursor-pointer"
                  :class="danmakuEnabled ? 'bg-amber-500/25 text-amber-300 border-amber-400/60 shadow-[0_0_10px_rgba(245,158,11,0.3)]' : 'bg-stone-900/80 text-stone-400 border-stone-700/60'"
                  :title="danmakuEnabled ? '点击关闭全屏横向弹幕飞屏' : '点击开启全屏横向弹幕飞屏'"
                >
                  <span>{{ danmakuEnabled ? '🏮 弹幕: 开启' : '💤 弹幕: 关闭' }}</span>
                  <span
                    class="w-1.5 h-1.5 rounded-full"
                    :class="danmakuEnabled ? 'bg-emerald-400 animate-pulse' : 'bg-stone-500'"
                  ></span>
                </button>
                <button
                  type="button"
                  @click="showChatDrawer = false"
                  class="w-7 h-7 rounded-lg bg-white/10 hover:bg-white/20 flex items-center justify-center text-xs text-[#A89887] hover:text-white transition-colors cursor-pointer"
                >
                  ✕
                </button>
              </div>
            </div>

            <!-- Dialogue Navigation Tabs: Phrase Library vs Voiced History -->
            <div class="flex items-center gap-1.5 p-1 bg-[#0A0705] rounded-xl border border-amber-900/40 mb-3 shrink-0 text-xs">
              <button
                type="button"
                @click="activeDialogueTab = 'phrases'"
                :class="activeDialogueTab === 'phrases' ? 'bg-gradient-to-r from-amber-700 via-amber-600 to-amber-700 text-white font-bold shadow-[0_2px_8px_rgba(217,119,6,0.4)]' : 'text-stone-400 hover:text-stone-200'"
                class="flex-1 py-1.5 rounded-lg transition-all flex items-center justify-center gap-1 font-serif cursor-pointer"
              >
                <span>🎙️</span>
                <span>经典台词分类</span>
              </button>
              <button
                type="button"
                @click="activeDialogueTab = 'history'"
                :class="activeDialogueTab === 'history' ? 'bg-gradient-to-r from-amber-700 via-amber-600 to-amber-700 text-white font-bold shadow-[0_2px_8px_rgba(217,119,6,0.4)]' : 'text-stone-400 hover:text-stone-200'"
                class="flex-1 py-1.5 rounded-lg transition-all flex items-center justify-center gap-1 font-serif cursor-pointer"
              >
                <span>📜</span>
                <span>对白实录 ({{ recentVoicedHistory.length }})</span>
              </button>
            </div>

            <!-- Sub-view 1: Categorized Classic Tea House Dialogue Phrases -->
            <div v-if="activeDialogueTab === 'phrases'" class="flex-1 flex flex-col overflow-hidden">
              <!-- Category Filter Chips -->
              <div class="flex items-center gap-1.5 mb-2.5 shrink-0 overflow-x-auto pb-1 text-[11px] scrollbar-thin">
                <button
                  v-for="(cat, idx) in PHRASE_CATEGORIES"
                  :key="cat.name"
                  type="button"
                  @click="activePhraseCategory = idx"
                  :class="activePhraseCategory === idx ? 'bg-amber-600/30 text-amber-200 border-amber-500/80 shadow-[0_0_8px_rgba(245,158,11,0.25)] font-bold' : 'bg-[#18100A] text-stone-400 border-amber-900/30 hover:text-stone-200 hover:border-amber-800/50'"
                  class="px-2.5 py-1 rounded-lg border transition-all whitespace-nowrap font-serif flex items-center gap-1 cursor-pointer shrink-0"
                >
                  <span>{{ cat.icon }}</span>
                  <span>{{ cat.name }}</span>
                </button>
              </div>

              <!-- Phrases Cards List -->
              <div class="flex-1 overflow-y-auto space-y-2 pr-1 scrollbar-thin">
                <div
                  v-for="phrase in PHRASE_CATEGORIES[activePhraseCategory].list"
                  :key="phrase"
                  class="p-2.5 rounded-xl bg-gradient-to-r from-[#1E130B] to-[#160E08] hover:from-[#2A1B10] hover:to-[#20140C] border border-amber-900/40 hover:border-amber-500/50 text-left transition-all flex items-center justify-between group shadow-sm"
                >
                  <div class="flex-1 min-w-0 pr-2">
                    <div class="text-[10px] text-amber-400/80 font-serif mb-0.5 flex items-center gap-1">
                      <span class="w-1.5 h-1.5 rounded-full bg-amber-500/60"></span>
                      <span>{{ PHRASE_CATEGORIES[activePhraseCategory].tag }}</span>
                    </div>
                    <div class="text-xs text-[#F2ECE1] font-medium tracking-wide group-hover:text-amber-200 transition-colors">
                      “{{ phrase }}”
                    </div>
                  </div>
                  <!-- Local Audition vs Table Broadcast Buttons -->
                  <div class="flex items-center gap-1 shrink-0">
                    <button
                      type="button"
                      @click="previewPhraseVoice(phrase)"
                      class="px-2 py-1 rounded-lg bg-black/40 hover:bg-black/70 border border-stone-700/60 hover:border-amber-400/60 text-[10px] text-stone-300 hover:text-amber-300 transition-all active:scale-90 flex items-center gap-1 cursor-pointer"
                      title="试听发音（仅自己可听，不发房间）"
                    >
                      <span>🔊</span>
                      <span class="hidden sm:inline">试听</span>
                    </button>
                    <button
                      type="button"
                      @click="sendQuickPhrase(phrase)"
                      class="px-2.5 py-1 rounded-lg bg-gradient-to-r from-amber-600 to-amber-700 hover:from-amber-500 hover:to-amber-600 border border-amber-400/50 text-white text-[10px] font-bold shadow-xs transition-all active:scale-90 flex items-center gap-1 cursor-pointer"
                      title="播报台词并飞屏弹幕"
                    >
                      <span>📢</span>
                      <span>播报</span>
                    </button>
                  </div>
                </div>
              </div>
            </div>

            <!-- Sub-view 2: Voiced Dialogue History Log -->
            <div v-else-if="activeDialogueTab === 'history'" class="flex-1 flex flex-col overflow-hidden">
              <div v-if="recentVoicedHistory.length === 0" class="flex-1 flex flex-col items-center justify-center p-6 text-center text-stone-500">
                <span class="text-3xl mb-2 opacity-50">🍵</span>
                <p class="text-xs font-serif text-stone-400 mb-1">暂无牌桌对白实录</p>
                <p class="text-[10px] text-stone-500">在左侧台词库或下方发声，即可留下经典雅趣言录</p>
              </div>
              <div v-else class="flex-1 overflow-y-auto space-y-2 pr-1 scrollbar-thin">
                <div
                  v-for="item in recentVoicedHistory"
                  :key="item.id"
                  class="p-2.5 rounded-xl border text-xs leading-relaxed transition-all"
                  :class="item.isSelf ? 'bg-[#20140B]/90 border-amber-600/40 text-amber-100' : 'bg-[#140E0A]/90 border-stone-800 text-stone-200'"
                >
                  <div class="flex items-center justify-between text-[10px] mb-1">
                    <span class="font-bold flex items-center gap-1" :class="item.isSelf ? 'text-amber-300' : 'text-stone-300'">
                      <span>{{ item.isSelf ? '🏮 [我]' : '👤' }}</span>
                      <span>{{ item.sender }}</span>
                    </span>
                    <span class="text-stone-500 font-mono text-[9px]">{{ item.timestamp }}</span>
                  </div>
                  <div class="font-serif tracking-wide text-xs pl-2 border-l-2" :class="item.isSelf ? 'border-amber-500/80 text-amber-100' : 'border-stone-600 text-stone-300'">
                    “{{ item.text }}”
                  </div>
                  <div class="mt-2 flex items-center justify-end">
                    <button
                      type="button"
                      @click="previewPhraseVoice(item.text)"
                      class="px-2 py-0.5 rounded bg-black/40 hover:bg-black/60 border border-stone-700 text-[10px] text-amber-300/80 hover:text-amber-300 flex items-center gap-1 active:scale-95 transition-all cursor-pointer"
                    >
                      <span>▶</span>
                      <span>重播此句台词</span>
                    </button>
                  </div>
                </div>
              </div>
            </div>
          </div>

          <!-- Bottom Custom Voice Input & Danmaku Broadcast Form -->
          <form @submit.prevent="sendCustomVoicePhrase" class="pt-3 border-t border-amber-900/40 shrink-0 flex items-center gap-2">
            <input
              v-model="customVoiceInput"
              type="text"
              maxlength="30"
              placeholder="输入自拟台词，真人语音播报并飞发弹幕..."
              class="flex-1 px-3 py-2 text-xs rounded-xl bg-black/60 border border-amber-900/50 text-[#F5EFE6] placeholder-stone-500 focus:outline-none focus:border-amber-400 transition-colors"
            />
            <button
              type="submit"
              class="px-3 py-2 text-xs font-serif font-bold rounded-xl bg-gradient-to-r from-amber-600 to-amber-700 hover:from-amber-500 hover:to-amber-600 text-white border border-amber-400/50 transition-all whitespace-nowrap shadow-md active:scale-95 flex items-center gap-1 cursor-pointer"
            >
              <span>📢</span>
              <span>语音飞屏</span>
            </button>
          </form>
        </div>
      </div>
    </div>

    <!-- ======================================================== -->
    <!-- VIEW 3: MAHJONG SCENE SELECTION (点击麻将游戏板块才跳转到此界面) -->
    <!-- ======================================================== -->
    <MahjongSceneModal
      v-else-if="currentView === 'mahjong-scenes'"
      :initial-scene="activeMahjongScene"
      :scene-counts="sceneCounts"
      :scene-waiting-stats="sceneWaitingStats"
      @select="onSelectMahjongScene"
      @close="returnToLobby"
    />

    <!-- ======================================================== -->
    <!-- VIEW 4: SHISANSHUI SCENE SELECTION (点击十三张板块才跳转到此界面) -->
    <!-- ======================================================== -->
    <ShisanshuiSceneModal
      v-else-if="currentView === 'shisanshui-scenes'"
      :initial-scene="activeShisanshuiScene"
      :scene-counts="sceneCounts"
      :scene-waiting-stats="sceneWaitingStats"
      @select="onSelectShisanshuiScene"
      @close="returnToLobby"
    />

    <!-- ======================================================== -->
    <!-- VIEW 5: YANSAN SCENE SELECTION (点击经典烟三板块跳转到场景选择) -->
    <!-- ======================================================== -->
    <YansanSceneModal
      v-else-if="currentView === 'yansan-scenes'"
      :initial-scene="activeYansanScene"
      :scene-counts="sceneCounts"
      :scene-waiting-stats="sceneWaitingStats"
      @select="onSelectYansanScene"
      @close="returnToLobby"
    />

    <!-- ======================================================== -->
    <!-- VIEW 6: TEAHOUSE CHATROOM (茶馆社交与选场等待大堂)            -->
    <!-- ======================================================== -->
    <TeahouseChatroom
      v-else-if="currentView === 'chatroom'"
      :current-user="userProfile"
      :ws="wsRef"
      :ws-connected="wsConnected"
      :active-game-type="activeGameType"
      :active-scene-mode="activeSceneMode"
      :active-scene-name="currentSceneDisplayName"
      :scene-counts="sceneCounts"
      :online-players="onlineTeahousePlayers"
      :waiting-players="currentWaitingRoomPlayers"
      :waiting-room-id="activeRoomId"
      :scene-waiting-stats="sceneWaitingStats"
      @leave="returnToLobby"
      @change-scene="onChangeSceneFromChatroom"
      @select-scene="onSelectSceneFromChatroom"
      @start-game="onFullSeatGameStart"
    />

    <!-- Modals -->
    <!-- 1. 注册登录弹窗 (始终竖屏显示，适配手机竖屏输入法键盘) -->
    <AuthModal
      v-if="showAuthModal"
      :profile="userProfile"
      :is-rotated-90="false"
      @close="showAuthModal = false"
      @update:profile="onUpdateProfile"
      @open-termux="showTermuxModal = true"
    />

    <!-- 2. 积分管理钱庄弹窗 (旋转90度横屏全屏展示 + 屏幕数字键盘) -->
    <PointsManageModal
      v-if="showPointsModal"
      :profile="userProfile"
      :is-rotated-90="isRotated90"
      @close="showPointsModal = false"
      @update:profile="onUpdateProfile"
    />

    <!-- 5. Android Termux 部署指南与性能监控弹窗 -->
    <TermuxDeploySection
      v-if="showTermuxModal"
      :ws-connected="wsConnected"
      :ws-rtt="wsRtt"
      :packet-logs="packetLogs"
      :is-modal="true"
      @close="showTermuxModal = false"
    />

    <!-- 6b. 服务器网络与节点配置弹窗 (仅管理员可访问，防止普通玩家误触乱改配置) -->
    <ServerConfigModal
      v-if="showServerConfigModal && userProfile.isAdmin"
      :is-admin="Boolean(userProfile.isAdmin)"
      @close="showServerConfigModal = false"
      @server-updated="handleServerUpdated"
    />

    <!-- 8. 积分不足入座提示弹窗 (可选择进入单机试玩或前往钱庄) -->
    <InsufficientCoinsModal
      v-if="showInsufficientModal"
      :current-coins="insufficientModalData.currentCoins"
      :required-coins="insufficientModalData.requiredCoins"
      :scene-name="insufficientModalData.sceneName"
      @close="showInsufficientModal = false"
      @enter-practice="handleEnterPracticeFromModal"
      @open-points="handleOpenPointsFromModal"
    />

    <!-- 10. 大厅全游戏玩法规则与输赢计分规则模态框 -->
    <GameRulesModal
      :show="showGameRulesModal"
      :active-tab="activeRulesTab"
      :is-rotated="isRulesModalRotated"
      @close="showGameRulesModal = false"
    />

    <!-- 9. 离线单机免服试玩选择模态框 (完全无需联网，三大棋牌即开即玩) -->
    <Teleport to="body">
      <div
        v-if="showOfflineSoloModal"
        @click.self="showOfflineSoloModal = false"
        class="fixed inset-0 z-[115] bg-black/65 backdrop-blur-md flex items-center justify-center p-3 sm:p-5 select-none"
      >
        <div
          class="w-[94vw] max-w-lg rounded-3xl bg-[#EFE5D3] border-2 border-amber-600/50 p-5 shadow-2xl flex flex-col text-[#3C2C1E] transform"
          :class="isRotated90 ? 'rotate-90 sm:rotate-0' : ''"
        >
          <!-- Header (右上角无X按钮) -->
          <div class="flex items-center pb-3 border-b border-[#D8C7B0] mb-3 shrink-0">
            <div class="flex items-center gap-2">
              <span class="text-2xl p-1.5 rounded-xl bg-amber-600/20 text-amber-900 border border-amber-600/40">🎮</span>
              <div>
                <h3 class="text-base sm:text-lg font-bold text-[#3C2C1E] font-serif-title flex items-center gap-1.5">
                  <span>纯单机离线免服试玩</span>
                  <span class="text-[10px] px-2 py-0.5 rounded-full bg-emerald-100 text-emerald-800 font-mono font-bold">
                    0流量·免登录
                  </span>
                </h3>
                <p class="text-[11px] text-[#6B5744] mt-0.5">
                  内置高级规则AI算法，无网络断线或无服务器时随时畅玩
                </p>
              </div>
            </div>
          </div>

          <!-- Body -->
          <div class="space-y-3 py-1">
            <!-- 烟三卡片 -->
            <button
              type="button"
              @click="startOfflineSoloGame('yansan', 'yansan-5-10')"
              class="w-full p-3 rounded-2xl bg-[#FFFDF8] hover:bg-[#FAF4E8] border border-[#D8C7B0] hover:border-amber-600 flex items-center justify-between transition-all group shadow-xs active:scale-[0.99] text-left cursor-pointer"
            >
              <div class="flex items-center gap-3">
                <span class="text-2xl">🎴</span>
                <div>
                  <div class="font-bold text-sm text-[#3C2C1E] group-hover:text-amber-900 flex items-center gap-1.5">
                    <span>经典烟三单机试玩</span>
                    <span class="text-[10px] px-1.5 py-0.2 rounded bg-amber-100 text-amber-800 font-mono">方块4首出</span>
                  </div>
                  <div class="text-[11px] text-[#6B5744] mt-0.5">3位智能推算AI陪练，体验绝大连出与强攻决断</div>
                </div>
              </div>
              <span class="text-xs font-bold text-[#5C4533] group-hover:translate-x-0.5 transition-transform">即刻开局 ➔</span>
            </button>

            <!-- 十三水卡片 -->
            <button
              type="button"
              @click="startOfflineSoloGame('shisanshui', 'four-realtime')"
              class="w-full p-3 rounded-2xl bg-[#FFFDF8] hover:bg-[#FAF4E8] border border-[#D8C7B0] hover:border-amber-600 flex items-center justify-between transition-all group shadow-xs active:scale-[0.99] text-left cursor-pointer"
            >
              <div class="flex items-center gap-3">
                <span class="text-2xl">🃏</span>
                <div>
                  <div class="font-bold text-sm text-[#3C2C1E] group-hover:text-amber-900 flex items-center gap-1.5">
                    <span>水镜十三水单机试玩</span>
                    <span class="text-[10px] px-1.5 py-0.2 rounded bg-blue-100 text-blue-800 font-mono">一键理牌</span>
                  </div>
                  <div class="text-[11px] text-[#6B5744] mt-0.5">头中尾三道摆放，支持特殊牌型通关免比与打枪动效</div>
                </div>
              </div>
              <span class="text-xs font-bold text-[#5C4533] group-hover:translate-x-0.5 transition-transform">即刻开局 ➔</span>
            </button>

            <!-- 麻将卡片 -->
            <button
              type="button"
              @click="startOfflineSoloGame('mahjong', 'standard-6')"
              class="w-full p-3 rounded-2xl bg-[#FFFDF8] hover:bg-[#FAF4E8] border border-[#D8C7B0] hover:border-amber-600 flex items-center justify-between transition-all group shadow-xs active:scale-[0.99] text-left cursor-pointer"
            >
              <div class="flex items-center gap-3">
                <span class="text-2xl">🀄</span>
                <div>
                  <div class="font-bold text-sm text-[#3C2C1E] group-hover:text-amber-900 flex items-center gap-1.5">
                    <span>经典国标麻将单机试玩</span>
                    <span class="text-[10px] px-1.5 py-0.2 rounded bg-emerald-100 text-emerald-800 font-mono">掷骰定庄</span>
                  </div>
                  <div class="text-[11px] text-[#6B5744] mt-0.5">万条筒字四巡理牌，碰杠听胡自摸全真模拟</div>
                </div>
              </div>
              <span class="text-xs font-bold text-[#5C4533] group-hover:translate-x-0.5 transition-transform">即刻开局 ➔</span>
            </button>
          </div>

          <!-- Footer -->
          <div class="pt-3 mt-1 border-t border-[#D8C7B0] flex items-center justify-between">
            <span class="text-[10px] text-[#6B5744]">单机模式胜负筹码仅供模拟练习，不扣真实账户积分</span>
            <button
              type="button"
              @click="showOfflineSoloModal = false"
              class="px-3.5 py-1.5 rounded-xl bg-[#5C4533] hover:bg-[#433022] text-[#FAF4E8] text-xs font-bold shadow-xs active:scale-95 cursor-pointer"
            >
              关闭
            </button>
          </div>
        </div>
      </div>
    </Teleport>

    <!-- 私密房间口令验证弹窗 -->
    <Teleport to="body">
      <div
        v-if="pendingPasscodeRoom"
        class="fixed inset-0 z-[110] bg-black/65 backdrop-blur-md flex items-center justify-center p-3 select-none"
        @click.self="pendingPasscodeRoom = null"
      >
        <div class="w-full max-w-sm rounded-2xl bg-[#EFE5D3] border border-[#D8C7B0] p-4 shadow-2xl text-[#3C2C1E] space-y-3">
          <div class="flex items-center justify-between border-b border-[#D8C7B0] pb-2">
            <h3 class="text-sm font-bold font-serif-title flex items-center gap-1.5">
              <span>🔐</span>
              <span>进入私密包厢 · {{ pendingPasscodeRoom.title || '雅座' }}</span>
            </h3>
            <button
              type="button"
              @click="pendingPasscodeRoom = null"
              class="w-6 h-6 rounded-full bg-[#FAF4E8] border border-[#D8C7B0] text-xs cursor-pointer"
            >
              ✕
            </button>
          </div>
          <input
            v-model="joinPasscodeInput"
            type="password"
            maxlength="12"
            placeholder="请输入房间口令..."
            @keydown.enter="confirmJoinPasscodeRoom"
            class="w-full px-3 py-2 text-xs rounded-xl bg-[#FFFDF8] border border-[#D8C7B0] text-[#3C2C1E] font-mono focus:outline-none focus:border-[#5C4533]"
          />
          <div v-if="joinPasscodeError" class="text-[11px] text-red-700 font-medium">
            ⚠️ {{ joinPasscodeError }}
          </div>
          <div class="flex justify-end gap-2">
            <button
              type="button"
              @click="pendingPasscodeRoom = null"
              class="px-3.5 py-1.5 text-xs rounded-xl bg-[#FAF4E8] border border-[#D8C7B0] text-[#3C2C1E] cursor-pointer"
            >
              取消
            </button>
            <button
              type="button"
              @click="confirmJoinPasscodeRoom"
              class="px-4 py-1.5 text-xs font-bold rounded-xl bg-gradient-to-r from-[#5C4533] to-[#433022] text-[#FAF4E8] border border-[#7D6049] cursor-pointer"
            >
              核验入座
            </button>
          </div>
        </div>
      </div>
    </Teleport>

  </div>
</template>

<script setup lang="ts">
import { ref, reactive, computed, onMounted, onBeforeUnmount, shallowRef } from 'vue';
import AuthModal from './components/AuthModal.vue';
import PointsManageModal from './components/PointsManageModal.vue';
import TermuxDeploySection from './components/TermuxDeploySection.vue';
import Game3DEffects from './components/effects/Game3DEffects.vue';
import InsufficientCoinsModal from './components/InsufficientCoinsModal.vue';
import ServerConfigModal from './components/ServerConfigModal.vue';
import { getRemoteServerUrl, getWebSocketUrl, isNativeApkEnvironment, resolveApiUrl, setAuthToken } from './utils/networkConfig';

// 3 Canvas Games
import YansanCanvas from './components/canvas/YansanCanvas.vue';
import ShisanshuiCanvas from './components/canvas/ShisanshuiCanvas.vue';
import MahjongCanvas from './components/canvas/MahjongCanvas.vue';
import MahjongSceneModal, { MahjongSceneMode } from './components/MahjongSceneModal.vue';
import ShisanshuiSceneModal, { ShisanshuiSceneMode } from './components/ShisanshuiSceneModal.vue';
import YansanSceneModal, { YansanSceneMode } from './components/YansanSceneModal.vue';
import TeahouseChatroom, { type ScenePlayer } from './components/TeahouseChatroom.vue';
import GameRulesModal from './components/GameRulesModal.vue';
import {
  QUICK_PHRASES,
  PHRASE_CATEGORIES,
  type VoicedHistoryItem,
} from './data/teahousePhrases';

import { soundFX } from './utils/sound';
import { haptics } from './utils/haptics';
import { uploadVoiceBlob, resolveVoicePlayUrl } from './utils/voiceUpload';
import { TableTheme, getGameTheme } from './utils/theme';
import {
  loadLocalProfile,
  saveLocalProfile,
  recordPointsTx,
  syncWithServer,
  clearLocalAuthData,
  resetToDefaultGuestProfile,
  UserProfile,
} from './utils/storage';
import {
  type GameType,
  type GameModuleInfo,
  GAME_MODULES,
  GAME_SVG_IMAGES,
  getSceneRequiredCoins,
  getYansanSceneTag,
  getShisanshuiSceneTag,
  getMahjongSceneTag,
  calculateGameSettlement,
} from './games/index.ts';

export type { GameType, GameModuleInfo };

const currentSvgIndex = ref(0);
let svgTimer: number | null = null;
let presenceInterval: any = null;

const sceneWaitingStats = ref<Record<string, any>>({});
const hasServerSceneStats = ref(false);

function pruneSelfFromSceneStats(mode?: string) {
  if (!mode || mode.includes('booking')) return;
  const statsMap = { ...(sceneWaitingStats.value || {}) };
  const st = statsMap[mode];
  if (!st) return;
  const myId = userProfile.id || '';
  const assignedId = myAssignedPlayerId.value || '';
  const myName = userProfile.name || '';
  const existingPlayers: any[] = Array.isArray(st.waitingPlayers) ? st.waitingPlayers : [];
  const filteredPlayers = existingPlayers.filter((p: any) => {
    if (!p) return false;
    if (myId && (p.id === myId || p.originalId === myId || p.userId === myId)) return false;
    if (assignedId && (p.id === assignedId || p.originalId === assignedId)) return false;
    if (myName && p.name === myName) return false;
    return true;
  });
  const prevTotal = typeof st.totalInScene === 'number' ? st.totalInScene : existingPlayers.length;
  const removedCount = existingPlayers.length > filteredPlayers.length
    ? existingPlayers.length - filteredPlayers.length
    : 1;
  const nextTotal = Math.max(0, prevTotal - removedCount);
  if (nextTotal <= 0) {
    delete statsMap[mode];
  } else {
    statsMap[mode] = {
      ...st,
      totalInScene: nextTotal,
      waitingCount: typeof st.waitingCount === 'number' ? Math.max(0, st.waitingCount - removedCount) : filteredPlayers.length,
      waitingPlayers: filteredPlayers,
    };
  }
  sceneWaitingStats.value = statsMap;
}

function updateRealPresence(data: { yansan?: number; shisanshui?: number; mahjong?: number; sceneWaitingStats?: Record<string, any> }) {
  if (!data) return;
  const yansanMod = GAME_MODULES.find(g => g.id === 'yansan');
  const shisanshuiMod = GAME_MODULES.find(g => g.id === 'shisanshui');
  const mahjongMod = GAME_MODULES.find(g => g.id === 'mahjong');
  if (yansanMod && typeof data.yansan === 'number') yansanMod.onlinePlayers = Math.max(0, data.yansan);
  if (shisanshuiMod && typeof data.shisanshui === 'number') shisanshuiMod.onlinePlayers = Math.max(0, data.shisanshui);
  if (mahjongMod && typeof data.mahjong === 'number') mahjongMod.onlinePlayers = Math.max(0, data.mahjong);
  if (data.sceneWaitingStats && typeof data.sceneWaitingStats === 'object') {
    hasServerSceneStats.value = true;
    sceneWaitingStats.value = data.sceneWaitingStats;
  } else if (typeof data.yansan === 'number' || typeof data.shisanshui === 'number' || typeof data.mahjong === 'number') {
    hasServerSceneStats.value = true;
    sceneWaitingStats.value = {};
  }
}

async function fetchRealPresence() {
  try {
    const base = getApiBaseUrl();
    const res = await fetch(`${base}/api/presence`);
    const data = await res.json();
    if (data && data.success) {
      updateRealPresence(data);
    }
  } catch {}
}

onMounted(() => {
  svgTimer = window.setInterval(() => {
    if (currentView.value === 'arena') return;
    currentSvgIndex.value = (currentSvgIndex.value + 1) % 100;
  }, 2200);

  // Immediately query real connected player presence and teahouse players roster
  fetchRealPresence();
  fetchTeahousePlayers();

  // Periodically refresh presence only when WebSocket is disconnected (WS pushes real-time updates)
  presenceInterval = window.setInterval(() => {
    if (wsConnected.value) return;
    if (typeof document !== 'undefined' && document.hidden) return;
    if (currentView.value !== 'arena') {
      fetchRealPresence();
    }
    if (currentView.value === 'lobby' || currentView.value === 'chatroom') {
      fetchTeahousePlayers();
    }
  }, 5000);
});

onBeforeUnmount(() => {
  if (svgTimer) clearInterval(svgTimer);
  if (presenceInterval) clearInterval(presenceInterval);
  if (recordingInterval) clearInterval(recordingInterval);
  if (voiceStream) {
    try {
      voiceStream.getTracks().forEach((track: any) => track.stop());
    } catch {}
  }
  if (activePlayingAudio) {
    try {
      activePlayingAudio.pause();
      activePlayingAudio = null;
    } catch {}
  }
});

const getGameSvg = (id: GameType) => {
  const imgs = GAME_SVG_IMAGES[id] || [];
  if (imgs.length === 0) return '';
  return imgs[currentSvgIndex.value % imgs.length];
};



const activeDialogueTab = ref<'phrases' | 'history'>('phrases');
const activePhraseCategory = ref(0);
const customVoiceInput = ref('');
const recentVoicedHistory = reactive<VoicedHistoryItem[]>([]);

// Reactive states
const currentView = ref<'lobby' | 'arena' | 'mahjong-scenes' | 'shisanshui-scenes' | 'yansan-scenes' | 'chatroom'>('lobby');
const hasSelectedScene = ref(false);
const activeGameType = ref<GameType | ''>('');
const activeRoomId = ref('');
const activeMahjongScene = ref<MahjongSceneMode>('hongzhong-6');
const activeShisanshuiScene = ref<ShisanshuiSceneMode>('four-realtime');
const activeYansanScene = ref<YansanSceneMode>('yansan-5-10');
const activeSceneMode = ref<string>('');
const currentWaitingRoomPlayers = ref<ScenePlayer[]>([]);
const isPracticeMode = ref(false);
const currentRoomDeal = ref<any>(null);
const lastSceneReconnectSnapshot = ref<any>(null);
const myAssignedPlayerId = ref<string>('');
const myAssignedSeat = ref<number | null>(null);

const currentUserForTable = computed(() => {
  return {
    ...userProfile,
    id: myAssignedPlayerId.value || userProfile.id,
    seat: myAssignedSeat.value !== null ? myAssignedSeat.value : (userProfile as any).seat,
  };
});

const sceneCounts = computed<Record<string, number>>(() => {
  const counts: Record<string, number> = {
    'yansan-5-10': 0,
    'yansan-10-20': 0,
    'yansan-20-40': 0,
    'four-realtime': 0,
    'four-booking': 0,
    'eight-realtime': 0,
    'eight-booking': 0,
    'hongzhong-6': 0,
    'hongzhong-10': 0,
    'standard-6': 0,
    'standard-10': 0,
  };

  const statsMap = sceneWaitingStats.value || {};
  const hasStats = hasServerSceneStats.value || Object.keys(statsMap).length > 0;
  for (const [mode, st] of Object.entries(statsMap)) {
    if (st && typeof st.totalInScene === 'number') {
      counts[mode] = Math.max(0, st.totalInScene);
    }
  }

  if (!hasStats) {
    const list = onlineTeahousePlayers.value || [];
    for (const p of list) {
      if (p && p.sceneMode && p.sceneMode !== 'hall' && p.sceneMode !== 'lobby' && p.sceneMode !== 'none' && p.sceneMode !== '') {
        counts[p.sceneMode] = (counts[p.sceneMode] || 0) + 1;
      }
    }
  }

  return counts;
});

const serverRegisteredPlayers = ref<any[]>([]);

async function fetchTeahousePlayers() {
  try {
    const base = getApiBaseUrl();
    const res = await fetch(`${base}/api/teahouse/players`);
    const data = await res.json();
    if (data && data.success && Array.isArray(data.players)) {
      serverRegisteredPlayers.value = data.players;
    }
  } catch {}
}

const onlineTeahousePlayers = computed(() => {
  const list: any[] = [];
  const myId = userProfile.id || 'P-me';
  const myPhone = userProfile.phone ? String(userProfile.phone).replace(/\D/g, '') : '';

  // 1. 本机真实玩家始终置顶，明确标注为“您”
  list.push({
    id: myId,
    name: userProfile.name || '玩家',
    avatar: userProfile.avatar || '👑',
    coins: typeof userProfile.coins === 'number' ? userProfile.coins : 2000,
    rating: userProfile.rating || 1800,
    level: userProfile.level || 1,
    phone: userProfile.phone,
    isAdmin: !!userProfile.isAdmin,
    isOnline: true,
    isSelf: true,
    gameType: activeGameType.value,
    sceneMode: activeSceneMode.value,
  });

  // 2. 加载全服服务端真正处于【在线状态】的已注册茶客 (仅保留 sp.isOnline === true)
  for (const sp of serverRegisteredPlayers.value) {
    if (!sp || sp.id === myId) continue;
    if (!sp.isOnline) continue; // 关键核心：仅包含当前真正在线连线的茶客，排除离线授权注册记录！
    const spPhone = sp.phone ? String(sp.phone).replace(/\D/g, '') : '';
    if (myPhone && spPhone && (spPhone === myPhone || myPhone.endsWith(spPhone) || spPhone.endsWith(myPhone))) {
      continue;
    }
    if (!list.some(item => item.id === sp.id)) {
      list.push({
        id: sp.id,
        name: sp.name,
        avatar: sp.avatar || '👑',
        coins: typeof sp.coins === 'number' ? sp.coins : 0,
        rating: sp.rating || 1800,
        level: sp.level || 1,
        phone: sp.phone,
        isAdmin: !!sp.isAdmin,
        isOnline: true,
        gameType: sp.gameType || 'lobby',
        sceneMode: sp.sceneMode || 'hall',
        lastSeen: sp.lastSeen,
      });
    }
  }

  // 3. 同步当前匹配等候室同席真人玩家（若有入座，更新席位与在线状态；严禁人机计入）
  for (const p of currentWaitingRoomPlayers.value) {
    if (!p.isSimulated && !(p as any).isAi && !(p as any).isBot && p.id !== myId) {
      const match = list.find(item => item.id === p.id || item.name === p.name);
      if (match) {
        match.isOnline = true;
        match.gameType = activeGameType.value;
        match.sceneMode = activeSceneMode.value;
        if (typeof p.coins === 'number') match.coins = p.coins;
      } else {
        list.push({
          id: p.id,
          name: p.name,
          avatar: p.avatar || '👑',
          coins: typeof p.coins === 'number' ? p.coins : 2000,
          rating: p.rating || 1800,
          level: 1,
          isOnline: true,
          gameType: activeGameType.value,
          sceneMode: activeSceneMode.value,
        });
      }
    }
  }

  return list;
});

const activeMahjongSceneTag = computed(() => {
  return getMahjongSceneTag(activeMahjongScene.value);
});

const activeShisanshuiSceneTag = computed(() => {
  return getShisanshuiSceneTag(activeShisanshuiScene.value);
});

const currentSceneDisplayName = computed(() => {
  if (isPracticeMode.value) {
    if (activeGameType.value === 'shisanshui') {
      return (activeSceneMode.value?.startsWith('eight') || activeShisanshuiScene.value?.startsWith('eight'))
        ? '水镜十三张 · 八人人机模拟场'
        : '水镜十三张 · 人机对战模拟场';
    }
    if (activeGameType.value === 'yansan') return '经典烟三 · 人机对战模拟场';
    if (activeGameType.value === 'mahjong') return '经典国标麻将 · 人机对战模拟场';
    return '单机试玩模拟场';
  }
  if (!activeGameType.value && !activeSceneMode.value) {
    return '未加入任何游戏';
  }
  if (activeGameType.value === 'shisanshui') {
    switch (activeShisanshuiScene.value || activeSceneMode.value) {
      case 'four-realtime':
        return '四人实时场';
      case 'four-booking':
        return '四人预约场';
      case 'eight-realtime':
        return '八人实时场';
      case 'eight-booking':
        return '八人预约场';
      case 'shisanshui-10-20':
        return '进阶水镜 · 10/20分场';
      case 'shisanshui-20-40':
        return '至尊水镜 · 20/40分场';
      default:
        return '四人实时场';
    }
  }
  if (activeGameType.value === 'mahjong') {
    switch (activeMahjongScene.value || activeSceneMode.value) {
      case 'hongzhong-6':
        return '红中6码场';
      case 'hongzhong-10':
        return '红中10码场';
      case 'standard-10':
        return '经典国标10番场';
      case 'standard-6':
        return '经典国标6番场';
      case 'mahjong-10-20':
        return '雀神阁 · 10/20分场';
      case 'mahjong-20-40':
        return '天和居 · 20/40分场';
      default:
        return '红中麻将';
    }
  }
  if (activeGameType.value === 'yansan') {
    const mode = activeYansanScene.value || activeSceneMode.value;
    if (mode === 'yansan-20-40') return '经典烟三 · 20--40分场';
    if (mode === 'yansan-10-20') return '经典烟三 · 10--20分场';
    return '经典烟三 · 5--10分场';
  }
  return '未加入任何游戏';
});

// Danmaku and Teahouse Dialogue State
const danmakuEnabled = ref(false);
const danmakuItems = reactive<{ id: string; sender: string; avatar: string; text: string; prop?: string; color: string; top: number; duration: number }[]>([]);

// Category tabs for compact lobby
const activeCategoryTab = ref<'all' | 'racing' | 'strategy'>('all');
const filteredGameModules = computed(() => {
  if (activeCategoryTab.value === 'racing') {
    return GAME_MODULES.filter((g) => g.id === 'yansan');
  }
  if (activeCategoryTab.value === 'strategy') {
    return GAME_MODULES.filter((g) => g.id === 'shisanshui' || g.id === 'mahjong');
  }
  return GAME_MODULES;
});

// Rotated 90 degrees landscape mode (default true: 全界面旋转90度横屏模式，包括大厅)
const isRotated90 = ref(true);
const showChatDrawer = ref(false);

const showAuthModal = ref(false);
const showPointsModal = ref(false);
const showMahjongSceneModal = ref(false);
const showTermuxModal = ref(false);
const showServerConfigModal = ref(false);
const showGameRulesModal = ref(false);
const isRulesModalRotated = ref(true); // 规则弹窗默认旋转90度横屏全屏展示
const activeRulesTab = ref<'shisanshui' | 'yansan' | 'mahjong'>('shisanshui');

function openGameRules(gameId: string) {
  if (gameId === 'yansan' || gameId === 'shisanshui' || gameId === 'mahjong') {
    activeRulesTab.value = gameId;
  }
  isRulesModalRotated.value = true;
  showGameRulesModal.value = true;
  if (typeof soundFX.playTap === 'function') soundFX.playTap();
}

const isDownloadingApk = ref(false);
const downloadProgressText = ref('准备下载...');
const downloadTimestamp = ref(Date.now());

const directApkDownloadUrl = computed(() => {
  return resolveApiUrl(`/api/download/apk?variant=release&t=${downloadTimestamp.value}`);
});

async function handleDirectDownloadApk(event?: MouseEvent) {
  soundFX.playCardPlace();

  // 立即阻止 <a> 默认同步跳转，避免与下方 Fetch+Blob 流式下载并发触发两次下载
  if (event) event.preventDefault();

  // 如果已经在下载中，防止重复触发
  if (isDownloadingApk.value) {
    return;
  }

  // 检测是否处于微信内置浏览器环境（微信会拦截所有 APK 下载）
  if (typeof navigator !== 'undefined' && /MicroMessenger/i.test(navigator.userAgent)) {
    triggerSpeechBubble('⚠️ 微信内置浏览器会拦截 APK 安装包下载，请在右上角选择【在浏览器中打开】即可直接极速下载！');
    return;
  }

  isDownloadingApk.value = true;
  downloadProgressText.value = '准备下载...';

  // 1. 优先采用 Fetch + Blob 方案流式抓取并实时显示下载进度
  // 这种方式在电脑端、手机端、WebView、Iframe 内均 100% 成功，完全免疫 Iframe 弹窗拦截与 302 跨域问题
  try {
    const downloadUrl = resolveApiUrl(`/api/download/apk?variant=release&t=${Date.now()}`);
    const response = await fetch(downloadUrl, {
      method: 'GET',
      headers: { 'Accept': 'application/vnd.android.package-archive' },
    });

    if (response.ok) {
      const contentLength = response.headers.get('content-length');
      const total = contentLength ? parseInt(contentLength, 10) : 6394293;
      let loaded = 0;

      const reader = response.body?.getReader();
      if (reader) {
        const chunks: BlobPart[] = [];
        while (true) {
          const { done, value } = await reader.read();
          if (done) break;
          if (value) {
            chunks.push(new Uint8Array(value));
            loaded += value.length;
            if (total > 0) {
              const pct = Math.min(99, Math.round((loaded / total) * 100));
              downloadProgressText.value = `${pct}%`;
            }
          }
        }

        const blob = new Blob(chunks, { type: 'application/vnd.android.package-archive' });
        const blobUrl = URL.createObjectURL(blob);

        const a = document.createElement('a');
        a.style.display = 'none';
        a.href = blobUrl;
        a.download = 'chess-game-release.apk';
        document.body.appendChild(a);
        a.click();

        downloadProgressText.value = '下载完成';
        setTimeout(() => {
          document.body.removeChild(a);
          URL.revokeObjectURL(blobUrl);
          isDownloadingApk.value = false;
          downloadProgressText.value = '准备下载...';
        }, 2000);
        return;
      }
    }
  } catch (e) {
    console.warn('[APK Direct Download] Fetch 抓取降级，使用原生页面下载通道:', e);
  }

  // 2. 降级方案：隐藏 iframe 或同源直链下载 (不使用 target="_blank"，避免被弹窗拦截器或 Iframe 沙箱杀死)
  downloadProgressText.value = '下载中...';
  try {
    let iframe = document.getElementById('apk-download-hidden-frame') as HTMLIFrameElement;
    if (!iframe) {
      iframe = document.createElement('iframe');
      iframe.id = 'apk-download-hidden-frame';
      iframe.style.display = 'none';
      document.body.appendChild(iframe);
    }
    iframe.src = resolveApiUrl(`/api/download/apk?variant=release&t=${Date.now()}`);
  } catch {
    window.location.href = resolveApiUrl(`/api/download/apk?variant=release&t=${Date.now()}`);
  }

  setTimeout(() => {
    isDownloadingApk.value = false;
    downloadProgressText.value = '准备下载...';
  }, 4000);
}

function handleServerUpdated(_newUrl: string) {
  connectWs();
  if (userProfile.isLoggedIn) {
    syncWithServer(userProfile, []);
  }
}
const showInsufficientModal = ref(false);
const insufficientModalData = reactive({
  gameType: 'mahjong' as GameType,
  sceneMode: 'hongzhong-6',
  sceneName: '红中麻将 · 六码',
  requiredCoins: 100,
  currentCoins: 0,
});
const fxRef = ref<any>(null);
const show3DFxPanel = ref(false);

const FX_SHOWCASE_LIST = [
  { id: 'qianggong', name: '烟三强攻独霸', icon: '🔥', desc: '红莲烈焰独战全场 · 胜负翻倍' },
  { id: 'bomb', name: '轰天炸弹震屏', icon: '💣', desc: '全屏强震冲击波与炸药星火' },
  { id: 'unbeatable', name: '全场绝大连出', icon: '👑', desc: '至尊黑桃三与绝大牌型连击' },
  { id: 'dragon', name: '青龙连环顺子', icon: '🐲', desc: '金光龙影斩光波破竹而过' },
  { id: 'stamp_red', name: '朱砂天胡神印', icon: '🀄', desc: '金石下坠震屏朱砂大印' },
  { id: 'stamp_green', name: '翡翠雀王暗杠', icon: '🀄', desc: '绿玉回弹碎屑冲击印章' },
  { id: 'dice', name: '3D 物理翻滚骰子', icon: '🎲', desc: '立体双骰抛掷物理弹跳' },
  { id: 'gunshot', name: '绝杀精准打枪', icon: '🔫', desc: '十三水瞄准锁定弹道碎屏' },
  { id: 'coins', name: '金币金元宝暴雨', icon: '🪙', desc: '重力回弹闪耀金币瀑布' },
];

function triggerShowcaseFx(id: string) {
  if (!fxRef.value) return;
  if (id === 'qianggong') {
    fxRef.value.triggerBomb('烟三强攻', '独战全场 · 胜负加倍');
    soundFX.speakAction('qianggong');
  } else if (id === 'bomb') {
    fxRef.value.triggerBomb('轰天炸弹', '牌局激斗 · 筹码翻倍');
  } else if (id === 'unbeatable') {
    fxRef.value.triggerDragon('全场绝大', '无人可压 · 绝大连出');
    soundFX.speakAction('unbeatable');
  } else if (id === 'dragon') {
    fxRef.value.triggerDragon('势如破竹', '连环顺子 · 一气呵成');
  } else if (id === 'stamp_red') {
    fxRef.value.triggerStamp('胡', '自摸和牌大捷', 'red');
  } else if (id === 'stamp_green') {
    fxRef.value.triggerStamp('杠', '暗杠开花 · 补牌入座', 'green');
  } else if (id === 'dice') {
    fxRef.value.triggerDice(Math.floor(1 + Math.random() * 6), Math.floor(1 + Math.random() * 6));
  } else if (id === 'gunshot') {
    fxRef.value.triggerGunshot(50, 45, '💥 绝杀打枪 +6水');
  } else if (id === 'coins') {
    fxRef.value.triggerCoins(50);
  } else if (id === 'grandslam') {
    fxRef.value.triggerGrandSlam();
  }
}

function onGameFx(type: string, payload?: any) {
  if (!fxRef.value) return;
  if (type === 'qianggong') {
    fxRef.value.triggerBomb('烟三强攻', '独战全场 · 胜负加倍');
    soundFX.speakAction('qianggong');
  } else if (type === 'bomb') {
    fxRef.value.triggerBomb('轰天炸弹', '牌局激斗 · 筹码加倍');
  } else if (type === 'unbeatable' || type === 'dragon') {
    fxRef.value.triggerDragon('势如破竹', '全场绝大 · 连出新牌');
  } else if (type === 'straight') {
    fxRef.value.triggerDragon('势如破竹', '连环顺子 · 一气呵成');
  } else if (type === 'dice') {
    fxRef.value.triggerDice(Math.floor(1 + Math.random() * 6), Math.floor(1 + Math.random() * 6));
  } else if (type === 'peng') {
    fxRef.value.triggerStamp('碰', '雀圣亮刻', 'green');
  } else if (type === 'gang') {
    fxRef.value.triggerStamp('杠', '暗杠开花', 'green');
  } else if (type === 'hu') {
    fxRef.value.triggerStamp('胡', '国标自摸和牌', 'red');
  } else if (type === 'gunshot') {
    fxRef.value.triggerGunshot(50, 40, '💥 绝杀打枪 +3水');
  } else if (type === 'grandslam') {
    fxRef.value.triggerGrandSlam();
  } else if (type === 'win') {
    // 移除撒金币动画
  }
}

const userProfile = reactive<UserProfile>(loadLocalProfile());
if (!userProfile.avatar || userProfile.avatar === '🀄') {
  userProfile.avatar = '👑';
}
const currentTheme = ref<TableTheme>(getGameTheme('yansan'));
const soundOn = ref(soundFX.enabled);

const rooms = ref<any[]>([]);
const chatInput = ref('');
const floatingProps = reactive<{ id: string; sender: string; icon: string; x: number; y: number }[]>([]);
const activeSpeechBubble = ref('');
let speechTimer: any = null;

// Real-Time Table Voice Recording & Broadcast State (20s limit / auto-broadcast to all players)
const isRecordingVoice = ref(false);
const recordingSeconds = ref(0);
const activePlayingVoice = ref<{ sender: string; duration: number } | null>(null);
const micErrorTip = ref('');
let micErrorTimer: any = null;
let voiceRecorder: any = null;
let voiceStream: any = null;
let recordingAudioCtx: any = null;
let voiceChunks: Blob[] = [];
let recordingInterval: any = null;
let activePlayingAudio: HTMLAudioElement | null = null;
let sharedVoicePlayCtx: AudioContext | null = null;

const pendingPasscodeRoom = ref<any | null>(null);
const joinPasscodeInput = ref('');
const joinPasscodeError = ref('');

// WebSocket and Packet Tracking for Termux diagnostic
const isOnline = ref(typeof navigator !== 'undefined' ? navigator.onLine : true);
const wsConnected = ref(false);
const httpConnected = ref(true);
const wsRtt = ref(15);
const packetLogs = reactive<{ id: string; dir: 'IN' | 'OUT'; summary: string; ts: string }[]>([]);

const networkStatusLabel = computed(() => {
  if (!wsConnected.value) return '断线';
  return `${wsRtt.value}ms`;
});

const networkStatusText = computed(() => {
  if (!wsConnected.value) return '未连接服务器';
  if (wsRtt.value < 80) return '极速流畅';
  if (wsRtt.value < 180) return '连接良好';
  return '延迟偏高';
});

const networkStatusColorClass = computed(() => {
  if (!wsConnected.value) return 'text-rose-300 border-rose-500/60 bg-rose-950/40 hover:bg-rose-900/60';
  if (wsRtt.value < 80) return 'text-emerald-300 border-emerald-500/50 bg-emerald-950/40 hover:bg-emerald-900/60';
  if (wsRtt.value < 180) return 'text-amber-300 border-amber-500/50 bg-amber-950/40 hover:bg-amber-900/60';
  return 'text-orange-300 border-orange-500/60 bg-orange-950/40 hover:bg-orange-900/60';
});

const networkDotBgClass = computed(() => {
  if (!wsConnected.value) return 'bg-rose-500';
  if (wsRtt.value < 80) return 'bg-emerald-400';
  if (wsRtt.value < 180) return 'bg-amber-400';
  return 'bg-orange-500';
});

const showOfflineSoloModal = ref(false);
const wsInitGraceActive = ref(true);
const isWsConnecting = ref(false);
const reconnectCountdown = ref(1);
let reconnectInterval: any = null;
let reconnectAttempts = 0;
const RECONNECT_BACKOFF_DELAYS = [1, 2, 4, 8, 12, 15];

function clearReconnectTimer() {
  if (reconnectInterval) {
    clearInterval(reconnectInterval);
    reconnectInterval = null;
  }
}

function getNextReconnectDelaySeconds(): number {
  if (!isOnline.value) return 15;
  const idx = Math.min(reconnectAttempts, RECONNECT_BACKOFF_DELAYS.length - 1);
  const base = RECONNECT_BACKOFF_DELAYS[idx];
  const jitter = base >= 4 ? Math.round((Math.random() - 0.5) * 2) : 0;
  return Math.max(1, base + jitter);
}

function startReconnectCountdown() {
  if (wsConnected.value || isWsConnecting.value) return;
  if (reconnectInterval) return;
  reconnectCountdown.value = getNextReconnectDelaySeconds();
  reconnectInterval = window.setInterval(() => {
    if (wsConnected.value) {
      clearReconnectTimer();
      reconnectAttempts = 0;
      reconnectCountdown.value = 1;
      return;
    }
    if (isWsConnecting.value) {
      return;
    }
    reconnectCountdown.value--;
    if (reconnectCountdown.value <= 0) {
      clearReconnectTimer();
      reconnectAttempts++;
      connectWs(false);
      if (userProfile.isLoggedIn) {
        fetchFreshProfile();
      }
    }
  }, 1000);
}

function triggerManualReconnect() {
  soundFX.playTap();
  reconnectAttempts = 0;
  clearReconnectTimer();
  reconnectCountdown.value = 1;
  connectWs(true);
  if (userProfile.isLoggedIn) {
    fetchFreshProfile();
  }
  triggerSpeechBubble('正在尝试立即重新连接网络并恢复对局...');
}

function handleNetworkStatusClick() {
  if (userProfile.isAdmin) {
    showServerConfigModal.value = true;
  } else {
    // 普通玩家不弹窗配置，静默检测网络并在未连通时触发后台重连，防止玩家误触乱改配置
    if (!wsConnected.value) {
      connectWs(true);
    } else {
      sendPing();
    }
  }
}

function startOfflineSoloGame(gt: GameType, sceneMode: string) {
  showOfflineSoloModal.value = false;
  soundFX.playTap();
  startPracticeGame(gt, sceneMode);
  triggerSpeechBubble('🎮 已进入离线单机试玩模式，3位智能AI陪练已就位！');
}

// 移动端/锁屏唤醒平滑恢复网络浮动标识 (Smooth Reconnection Indicator)
const showSmoothReconnectBadge = ref(false);
let smoothReconnectTimer: any = null;

function triggerSmoothReconnectBadge() {
  showSmoothReconnectBadge.value = true;
  if (smoothReconnectTimer) clearTimeout(smoothReconnectTimer);
  smoothReconnectTimer = setTimeout(() => {
    showSmoothReconnectBadge.value = false;
  }, 3200);
}

let ws: WebSocket | null = null;
const wsRef = shallowRef<WebSocket | null>(null);
let pingInterval: any = null;
let sessionCheckInterval: any = null;
const serverSettledRooms = new Map<string, { coins: number; delta: number; ts: number }>();
let lastClientMatchSettleTs = 0;

function findSelfInRoomPlayers(players: any[]): any | undefined {
  if (!Array.isArray(players)) return undefined;
  if (myAssignedPlayerId.value) {
    const exactAssigned = players.find(
      (p: any) => p && (p.id === myAssignedPlayerId.value || p.originalId === myAssignedPlayerId.value)
    );
    if (exactAssigned) return exactAssigned;
  }
  if (userProfile.id) {
    const exactUser = players.find(
      (p: any) => p && (p.id === userProfile.id || p.originalId === userProfile.id)
    );
    if (exactUser) return exactUser;
  }
  if (myAssignedSeat.value !== null && myAssignedSeat.value >= 0) {
    const seatMatch = players.find((p: any) => p && p.seat === myAssignedSeat.value);
    if (seatMatch) return seatMatch;
  }
  if (userProfile.name) {
    return players.find(
      (p: any) => p && (p.name === userProfile.name || p.originalName === userProfile.name)
    );
  }
  return undefined;
}

function addPacketLog(dir: 'IN' | 'OUT', summary: string) {
  const ts = new Date().toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
  packetLogs.unshift({ id: `${Date.now()}-${Math.random()}`, dir, summary, ts });
  if (packetLogs.length > 20) packetLogs.pop();
}

const activeModuleInfo = computed(() => {
  return GAME_MODULES.find((g) => g.id === activeGameType.value) || GAME_MODULES[0];
});

const activeRoom = computed(() => {
  if (!activeRoomId.value) return null;
  return rooms.value.find((r) => r.id === activeRoomId.value) || null;
});

const activeChatList = computed(() => {
  return activeRoom.value?.chat || [
    { id: 'def_1', sender: '系统司仪', text: '欢迎入席！横屏对弈视野更辽阔。', timestamp: '10:00' },
  ];
});

function getGameName(gt: GameType) {
  return GAME_MODULES.find((g) => g.id === gt)?.name || gt;
}

function enterGame(gt: GameType) {
  if (!userProfile.isLoggedIn) {
    showAuthModal.value = true;
    soundFX.playTap();
    return;
  }
  // 所有游戏均需 100 积分准入
  if (userProfile.coins < 100) {
    promptInsufficientCoins(gt, 'default', 100);
    return;
  }
  if (gt === 'mahjong') {
    currentView.value = 'mahjong-scenes';
    soundFX.playTap();
    return;
  }
  if (gt === 'shisanshui') {
    currentView.value = 'shisanshui-scenes';
    soundFX.playTap();
    return;
  }
  if (gt === 'yansan') {
    currentView.value = 'yansan-scenes';
    soundFX.playTap();
    return;
  }
  activeGameType.value = gt;
  currentTheme.value = getGameTheme(gt);
  currentWaitingRoomPlayers.value = [];
  currentView.value = 'chatroom';
  notifyPresence(gt);
  soundFX.playTap();
}

function getSceneDisplayName(gt: GameType, sceneMode: string): string {
  if (gt === 'mahjong') {
    if (sceneMode === 'hongzhong-6') return '红中6码场';
    if (sceneMode === 'hongzhong-10') return '红中10码场';
    if (sceneMode === 'standard-10') return '经典国标10番场';
    if (sceneMode === 'mahjong-10-20') return '雀神阁 · 10/20分场';
    if (sceneMode === 'mahjong-20-40') return '天和居 · 20/40分场';
    return '经典国标6番场';
  }
  if (gt === 'shisanshui') {
    if (sceneMode === 'eight-realtime') return '八人实时场';
    if (sceneMode === 'eight-booking') return '八人预约场';
    if (sceneMode === 'four-booking') return '四人预约场';
    if (sceneMode === 'shisanshui-10-20') return '进阶水镜 · 10/20分场';
    if (sceneMode === 'shisanshui-20-40') return '至尊水镜 · 20/40分场';
    return '四人实时场';
  }
  if (gt === 'yansan') {
    if (sceneMode === 'yansan-20-40') return '经典烟三 · 20--40分场';
    if (sceneMode === 'yansan-10-20') return '经典烟三 · 10--20分场';
    return '经典烟三 · 5--10分场';
  }
  return '棋牌对决场';
}

function promptInsufficientCoins(gt: GameType, sceneMode: string, required: number) {
  soundFX.playTap();
  insufficientModalData.gameType = gt;
  insufficientModalData.sceneMode = sceneMode;
  insufficientModalData.sceneName = getSceneDisplayName(gt, sceneMode);
  insufficientModalData.requiredCoins = required;
  insufficientModalData.currentCoins = userProfile.coins;
  showInsufficientModal.value = true;
}

function handleEnterPracticeFromModal() {
  showInsufficientModal.value = false;
  startPracticeGame(insufficientModalData.gameType, insufficientModalData.sceneMode);
}

function handleOpenPointsFromModal() {
  showInsufficientModal.value = false;
  openPointsModal();
}

function startPracticeGame(gt: GameType, sceneMode: string) {
  isPracticeMode.value = true;
  activeGameType.value = gt;
  activeSceneMode.value = sceneMode;
  if (gt === 'mahjong') activeMahjongScene.value = sceneMode as any;
  if (gt === 'shisanshui') activeShisanshuiScene.value = sceneMode as any;
  if (gt === 'yansan') activeYansanScene.value = sceneMode as any;
  currentTheme.value = getGameTheme(gt);

  const maxPlayers = (gt === 'shisanshui' && (sceneMode === 'eight-realtime' || sceneMode === 'eight-booking')) ? 8 : 4;

  const players: ScenePlayer[] = [
    {
      id: userProfile.id || 'P-me',
      name: `${userProfile.name || '您'}(试玩)`,
      avatar: userProfile.avatar || '👤',
      rating: userProfile.rating || 1800,
      coins: userProfile.coins,
      seat: 0,
      isSimulated: true,
    }
  ];

  for (let i = 1; i < maxPlayers; i++) {
    players.push({
      id: `sim-${Date.now()}-${i}`,
      name: `人机${i}`,
      avatar: '🤖',
      rating: Math.floor(1800 + Math.random() * 300),
      coins: Math.floor(2000 + Math.random() * 3000),
      seat: i,
      isSimulated: true,
    });
  }

  currentWaitingRoomPlayers.value = players;
  currentRoomDeal.value = null;
  activeRoomId.value = `practice-${gt}-${Date.now()}`;
  currentView.value = 'arena';
  soundFX.playVictory();
}

function enterTeahouseChatroom() {
  if (!userProfile.isLoggedIn) {
    showAuthModal.value = true;
    soundFX.playTap();
    return;
  }
  if (!hasSelectedScene.value) {
    activeSceneMode.value = '';
    activeGameType.value = '';
  }
  currentView.value = 'chatroom';
  notifyPresence(activeGameType.value || 'lobby', activeSceneMode.value || '');
  if (!wsConnected.value) {
    fetchTeahousePlayers();
  }
  if (ws && ws.readyState === WebSocket.OPEN) {
    try {
      ws.send(JSON.stringify({ type: 'request_teahouse_players' }));
    } catch {}
  }
  soundFX.playTap();
}

function onChangeSceneFromChatroom() {
  const prevGameType = activeGameType.value;
  const prevSceneMode = activeSceneMode.value;
  if (!isPracticeMode.value && ws && ws.readyState === WebSocket.OPEN && (activeRoomId.value || prevGameType)) {
    try {
      ws.send(JSON.stringify({
        type: 'scene_leave',
        roomId: activeRoomId.value,
        gameType: prevGameType,
        sceneMode: prevSceneMode,
        playerId: myAssignedPlayerId.value || userProfile.id || 'P-me',
        playerName: userProfile.name,
      }));
    } catch {}
  }
  pruneSelfFromSceneStats(prevSceneMode);
  hasSelectedScene.value = false;
  activeRoomId.value = '';
  activeGameType.value = '';
  activeSceneMode.value = '';
  currentWaitingRoomPlayers.value = [];
  currentRoomDeal.value = null;
  myAssignedPlayerId.value = '';
  myAssignedSeat.value = null;
  notifyPresence('lobby', '');
  if (prevGameType === 'mahjong') currentView.value = 'mahjong-scenes';
  else if (prevGameType === 'shisanshui') currentView.value = 'shisanshui-scenes';
  else currentView.value = 'yansan-scenes';
  soundFX.playTap();
}

function onSelectSceneFromChatroom(gt: string, mode: string) {
  const prevSceneMode = activeSceneMode.value;
  if (!gt || !mode || mode === 'none' || mode === 'lobby') {
    if (!isPracticeMode.value && ws && ws.readyState === WebSocket.OPEN && (activeRoomId.value || activeGameType.value)) {
      try {
        ws.send(JSON.stringify({
          type: 'scene_leave',
          roomId: activeRoomId.value,
          gameType: activeGameType.value,
          sceneMode: prevSceneMode,
          playerId: myAssignedPlayerId.value || userProfile.id || 'P-me',
          playerName: userProfile.name,
        }));
      } catch {}
    }
    pruneSelfFromSceneStats(prevSceneMode);
    hasSelectedScene.value = false;
    activeRoomId.value = '';
    activeGameType.value = '';
    activeSceneMode.value = '';
    currentWaitingRoomPlayers.value = [];
    currentRoomDeal.value = null;
    myAssignedPlayerId.value = '';
    myAssignedSeat.value = null;
    notifyPresence('lobby', '');
    return;
  }
  if (prevSceneMode && prevSceneMode !== mode) {
    pruneSelfFromSceneStats(prevSceneMode);
  }
  hasSelectedScene.value = true;
  if (gt === 'mahjong') {
    onSelectMahjongScene(mode as MahjongSceneMode);
  } else if (gt === 'shisanshui') {
    onSelectShisanshuiScene(mode as ShisanshuiSceneMode);
  } else if (gt === 'yansan') {
    onSelectYansanScene(mode as YansanSceneMode);
  }
}

function sendSceneJoinOverWs(gt: string, mode: string) {
  activeRoomId.value = '';
  myAssignedPlayerId.value = '';
  myAssignedSeat.value = null;
  currentRoomDeal.value = null;
  lastSceneReconnectSnapshot.value = null;
  if (ws && ws.readyState === WebSocket.OPEN) {
    try {
      const maxP = (gt === 'shisanshui' && (mode === 'eight-realtime' || mode === 'eight-booking')) ? 8 : 4;
      ws.send(JSON.stringify({
        type: 'scene_join',
        gameType: gt,
        sceneMode: mode,
        sceneName: currentSceneDisplayName.value,
        maxPlayers: maxP,
        sessionToken: userProfile.sessionToken || '',
        player: {
          id: userProfile.id || `P-me-${Date.now()}`,
          name: userProfile.name || '玩家',
          avatar: userProfile.avatar || '👑',
          coins: typeof userProfile.coins === 'number' ? userProfile.coins : 2000,
          rating: typeof userProfile.rating === 'number' ? userProfile.rating : 1800,
        }
      }));
    } catch {}
  }
}

function onSelectMahjongScene(mode: MahjongSceneMode) {
  if (!userProfile.isLoggedIn) {
    showAuthModal.value = true;
    soundFX.playTap();
    return;
  }
  const reqCoins = getSceneRequiredCoins('mahjong', mode);
  if (userProfile.coins < reqCoins) {
    promptInsufficientCoins('mahjong', mode, reqCoins);
    return;
  }
  hasSelectedScene.value = true;
  isPracticeMode.value = false;
  activeMahjongScene.value = mode;
  activeSceneMode.value = mode;
  activeGameType.value = 'mahjong';
  currentTheme.value = getGameTheme('mahjong');
  showChatDrawer.value = false;
  currentWaitingRoomPlayers.value = [];
  currentView.value = 'chatroom';
  notifyPresence('mahjong', mode);
  sendSceneJoinOverWs('mahjong', mode);
  soundFX.playTap();
}

function onSelectShisanshuiScene(mode: ShisanshuiSceneMode) {
  if (!userProfile.isLoggedIn) {
    showAuthModal.value = true;
    soundFX.playTap();
    return;
  }
  const reqCoins = getSceneRequiredCoins('shisanshui', mode);
  if (userProfile.coins < reqCoins) {
    promptInsufficientCoins('shisanshui', mode, reqCoins);
    return;
  }
  hasSelectedScene.value = true;
  isPracticeMode.value = false;
  activeShisanshuiScene.value = mode;
  activeSceneMode.value = mode;
  activeGameType.value = 'shisanshui';
  currentTheme.value = getGameTheme('shisanshui');
  showChatDrawer.value = false;
  currentWaitingRoomPlayers.value = [];
  if (mode === 'four-booking' || mode === 'eight-booking') {
    activeRoomId.value = `booking-${mode}`;
    currentRoomDeal.value = null;
    myAssignedSeat.value = null;
    currentView.value = 'arena';
    notifyPresence('shisanshui', mode);
  } else {
    currentView.value = 'chatroom';
    notifyPresence('shisanshui', mode);
    sendSceneJoinOverWs('shisanshui', mode);
  }
  soundFX.playTap();
}

function onSelectYansanScene(mode: YansanSceneMode) {
  if (!userProfile.isLoggedIn) {
    showAuthModal.value = true;
    soundFX.playTap();
    return;
  }
  const reqCoins = getSceneRequiredCoins('yansan', mode);
  if (userProfile.coins < reqCoins) {
    promptInsufficientCoins('yansan', mode, reqCoins);
    return;
  }
  hasSelectedScene.value = true;
  isPracticeMode.value = false;
  activeYansanScene.value = mode;
  activeSceneMode.value = mode;
  activeGameType.value = 'yansan';
  currentTheme.value = getGameTheme('yansan');
  showChatDrawer.value = false;
  currentWaitingRoomPlayers.value = [];
  currentView.value = 'chatroom';
  notifyPresence('yansan', mode);
  sendSceneJoinOverWs('yansan', mode);
  soundFX.playTap();
}

function onFullSeatGameStart(players: ScenePlayer[], roomId?: string, deal?: any) {
  const isBookingLaunch = Boolean(activeSceneMode.value && activeSceneMode.value.includes('booking'));
  if (!isPracticeMode.value && !isBookingLaunch && !deal && !currentRoomDeal.value) {
    return;
  }
  currentWaitingRoomPlayers.value = players;
  if (!isPracticeMode.value) {
    isPracticeMode.value = false;
  }
  if (roomId) {
    activeRoomId.value = roomId;
  }
  if (deal) {
    currentRoomDeal.value = deal;
  }
  currentView.value = 'arena';
  soundFX.playVictory();

  if (ws && ws.readyState === WebSocket.OPEN && activeRoomId.value) {
    try {
      ws.send(JSON.stringify({
        type: 'scene_start_game',
        roomId: activeRoomId.value,
        gameType: activeGameType.value,
        sceneMode: activeSceneMode.value,
      }));
    } catch {}
  }
}

function enterRoom(r: any, suppliedPasscode?: string) {
  if (!userProfile.isLoggedIn) {
    showAuthModal.value = true;
    soundFX.playTap();
    return;
  }
  const reqCoins = getSceneRequiredCoins(r.gameType, 'standard');
  if (userProfile.coins < reqCoins) {
    promptInsufficientCoins(r.gameType, 'standard', reqCoins);
    return;
  }
  if (r.hasPasscode && !suppliedPasscode) {
    pendingPasscodeRoom.value = r;
    joinPasscodeInput.value = '';
    joinPasscodeError.value = '';
    soundFX.playTap();
    return;
  }
  if (ws && ws.readyState === WebSocket.OPEN) {
    try {
      ws.send(JSON.stringify({
        type: 'room_join',
        roomId: r.id,
        playerId: userProfile.id,
        playerName: userProfile.name,
        rating: userProfile.rating,
        passcode: suppliedPasscode || '',
        sessionToken: userProfile.sessionToken || '',
      }));
    } catch {}
  }
  isPracticeMode.value = false;
  activeRoomId.value = r.id;
  activeGameType.value = r.gameType;
  currentTheme.value = getGameTheme(r.gameType);
  showChatDrawer.value = false;
  currentView.value = 'arena';
  soundFX.playTap();
}

function confirmJoinPasscodeRoom() {
  if (!pendingPasscodeRoom.value) return;
  const code = joinPasscodeInput.value.trim();
  if (!code) {
    joinPasscodeError.value = '请输入房间口令';
    return;
  }
  const target = pendingPasscodeRoom.value;
  pendingPasscodeRoom.value = null;
  enterRoom(target, code);
}

function toggleRotation() {
  isRotated90.value = !isRotated90.value;
  try {
    localStorage.setItem('app_screen_rotated_90', String(isRotated90.value));
  } catch {}
  soundFX.playTap();
}

function toggleFullscreen() {
  soundFX.playTap();
  try {
    if (!document.fullscreenElement) {
      document.documentElement.requestFullscreen?.().catch(() => {});
    } else {
      document.exitFullscreen?.().catch(() => {});
    }
  } catch {}
}

function notifyPresence(gt: GameType | 'lobby' | '', mode?: string) {
  if (ws && ws.readyState === WebSocket.OPEN) {
    try {
      ws.send(
        JSON.stringify({
          type: 'presence_update',
          gameType: gt || 'lobby',
          sceneMode: mode || '',
          playerId: userProfile.id,
          playerName: userProfile.name,
          avatar: userProfile.avatar,
          coins: userProfile.coins,
          rating: userProfile.rating,
          phone: userProfile.phone,
          sessionToken: userProfile.sessionToken || '',
        })
      );
    } catch {}
  }
}

const GAME_LOCK_KEY = 'app_active_game_lock';

function saveActiveGameLock(roomId: string, gameType: string, sceneMode: string, deal?: any) {
  if (!roomId || !gameType || !sceneMode || isPracticeMode.value) return;
  try {
    const compactPlayers = Array.isArray(currentWaitingRoomPlayers.value)
      ? currentWaitingRoomPlayers.value.map((p: any) => ({
          id: p.id,
          originalId: p.originalId,
          name: p.name,
          avatar: p.avatar,
          seat: p.seat,
          rating: p.rating,
          isAi: Boolean(p.isAi),
          isReady: Boolean(p.isReady),
        }))
      : [];
    const lock = {
      roomId,
      gameType,
      sceneMode,
      playerId: userProfile.id,
      assignedPlayerId: myAssignedPlayerId.value || userProfile.id,
      assignedSeat: myAssignedSeat.value,
      playerName: userProfile.name,
      roomPlayers: compactPlayers,
      timestamp: Date.now(),
    };
    localStorage.setItem(GAME_LOCK_KEY, JSON.stringify(lock));
  } catch {}
}

function clearActiveGameLock() {
  try {
    localStorage.removeItem(GAME_LOCK_KEY);
  } catch {}
}

function getActiveGameLock() {
  try {
    const raw = localStorage.getItem(GAME_LOCK_KEY);
    if (!raw) return null;
    const lock = JSON.parse(raw);
    if (lock && lock.roomId && lock.gameType && lock.sceneMode) {
      if (Date.now() - (lock.timestamp || 0) < 2 * 3600 * 1000) {
        return lock;
      }
    }
  } catch {}
  return null;
}

function hasUnexpiredSettledLocalSnapshot(lock: { roomId?: string; gameType?: string } | null): boolean {
  if (!lock || !lock.roomId || lock.gameType !== 'mahjong') return false;
  try {
    const raw = localStorage.getItem(`mahjong_table_snapshot_${lock.roomId}`);
    if (!raw) return false;
    const snap = JSON.parse(raw);
    if (!snap || snap.roomId !== lock.roomId) return false;
    if (!snap.isSettled || (!snap.hasWon && !snap.isDrawStalemate)) return false;
    if (!snap.hasClickedReady && snap.settlementExpiresAt && Date.now() >= Number(snap.settlementExpiresAt) + 1500) {
      return false;
    }
    return true;
  } catch {
    return false;
  }
}

function promptInGameLockAlert() {
  triggerSpeechBubble('🔒 正在联机对局中（对局已锁定），请完成本局对决后再离开！');
  try { soundFX.playPass?.(); } catch {}
}

function returnToLobby(forceExit: boolean | any = false) {
  const isForce = forceExit === true || forceExit === 'true';
  const activeLock = getActiveGameLock();
  if (!isForce && currentView.value === 'arena' && activeLock) {
    const isGameFinished = activeRoom.value?.boardState?.phase === 'ended' || activeRoom.value?.status === 'finished' || activeRoom.value?.status === 'ended' || activeRoom.value?.status === 'waiting';
    if (!isGameFinished) {
      promptInGameLockAlert();
      return;
    }
  }
  const prevSceneMode = activeSceneMode.value;
  if (!isPracticeMode.value && ws && ws.readyState === WebSocket.OPEN && (activeRoomId.value || activeGameType.value) && !activeRoomId.value?.startsWith('booking-')) {
    try {
      ws.send(JSON.stringify({
        type: 'scene_leave',
        roomId: activeRoomId.value,
        gameType: activeGameType.value,
        sceneMode: prevSceneMode,
        playerId: myAssignedPlayerId.value || userProfile.id || 'P-me',
        playerName: userProfile.name,
      }));
    } catch {}
  }
  pruneSelfFromSceneStats(prevSceneMode);
  if (activeRoomId.value) {
    try {
      localStorage.removeItem(`mahjong_table_snapshot_${activeRoomId.value}`);
    } catch {}
  }
  clearActiveGameLock();
  currentView.value = 'lobby';
  showChatDrawer.value = false;
  isPracticeMode.value = false;
  hasSelectedScene.value = false;
  activeRoomId.value = '';
  activeGameType.value = '';
  activeSceneMode.value = '';
  currentWaitingRoomPlayers.value = [];
  currentRoomDeal.value = null;
  lastSceneReconnectSnapshot.value = null;
  myAssignedPlayerId.value = '';
  myAssignedSeat.value = null;
  notifyPresence('lobby', '');
  saveLocalProfile(userProfile);
  syncAndCheckProfile();
  soundFX.playTap();
}

function getApiBaseUrl(): string {
  return getRemoteServerUrl();
}

let connectTimeoutTimer: any = null;
let wakeProbeTimer: any = null;
let sceneReconnectRetryTimer: any = null;
let lastWsActivityTs = Date.now();
let lastWsConnectStartTs = 0;
let awaitingPongSince = 0;
let hasConnectedOnce = false;
let lastHeartbeatTickTs = Date.now();
let lastWakeCheckTs = 0;

function clearWsWatchdogs() {
  if (connectTimeoutTimer) {
    clearTimeout(connectTimeoutTimer);
    connectTimeoutTimer = null;
  }
  if (wakeProbeTimer) {
    clearTimeout(wakeProbeTimer);
    wakeProbeTimer = null;
  }
  if (sceneReconnectRetryTimer) {
    clearTimeout(sceneReconnectRetryTimer);
    sceneReconnectRetryTimer = null;
  }
}

function isRealSceneRoomId(roomId?: string | null): boolean {
  if (!roomId) return false;
  return !roomId.startsWith('practice-') && !roomId.startsWith('booking-') && !roomId.startsWith('RM-');
}

function syncActiveStateAfterReconnect(showRestoreBadge = false) {
  if (showRestoreBadge && currentView.value !== 'lobby') {
    triggerSmoothReconnectBadge();
  }
  notifyPresence(activeGameType.value || 'lobby', activeSceneMode.value || '');
  if (isPracticeMode.value || !ws || ws.readyState !== WebSocket.OPEN) return;

  const rmRoomId = activeRoomId.value?.startsWith('RM-')
    ? activeRoomId.value
    : (activeRoom.value?.id?.startsWith('RM-') ? activeRoom.value.id : '');
  if (rmRoomId) {
    try {
      ws.send(JSON.stringify({
        type: 'room_reconnect',
        roomId: rmRoomId,
        playerId: myAssignedPlayerId.value || userProfile.id || 'P-me',
        playerName: userProfile.name,
        sessionToken: userProfile.sessionToken || '',
      }));
      addPacketLog('OUT', `RECONNECT_SYNC: ${rmRoomId}`);
    } catch {}
    return;
  }

  const currentLock = getActiveGameLock();
  const targetRoomId = isRealSceneRoomId(activeRoomId.value)
    ? activeRoomId.value
    : (isRealSceneRoomId(currentLock?.roomId) ? currentLock!.roomId : '');

  if (targetRoomId) {
    const sendSceneReconnect = () => {
      if (!ws || ws.readyState !== WebSocket.OPEN) return;
      try {
        ws.send(JSON.stringify({
          type: 'scene_reconnect',
          roomId: targetRoomId,
          playerId: myAssignedPlayerId.value || currentLock?.assignedPlayerId || userProfile.id || 'P-me',
          playerName: userProfile.name,
          sessionToken: userProfile.sessionToken || '',
        }));
        addPacketLog('OUT', `SCENE_RECONNECT_AUTO: ${targetRoomId}`);
      } catch {}
    };
    sendSceneReconnect();
    if (sceneReconnectRetryTimer) clearTimeout(sceneReconnectRetryTimer);
    sceneReconnectRetryTimer = setTimeout(() => {
      sceneReconnectRetryTimer = null;
      if (
        !isPracticeMode.value &&
        ws &&
        ws.readyState === WebSocket.OPEN &&
        (currentView.value === 'arena' || Boolean(getActiveGameLock())) &&
        isRealSceneRoomId(activeRoomId.value || currentLock?.roomId)
      ) {
        sendSceneReconnect();
      }
    }, 3500);
  } else if (
    currentView.value === 'chatroom' &&
    hasSelectedScene.value &&
    activeGameType.value &&
    activeSceneMode.value &&
    !activeSceneMode.value.includes('booking')
  ) {
    // 在等待队列中若之前未入列或重连，立即重新发起 scene_join 与服务端对齐真实席位
    sendSceneJoinOverWs(activeGameType.value, activeSceneMode.value);
    addPacketLog('OUT', `SCENE_JOIN_SYNC: ${activeGameType.value}/${activeSceneMode.value}`);
  } else if (currentView.value === 'chatroom' && ws && ws.readyState === WebSocket.OPEN) {
    try {
      ws.send(JSON.stringify({ type: 'request_teahouse_players' }));
    } catch {}
  }
}

function connectWs(forceReconnect = false) {
  if (!forceReconnect && ws && (ws.readyState === WebSocket.OPEN || ws.readyState === WebSocket.CONNECTING)) {
    return;
  }
  clearReconnectTimer();
  clearWsWatchdogs();

  if (ws) {
    const oldWs = ws;
    ws = null;
    wsRef.value = null;
    try {
      oldWs.onopen = null;
      oldWs.onmessage = null;
      oldWs.onerror = null;
      oldWs.onclose = null;
      oldWs.close();
    } catch {}
  }

  const wsUrl = getWebSocketUrl();
  let socket: WebSocket;
  try {
    isWsConnecting.value = true;
    lastWsConnectStartTs = Date.now();
    socket = new WebSocket(wsUrl);
    ws = socket;
    wsRef.value = socket;
  } catch (err) {
    isWsConnecting.value = false;
    wsInitGraceActive.value = false;
    wsConnected.value = false;
    console.warn('[WebSocket Init Error]', err);
    startReconnectCountdown();
    return;
  }

  connectTimeoutTimer = setTimeout(() => {
    connectTimeoutTimer = null;
    if (socket !== ws) return;
    if (socket.readyState !== WebSocket.OPEN) {
      addPacketLog('IN', 'WS_HANDSHAKE_TIMEOUT');
      try {
        socket.onopen = null;
        socket.onmessage = null;
        socket.onerror = null;
        socket.onclose = null;
        socket.close();
      } catch {}
      ws = null;
      wsRef.value = null;
      isWsConnecting.value = false;
      wsInitGraceActive.value = false;
      wsConnected.value = false;
      startReconnectCountdown();
    }
  }, 9000);

  socket.onopen = () => {
    if (socket !== ws) return;
    if (connectTimeoutTimer) {
      clearTimeout(connectTimeoutTimer);
      connectTimeoutTimer = null;
    }
    if (wakeProbeTimer) {
      clearTimeout(wakeProbeTimer);
      wakeProbeTimer = null;
    }
    const wasDisconnected = hasConnectedOnce && !wsConnected.value;
    const isReconnectOpen = hasConnectedOnce;
    hasConnectedOnce = true;
    wsInitGraceActive.value = false;
    isWsConnecting.value = false;
    wsConnected.value = true;
    httpConnected.value = true;
    reconnectAttempts = 0;
    reconnectCountdown.value = 1;
    lastWsActivityTs = Date.now();
    awaitingPongSince = 0;
    clearReconnectTimer();

    addPacketLog('OUT', 'WS_HANDSHAKE_INIT');
    sendPing();
    syncActiveStateAfterReconnect(wasDisconnected || (isReconnectOpen && currentView.value !== 'lobby'));
    if (isReconnectOpen && userProfile.isLoggedIn) {
      fetchFreshProfile();
    }
  };

  socket.onmessage = (ev) => {
    if (socket !== ws) return;
    lastWsActivityTs = Date.now();
    try {
      const msg = JSON.parse(ev.data);
      if (msg.type === 'pong') {
        awaitingPongSince = 0;
        if (wakeProbeTimer) {
          clearTimeout(wakeProbeTimer);
          wakeProbeTimer = null;
        }
        wsRtt.value = Math.max(1, Date.now() - (msg.clientTs || Date.now()));
        addPacketLog('IN', `PONG (rtt: ${wsRtt.value}ms)`);
        return;
      }

      addPacketLog('IN', `EV_${msg.type}`);

      if (msg.type === 'lobby_snapshot') {
        rooms.value = msg.rooms || [];
        if (msg.counts) {
          updateRealPresence(msg.counts);
        }
        if (Array.isArray(msg.players)) {
          serverRegisteredPlayers.value = msg.players;
        }
      } else if (msg.type === 'teahouse_players_update') {
        if (Array.isArray(msg.players)) {
          serverRegisteredPlayers.value = msg.players;
        }
      } else if (msg.type === 'presence_counts') {
        if (msg.counts) {
          updateRealPresence(msg.counts);
        }
        if (Array.isArray(msg.players)) {
          serverRegisteredPlayers.value = msg.players;
        }
      } else if (msg.type === 'scene_join_rejected') {
        const rejectedGameType = msg.gameType || activeGameType.value || 'mahjong';
        const rejectedSceneMode = msg.sceneMode || activeSceneMode.value;
        activeRoomId.value = '';
        activeGameType.value = '';
        activeSceneMode.value = '';
        hasSelectedScene.value = false;
        currentWaitingRoomPlayers.value = [];
        if (msg.reason === 'insufficient_coins') {
          promptInsufficientCoins(rejectedGameType, rejectedSceneMode, msg.requiredCoins || 100);
        } else {
          triggerSpeechBubble(`⚠️ ${msg.error || '加入房间已被拒绝（可能已满员或对局中）'}`);
        }
        currentView.value = 'chatroom';
      } else if (msg.type === 'room_join_rejected') {
        const failedRoom = rooms.value.find((rm) => rm.id === msg.roomId);
        if (msg.reason === 'invalid_passcode' && failedRoom) {
          pendingPasscodeRoom.value = failedRoom;
          joinPasscodeInput.value = '';
          joinPasscodeError.value = msg.error || '私密房间口令不正确';
        } else {
          returnToLobby();
          triggerSpeechBubble(`⚠️ ${msg.error || '加入房间失败'}`);
        }
      } else if (msg.type === 'room_updated') {
        if (Array.isArray(msg.rooms)) {
          rooms.value = msg.rooms;
        }
      } else if (msg.type === 'scene_reconnect_ack') {
        if (sceneReconnectRetryTimer) {
          clearTimeout(sceneReconnectRetryTimer);
          sceneReconnectRetryTimer = null;
        }
        if (isPracticeMode.value) return;
        if (!msg.failed && msg.room) {
          const isFinishedRoom = msg.room.status === 'finished' || msg.boardState?.phase === 'ended';
          const playersList = msg.players || msg.room.players || [];
          const matchedReconnSelf = findSelfInRoomPlayers(playersList);
          const reconExpireAt = msg.settlementExpiresAt || msg.boardState?.settlement?.settlementExpiresAt || 0;
          const reconNow = Number(msg.serverTs || Date.now());
          if (isFinishedRoom && reconExpireAt && reconNow >= Number(reconExpireAt) + 1500 && !matchedReconnSelf?.isReady) {
            lastSceneReconnectSnapshot.value = null;
            if (msg.room.id) {
              try {
                localStorage.removeItem(`mahjong_table_snapshot_${msg.room.id}`);
              } catch {}
            }
            clearActiveGameLock();
            activeRoomId.value = '';
            returnToLobby(true);
            triggerSpeechBubble('⏱️ 当前牌桌结算已超时，已自动返回大厅');
            return;
          }

          if (msg.room.id) activeRoomId.value = msg.room.id;
          if (msg.room.gameType) activeGameType.value = msg.room.gameType;
          if (msg.room.sceneMode) {
            activeSceneMode.value = msg.room.sceneMode;
            hasSelectedScene.value = true;
            if (msg.room.gameType === 'yansan') activeYansanScene.value = msg.room.sceneMode as any;
            if (msg.room.gameType === 'shisanshui') activeShisanshuiScene.value = msg.room.sceneMode as any;
            if (msg.room.gameType === 'mahjong') activeMahjongScene.value = msg.room.sceneMode as any;
          }
          currentWaitingRoomPlayers.value = playersList;
          if (matchedReconnSelf) {
            myAssignedPlayerId.value = matchedReconnSelf.id;
            if (typeof matchedReconnSelf.seat === 'number') {
              myAssignedSeat.value = matchedReconnSelf.seat;
            }
          }
          if (msg.room.id) {
            const resolvedGameType = (activeGameType.value || msg.room.gameType || 'yansan') as GameType;
            const existingIdx = rooms.value.findIndex((r) => r.id === msg.room.id);
            const roomPatch = {
              id: msg.room.id,
              title: `${getSceneDisplayName(resolvedGameType, activeSceneMode.value)} · 纯真人争霸局`,
              gameType: resolvedGameType,
              status: msg.room.status || (isFinishedRoom ? 'finished' : 'playing'),
              players: currentWaitingRoomPlayers.value,
              spectators: 0,
              turnSeat: msg.boardState?.turnSeat ?? msg.deal?.starterSeat ?? 0,
              moveCount: msg.boardState?.moveCount ?? 0,
              deal: msg.deal || currentRoomDeal.value,
              modeLabel: `${getSceneDisplayName(resolvedGameType, activeSceneMode.value)} · 实时对决`,
              chat: existingIdx !== -1 ? rooms.value[existingIdx].chat || [] : [],
              boardState: msg.boardState || null,
            } as any;
            if (existingIdx !== -1) {
              rooms.value[existingIdx] = { ...rooms.value[existingIdx], ...roomPatch };
            } else {
              rooms.value.unshift(roomPatch);
            }
          }
          if (msg.boardState && activeRoom.value) {
            activeRoom.value.boardState = msg.boardState;
          }
          isPracticeMode.value = false;
          currentTheme.value = getGameTheme(activeGameType.value);
          // 先更新 reconnectSnapshot，再更新 deal 并切入 arena，确保首帧即进入权威状态（结算界面）而非先触发发牌/摇骰子
          lastSceneReconnectSnapshot.value = msg;
          if (msg.deal) {
            currentRoomDeal.value = msg.deal;
          } else if (msg.room.status === 'waiting') {
            currentRoomDeal.value = null;
          }
          if (msg.room.status === 'waiting') {
            if (msg.room.id) {
              try {
                localStorage.removeItem(`mahjong_table_snapshot_${msg.room.id}`);
              } catch {}
            }
            clearActiveGameLock();
            if (matchedReconnSelf && activeGameType.value && activeSceneMode.value) {
              hasSelectedScene.value = true;
              currentView.value = 'chatroom';
            } else {
              returnToLobby(true);
            }
          } else if (msg.deal || currentRoomDeal.value || isFinishedRoom) {
            saveActiveGameLock(activeRoomId.value, activeGameType.value, activeSceneMode.value, msg.deal || currentRoomDeal.value);
            if (currentView.value !== 'arena') {
              currentView.value = 'arena';
            }
          }
        } else {
          lastSceneReconnectSnapshot.value = null;
          if (activeRoomId.value && (activeRoomId.value.startsWith('RM-') || activeRoomId.value.startsWith('booking-'))) {
            return;
          }
          const hadPendingLockOrArena = currentView.value === 'arena' || Boolean(activeRoomId.value) || Boolean(getActiveGameLock());
          if (activeRoomId.value) {
            try {
              localStorage.removeItem(`mahjong_table_snapshot_${activeRoomId.value}`);
            } catch {}
          }
          clearActiveGameLock();
          activeRoomId.value = '';
          if (hadPendingLockOrArena && !isPracticeMode.value && currentView.value !== 'chatroom') {
            returnToLobby(true);
            triggerSpeechBubble('⏱️ 当前牌桌已结束或结算超时，已自动返回大厅');
          } else if (
            currentView.value === 'chatroom' &&
            hasSelectedScene.value &&
            activeGameType.value &&
            activeSceneMode.value &&
            !activeSceneMode.value.includes('booking')
          ) {
            sendSceneJoinOverWs(activeGameType.value, activeSceneMode.value);
          }
        }
      } else if (msg.type === 'scene_room_update') {
        if (isPracticeMode.value) return;
        if (Array.isArray(msg.players)) {
          const isMyRoom = Boolean(msg.roomId && activeRoomId.value && msg.roomId === activeRoomId.value);
          const matchedUpdateSelf = findSelfInRoomPlayers(msg.players);
          const isMeInPlayers = Boolean(matchedUpdateSelf);
          if (!isMyRoom && !isMeInPlayers) return;
          currentWaitingRoomPlayers.value = msg.players;
          if (msg.roomId) activeRoomId.value = msg.roomId;
            if (msg.gameType) activeGameType.value = msg.gameType;
            if (msg.sceneMode) {
              activeSceneMode.value = msg.sceneMode;
              hasSelectedScene.value = true;
              if (msg.gameType === 'yansan') activeYansanScene.value = msg.sceneMode as any;
              if (msg.gameType === 'shisanshui') activeShisanshuiScene.value = msg.sceneMode as any;
              if (msg.gameType === 'mahjong') activeMahjongScene.value = msg.sceneMode as any;
            }
            if (msg.deal) currentRoomDeal.value = msg.deal;

            if (matchedUpdateSelf) {
              myAssignedPlayerId.value = matchedUpdateSelf.id;
              if (typeof matchedUpdateSelf.seat === 'number') {
                myAssignedSeat.value = matchedUpdateSelf.seat;
              }
            }

            const targetGame = msg.gameType || activeGameType.value;
            const targetMode = msg.sceneMode || activeSceneMode.value;
            const maxP = msg.maxPlayers || ((targetGame === 'shisanshui' && targetMode?.includes('eight')) ? 8 : 4);
            const hasAuthoritativeDeal = Boolean(msg.deal || currentRoomDeal.value);

            if (msg.status === 'waiting' && currentView.value === 'arena' && !isPracticeMode.value) {
              if (msg.roomId) {
                try {
                  localStorage.removeItem(`mahjong_table_snapshot_${msg.roomId}`);
                } catch {}
              }
              clearActiveGameLock();
              currentRoomDeal.value = null;
              lastSceneReconnectSnapshot.value = null;
              if (matchedUpdateSelf) {
                hasSelectedScene.value = true;
                currentView.value = 'chatroom';
              } else {
                returnToLobby(true);
              }
            } else if (msg.players.length >= maxP && hasAuthoritativeDeal && msg.status !== 'waiting') {
              currentTheme.value = getGameTheme(activeGameType.value);
              const resolvedStatus = msg.status || (msg.boardState?.phase === 'ended' ? 'finished' : 'playing');
              saveActiveGameLock(activeRoomId.value, activeGameType.value, activeSceneMode.value, msg.deal || currentRoomDeal.value);
              if (msg.roomId) {
                const resolvedGameType = (targetGame || activeGameType.value || 'yansan') as GameType;
                const matchRoom = rooms.value.find((r) => r.id === msg.roomId);
                if (!matchRoom) {
                  rooms.value.unshift({
                    id: msg.roomId,
                    title: `${getSceneDisplayName(resolvedGameType, activeSceneMode.value)} · 纯真人争霸局`,
                    gameType: resolvedGameType,
                    status: resolvedStatus,
                    players: msg.players || [],
                    spectators: 0,
                    turnSeat: msg.deal?.starterSeat ?? 0,
                    moveCount: 0,
                    deal: msg.deal,
                    modeLabel: `${getSceneDisplayName(resolvedGameType, activeSceneMode.value)} · 实时对决`,
                    chat: [],
                    boardState: msg.boardState || null,
                  } as any);
                } else {
                  matchRoom.status = resolvedStatus;
                  if (msg.deal) matchRoom.deal = msg.deal;
                  if (msg.players) matchRoom.players = msg.players;
                  if (msg.boardState !== undefined) matchRoom.boardState = msg.boardState;
                }
              }
              if (currentView.value !== 'arena') {
                currentView.value = 'arena';
                soundFX.playVictory?.();
              }
            } else if (currentView.value === 'arena' && matchedUpdateSelf && msg.status !== 'waiting') {
              saveActiveGameLock(activeRoomId.value, activeGameType.value, activeSceneMode.value, msg.deal || currentRoomDeal.value);
            }
          }
      } else if (msg.type === 'scene_join_ack') {
        if (msg.roomId) activeRoomId.value = msg.roomId;
        if (msg.gameType) activeGameType.value = msg.gameType;
        if (msg.sceneMode) activeSceneMode.value = msg.sceneMode;
        if (msg.assignedPlayerId) myAssignedPlayerId.value = msg.assignedPlayerId;
        if (msg.assignedSeat !== undefined) myAssignedSeat.value = msg.assignedSeat;
        if (Array.isArray(msg.players)) currentWaitingRoomPlayers.value = msg.players;
        if (msg.deal) currentRoomDeal.value = msg.deal;

        const matchedAckSelf = findSelfInRoomPlayers(msg.players || []);
        if (matchedAckSelf) {
          myAssignedPlayerId.value = matchedAckSelf.id;
          if (typeof matchedAckSelf.seat === 'number') {
            myAssignedSeat.value = matchedAckSelf.seat;
          }
        }

        const targetGame = msg.gameType || activeGameType.value;
        const targetMode = msg.sceneMode || activeSceneMode.value;
        const maxP = msg.maxPlayers || ((targetGame === 'shisanshui' && targetMode?.includes('eight')) ? 8 : 4);
        const hasAuthoritativeDeal = Boolean(msg.deal || currentRoomDeal.value);
        if (Array.isArray(msg.players) && msg.players.length >= maxP && hasAuthoritativeDeal) {
          currentTheme.value = getGameTheme(activeGameType.value);
          saveActiveGameLock(activeRoomId.value, activeGameType.value, activeSceneMode.value, msg.deal || currentRoomDeal.value);
          if (currentView.value !== 'arena') {
            currentView.value = 'arena';
            soundFX.playVictory?.();
          }
        }
      } else if (msg.type === 'scene_room_full' || msg.type === 'scene_room_started') {
        if (isPracticeMode.value) return;
        const playersArr = msg.players || [];
        const isMyRoom = Boolean(msg.roomId && activeRoomId.value && msg.roomId === activeRoomId.value);
        const matchedRoomSelf = findSelfInRoomPlayers(playersArr);
        const isMeInPlayers = Boolean(matchedRoomSelf);
        const isMatchingScene = Boolean(msg.gameType === activeGameType.value && msg.sceneMode === activeSceneMode.value);
        if (!isMyRoom && !isMeInPlayers && (!isMatchingScene || activeRoomId.value)) return;

        if (msg.roomId) activeRoomId.value = msg.roomId;
        if (msg.gameType) activeGameType.value = msg.gameType;
        if (msg.sceneMode) {
          activeSceneMode.value = msg.sceneMode;
          hasSelectedScene.value = true;
          if (msg.gameType === 'yansan') activeYansanScene.value = msg.sceneMode as any;
          if (msg.gameType === 'shisanshui') activeShisanshuiScene.value = msg.sceneMode as any;
          if (msg.gameType === 'mahjong') activeMahjongScene.value = msg.sceneMode as any;
        }
        if (msg.players && Array.isArray(msg.players)) currentWaitingRoomPlayers.value = msg.players;
        if (msg.deal) {
          currentRoomDeal.value = msg.deal;
          if (lastSceneReconnectSnapshot.value && lastSceneReconnectSnapshot.value.deal?.dealId !== msg.deal.dealId) {
            lastSceneReconnectSnapshot.value = null;
          }
        }

        if (msg.assignedPlayerId) {
          myAssignedPlayerId.value = msg.assignedPlayerId;
        }
        if (typeof msg.assignedSeat === 'number' && msg.assignedSeat >= 0) {
          myAssignedSeat.value = msg.assignedSeat;
        } else if (matchedRoomSelf) {
          myAssignedPlayerId.value = matchedRoomSelf.id;
          if (typeof matchedRoomSelf.seat === 'number') {
            myAssignedSeat.value = matchedRoomSelf.seat;
          }
        }

          hasSelectedScene.value = true;
          isPracticeMode.value = false;
          currentTheme.value = getGameTheme(activeGameType.value);
          saveActiveGameLock(activeRoomId.value, activeGameType.value, activeSceneMode.value, msg.deal);

          // 注册或更新本地 rooms 数组，确保 activeRoom 计算属性指向正确的联机房间
          if (msg.roomId) {
            const resolvedGameType = (activeGameType.value || msg.gameType || 'yansan') as GameType;
            const matchRoom = rooms.value.find((r) => r.id === msg.roomId);
            if (!matchRoom) {
              rooms.value.unshift({
                id: msg.roomId,
                title: `${getSceneDisplayName(resolvedGameType, activeSceneMode.value)} · 纯真人争霸局`,
                gameType: resolvedGameType,
                status: msg.status || 'playing',
                players: msg.players || [],
                spectators: 0,
                turnSeat: msg.deal?.starterSeat ?? 0,
                moveCount: 0,
                deal: msg.deal,
                modeLabel: `${getSceneDisplayName(resolvedGameType, activeSceneMode.value)} · 实时对决`,
                chat: [],
                boardState: msg.boardState || null,
              } as any);
            } else {
              matchRoom.status = msg.status || 'playing';
              if (msg.deal) matchRoom.deal = msg.deal;
              if (msg.players) matchRoom.players = msg.players;
              if (msg.boardState !== undefined) matchRoom.boardState = msg.boardState;
            }
          }

          if (currentView.value !== 'arena') {
            currentView.value = 'arena';
            soundFX.playVictory?.();
          }
      } else if (msg.type === 'game_deal') {
        if (msg.deal) {
          currentRoomDeal.value = msg.deal;
          lastSceneReconnectSnapshot.value = null;
        }
      } else if (msg.type === 'room_created') {
        rooms.value = msg.rooms || [];
        if (msg.room?.id) {
          activeRoomId.value = msg.room.id;
          activeGameType.value = msg.room.gameType;
          currentTheme.value = getGameTheme(msg.room.gameType);
        }
      } else if (msg.type === 'room_create_rejected') {
        triggerSpeechBubble(`⚠️ ${msg.error || '创建房间失败，请检查登录状态'}`);
      } else if (msg.type === 'room_join_ack') {
        if (Array.isArray(msg.rooms)) {
          rooms.value = msg.rooms;
        }
        if (msg.room?.id) {
          activeRoomId.value = msg.room.id;
          if (msg.room.gameType) activeGameType.value = msg.room.gameType;
          if (Array.isArray(msg.room.players)) {
            currentWaitingRoomPlayers.value = msg.room.players;
          }
        }
      } else if (msg.type === 'room_dissolved') {
        if (isPracticeMode.value) return;
        if (msg.roomId) {
          rooms.value = rooms.value.filter((r) => r.id !== msg.roomId);
          try {
            localStorage.removeItem(`mahjong_table_snapshot_${msg.roomId}`);
          } catch {}
        }
        const isMyRoom = !msg.roomId || msg.roomId === activeRoomId.value;
        const isSameWaitingScene = Boolean(
          currentView.value === 'chatroom' &&
          hasSelectedScene.value &&
          msg.gameType === activeGameType.value &&
          msg.sceneMode === activeSceneMode.value &&
          !activeRoomId.value
        );
        if (isMyRoom || isSameWaitingScene) {
          lastSceneReconnectSnapshot.value = null;
          clearActiveGameLock();
          activeRoomId.value = '';
          activeGameType.value = '';
          activeSceneMode.value = '';
          hasSelectedScene.value = false;
          currentWaitingRoomPlayers.value = [];
          currentRoomDeal.value = null;
          myAssignedPlayerId.value = '';
          myAssignedSeat.value = null;
          currentView.value = 'lobby';
          notifyPresence('lobby', '');
          triggerSpeechBubble(`⏱️ ${msg.message || '房间超过20分钟未开始游戏，已自动解散'}`);
        }
      } else if (msg.type === 'reconnect_ack') {
        if (msg.failed && msg.reason === 'room_not_found') {
          if (msg.roomId) {
            rooms.value = rooms.value.filter((r) => r.id !== msg.roomId);
          }
          if (activeRoomId.value && (!msg.roomId || msg.roomId === activeRoomId.value)) {
            returnToLobby(true);
            triggerSpeechBubble('⏱️ 当前房间已超时解散或不存在，已自动返回大厅');
          }
          return;
        }
        if (msg.room) {
          const idx = rooms.value.findIndex((r) => r.id === msg.room.id);
          if (idx !== -1) {
            rooms.value[idx] = msg.room;
          } else {
            rooms.value.push(msg.room);
          }
          if (msg.boardState && activeRoom.value) {
            activeRoom.value.boardState = msg.boardState;
          }
        }
      } else if (msg.type === 'game_event') {
        if (msg.boardState && activeRoom.value && activeRoom.value.id === msg.roomId) {
          activeRoom.value.boardState = msg.boardState;
        }
      } else if (msg.type === 'settlement_timeout') {
        if (isPracticeMode.value) return;
        const isTargetRoom = !msg.roomId || !activeRoomId.value || msg.roomId === activeRoomId.value;
        const myIds = [myAssignedPlayerId.value, userProfile.id].filter(Boolean);
        const isTimedOutMe =
          !Array.isArray(msg.timedOutPlayerIds) ||
          msg.timedOutPlayerIds.length === 0 ||
          myIds.some((id) => msg.timedOutPlayerIds.includes(id));
        if (isTargetRoom && isTimedOutMe && currentView.value === 'arena') {
          if (msg.roomId) {
            try {
              localStorage.removeItem(`mahjong_table_snapshot_${msg.roomId}`);
            } catch {}
          }
          returnToLobby(true);
          triggerSpeechBubble(`⏱️ ${msg.message || '结算超时未点击继续下一局，已自动返回大厅'}`);
        }
      } else if (msg.type === 'chat_broadcast') {
        if (activeRoom.value) {
          activeRoom.value.chat.push(msg.message);
        }
        const isMyOwnVoice = msg.message?.senderId
          ? msg.message.senderId === userProfile.id
          : Boolean(msg.message?.sender && msg.message.sender === userProfile.name);
        const voiceSrc = resolveVoicePlayUrl(msg.message?.audioUrl || msg.message?.audio);
        if (voiceSrc) {
          // 发送者本人无需二次播放自己录制的语音，仅牌桌内其他牌友收听
          if (!isMyOwnVoice) {
            playVoiceBroadcast(voiceSrc, msg.message.sender, msg.message.duration || 1);
          }
        } else if (msg.message.voice && msg.message.text) {
          if (!isMyOwnVoice) {
            soundFX.speakVoice(msg.message.text);
          }
        }
        if (msg.message.text) {
          recentVoicedHistory.unshift({
            id: `vh-${Date.now()}-${Math.random()}`,
            text: msg.message.text,
            sender: msg.message.sender || '牌友',
            timestamp: new Date().toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit', second: '2-digit' }),
            isSelf: isMyOwnVoice,
          });
          if (recentVoicedHistory.length > 40) recentVoicedHistory.pop();
        }
        addDanmaku(msg.message.sender, msg.message.avatar || '👤', msg.message.text, msg.message.prop);
        triggerSpeechBubble(`${msg.message.sender}: ${msg.message.text}`);
      } else if (msg.type === 'user_coins_updated') {
        const cleanUserPhone = String(userProfile.phone || '').trim().replace(/\D/g, '');
        const cleanMsgPhone = String(msg.phone || '').trim().replace(/\D/g, '');
        const hasExactUserId = Boolean(msg.userId);
        const isMatch = hasExactUserId
          ? (msg.userId === userProfile.id || (myAssignedPlayerId.value && msg.userId === myAssignedPlayerId.value))
          : ((cleanUserPhone && cleanMsgPhone && cleanUserPhone === cleanMsgPhone) ||
             (msg.username && msg.username === userProfile.username));
        if (isMatch) {
          const delta = typeof msg.delta === 'number' ? msg.delta : (msg.coins - userProfile.coins);
          userProfile.coins = msg.coins;
          if (msg.rating) userProfile.rating = msg.rating;
          if (msg.level) userProfile.level = msg.level;
          saveLocalProfile(userProfile);
          if (msg.source === 'match_settlement') {
            const entry = { coins: msg.coins, delta, ts: Date.now() };
            if (msg.roomId) serverSettledRooms.set(msg.roomId, entry);
            serverSettledRooms.set('last', entry);
            if (serverSettledRooms.size > 25) {
              const firstKey = serverSettledRooms.keys().next().value;
              if (firstKey) serverSettledRooms.delete(firstKey);
            }
          } else if (msg.source === 'booking_0600_settlement') {
            recordPointsTx(
              delta >= 0 ? 'game_win' : 'game_loss',
              `🌅 十三张预约专列 06:00 结算 (第${msg.carriageNumber || 1}车厢·${msg.settledTablesCount || 0}桌)`,
              delta,
              userProfile.coins,
              userProfile.phone || userProfile.id
            );
            soundFX.playCoinShower();
            triggerSpeechBubble(`🌅 十三张预约场 06:00 结算已入账：${delta >= 0 ? '+' : ''}${delta} 分（余额 ${msg.coins.toLocaleString()} 分）`);
          } else {
            recordPointsTx(
              delta >= 0 ? 'admin_grant' : 'admin_deduct',
              `钱庄系统/Bot筹码调配 (${delta >= 0 ? '+' : ''}${delta})`,
              delta,
              userProfile.coins
            );
            soundFX.playCoinShower();
            triggerSpeechBubble(`🪙 钱庄筹码已更新为 ${msg.coins.toLocaleString()} 分 (${delta >= 0 ? '+' : ''}${delta})`);
          }
        }
      } else if (msg.type === 'booking_0600_settled') {
        if (msg.userId && (msg.userId === userProfile.id || (myAssignedPlayerId.value && msg.userId === myAssignedPlayerId.value))) {
          fetchFreshProfile();
        }
      } else if (msg.type === 'all_users_coins_updated') {
        fetchFreshProfile();
        soundFX.playCoinShower();
      }
    } catch {}
  };

  socket.onerror = () => {
    if (socket !== ws) return;
    addPacketLog('IN', 'WS_ERROR');
    if (socket.readyState === WebSocket.CLOSED || socket.readyState === WebSocket.CLOSING) {
      isWsConnecting.value = false;
      wsInitGraceActive.value = false;
      wsConnected.value = false;
      ws = null;
      wsRef.value = null;
      clearWsWatchdogs();
      startReconnectCountdown();
    }
  };

  socket.onclose = () => {
    if (socket !== ws) return;
    clearWsWatchdogs();
    wsInitGraceActive.value = false;
    isWsConnecting.value = false;
    wsConnected.value = false;
    wsRef.value = null;
    ws = null;
    addPacketLog('IN', 'WS_DISCONNECTED');
    startReconnectCountdown();
  };
}

function sendPing() {
  const now = Date.now();
  const timerGap = now - lastHeartbeatTickTs;
  lastHeartbeatTickTs = now;

  // Termux 进程休眠唤醒或系统挂起导致 JS 定时器大幅跳变 (>15s)，主动执行唤醒探活检测
  if (timerGap > 15000 && typeof document !== 'undefined' && document.visibilityState === 'visible') {
    verifyConnectionOnWake('timer_gap');
    return;
  }

  if (ws && ws.readyState === WebSocket.OPEN) {
    // 判定半开死连接 (Half-Open Zombie TCP): 发送 PING 超过 12s 未收到任何服务器响应或 PONG
    if (awaitingPongSince > 0 && now - awaitingPongSince > 12000 && now - lastWsActivityTs > 12000) {
      addPacketLog('OUT', 'WS_ZOMBIE_RECONNECT');
      connectWs(true);
      return;
    }
    try {
      ws.send(JSON.stringify({ type: 'ping', clientTs: now }));
      if (!awaitingPongSince) awaitingPongSince = now;
      addPacketLog('OUT', 'PING');
    } catch {
      connectWs(true);
    }
  } else if (!ws || ws.readyState === WebSocket.CLOSED) {
    if (!isWsConnecting.value && !reconnectInterval && isOnline.value) {
      startReconnectCountdown();
    }
  }
}

function addDanmaku(sender: string, avatar: string, text: string, prop?: string) {
  if (!danmakuEnabled.value) return;
  const colors = ['#F59E0B', '#10B981', '#3B82F6', '#EC4899', '#A855F7', '#F97316'];
  const color = colors[Math.floor(Math.random() * colors.length)];
  const top = Math.floor(12 + Math.random() * 68);
  const duration = 6.5 + Math.random() * 4;
  const dm = {
    id: `dm-${Date.now()}-${Math.random()}`,
    sender,
    avatar: avatar || '🏮',
    text,
    prop,
    color,
    top,
    duration,
  };
  danmakuItems.push(dm);
  setTimeout(() => {
    const idx = danmakuItems.findIndex((d) => d.id === dm.id);
    if (idx !== -1) danmakuItems.splice(idx, 1);
  }, duration * 1000 + 400);
}

function triggerFloatingProp(sender: string, icon: string) {
  const id = `${Date.now()}-${Math.random()}`;
  const x = Math.floor(20 + Math.random() * 55);
  const y = Math.floor(25 + Math.random() * 40);
  floatingProps.push({ id, sender, icon, x, y });
  setTimeout(() => {
    const idx = floatingProps.findIndex((p) => p.id === id);
    if (idx !== -1) floatingProps.splice(idx, 1);
  }, 2600);
}

function triggerSpeechBubble(text: string) {
  activeSpeechBubble.value = text;
  if (speechTimer) clearTimeout(speechTimer);
  speechTimer = setTimeout(() => {
    activeSpeechBubble.value = '';
  }, 3500);
}

function sendChat() {
  const text = chatInput.value.trim();
  if (!text) return;
  sendQuickPhrase(text);
  chatInput.value = '';
}

function previewPhraseVoice(phrase: string) {
  soundFX.playTap();
  soundFX.speakVoice(phrase);
}

function sendCustomVoicePhrase() {
  const text = customVoiceInput.value.trim();
  if (!text) return;
  sendQuickPhrase(text);
  customVoiceInput.value = '';
}

function sendQuickPhrase(phrase: string) {
  if (!phrase || !phrase.trim()) return;
  const cleanText = phrase.trim();

  // 记录到本地对白实录
  recentVoicedHistory.unshift({
    id: `vh-${Date.now()}-${Math.random()}`,
    text: cleanText,
    sender: userProfile.name,
    timestamp: new Date().toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit', second: '2-digit' }),
    isSelf: true,
  });
  if (recentVoicedHistory.length > 40) recentVoicedHistory.pop();

  // 若处于联机房间，向房间内所有牌友广播台词语音与弹幕
  if (activeRoom.value && ws && ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify({
      type: 'game_chat',
      roomId: activeRoom.value.id,
      sender: userProfile.name,
      senderId: userProfile.id,
      avatar: userProfile.avatar,
      text: cleanText,
      voice: true,
    }));
    addPacketLog('OUT', `VOICE: ${cleanText.slice(0, 10)}`);
  }

  // 本地即时发音、飞屏弹幕与桌面气泡
  soundFX.speakVoice(cleanText);
  addDanmaku(userProfile.name, userProfile.avatar, cleanText);
  triggerSpeechBubble(`${userProfile.name}: ${cleanText}`);
  soundFX.playTap();
}

function sendCategorizedPhrase(phrase: string) {
  sendQuickPhrase(phrase);
}

// Table Top Banner Voice Recording & Broadcast Engine
// ==========================================
async function acquireMicrophoneMediaStream(): Promise<MediaStream> {
  // 1. 优先使用现代标准的 navigator.mediaDevices.getUserMedia (支持降噪与增益)
  if (navigator?.mediaDevices?.getUserMedia) {
    try {
      return await navigator.mediaDevices.getUserMedia({
        audio: {
          echoCancellation: true,
          noiseSuppression: true,
          autoGainControl: true,
        },
      });
    } catch (e1) {
      console.warn('Advanced constraints not supported, fallback to basic audio: true', e1);
      return await navigator.mediaDevices.getUserMedia({ audio: true });
    }
  }

  // 2. 兼容较旧系统或部分安卓机型 WebView 的前缀方法
  const legacyGetUserMedia =
    (navigator as any).getUserMedia ||
    (navigator as any).webkitGetUserMedia ||
    (navigator as any).mozGetUserMedia ||
    (navigator as any).msGetUserMedia;

  if (legacyGetUserMedia) {
    return new Promise((resolve, reject) => {
      legacyGetUserMedia.call(navigator, { audio: true }, resolve, reject);
    });
  }

  throw new Error('当前系统 WebView 或浏览器环境不支持录音功能');
}

async function startVoiceRecording() {
  if (isRecordingVoice.value) return;
  micErrorTip.value = '';
  try {
    const stream = await acquireMicrophoneMediaStream();
    voiceStream = stream;

    // Web Audio API 前级放大 + 动态压缩：增强人声响度 3.5 倍，同时防止近麦爆音
    let recordStream: MediaStream = stream;
    try {
      const AudioContextClass = window.AudioContext || (window as any).webkitAudioContext;
      if (AudioContextClass) {
        const actx = new AudioContextClass();
        if (actx.state === 'suspended') {
          await actx.resume().catch(() => {});
        }
        recordingAudioCtx = actx;
        const sourceNode = actx.createMediaStreamSource(stream);
        const gainNode = actx.createGain();
        gainNode.gain.value = 3.5; // 350% 录音增益放大

        const compressor = actx.createDynamicsCompressor();
        compressor.threshold.setValueAtTime(-24, actx.currentTime);
        compressor.knee.setValueAtTime(30, actx.currentTime);
        compressor.ratio.setValueAtTime(12, actx.currentTime);
        compressor.attack.setValueAtTime(0.003, actx.currentTime);
        compressor.release.setValueAtTime(0.25, actx.currentTime);

        sourceNode.connect(gainNode);
        gainNode.connect(compressor);

        const destNode = actx.createMediaStreamDestination();
        compressor.connect(destNode);
        if (destNode.stream && destNode.stream.getAudioTracks().length > 0) {
          recordStream = destNode.stream;
        }
      }
    } catch (e) {
      console.warn('AudioContext recording boost fallback:', e);
      recordStream = stream;
    }

    let recorder: MediaRecorder;
    try {
      let mimeType = '';
      if (typeof MediaRecorder !== 'undefined') {
        const candidates = [
          'audio/webm;codecs=opus',
          'audio/webm',
          'audio/mp4',
          'audio/aac',
          'audio/ogg;codecs=opus',
          'audio/ogg',
        ];
        for (const c of candidates) {
          if (MediaRecorder.isTypeSupported(c)) {
            mimeType = c;
            break;
          }
        }
      }
      recorder = mimeType ? new MediaRecorder(recordStream, { mimeType }) : new MediaRecorder(recordStream);
    } catch (mrErr) {
      console.warn('MediaRecorder with mimeType failed, fallback to default:', mrErr);
      recorder = new MediaRecorder(recordStream);
    }

    voiceRecorder = recorder;
    voiceChunks = [];
    voiceRecorder.ondataavailable = (e: any) => {
      if (e.data && e.data.size > 0) {
        voiceChunks.push(e.data);
      }
    };

    voiceRecorder.start(250);
    isRecordingVoice.value = true;
    recordingSeconds.value = 0;
    // 开始录音时立即暂停出牌语音播报，避免出牌语音被录音麦克风录入产生杂音
    soundFX.startVoiceChatRecording();
    soundFX.playTap();

    if (recordingInterval) clearInterval(recordingInterval);
    recordingInterval = window.setInterval(() => {
      recordingSeconds.value += 1;
      if (recordingSeconds.value >= 20) {
        // 录音20秒未点击发送语音，自动发送！
        stopAndSendVoiceRecording();
      }
    }, 1000);
  } catch (err: any) {
    console.warn('Microphone access denied:', err);
    isRecordingVoice.value = false;
    soundFX.stopVoiceChatRecording();
    const errorMsg = String(err?.message || err);
    if (errorMsg.includes('Permission') || errorMsg.includes('denied') || errorMsg.includes('NotAllowedError')) {
      micErrorTip.value = '麦克风权限未开启，请在系统设置允许录音权限';
      triggerSpeechBubble('⚠️ 麦克风权限已被拒绝，请在手机系统应用管理中开启录音权限');
    } else {
      micErrorTip.value = '麦克风启动失败，请检查录音设置';
      triggerSpeechBubble('⚠️ 麦克风无法访问：' + (errorMsg.slice(0, 35) || '请检查录音权限'));
    }
    if (micErrorTimer) clearTimeout(micErrorTimer);
    micErrorTimer = setTimeout(() => {
      micErrorTip.value = '';
    }, 6000);
    soundFX.playTap();
  }
}

function stopAndSendVoiceRecording() {
  if (!isRecordingVoice.value || !voiceRecorder) return;
  if (recordingInterval) {
    clearInterval(recordingInterval);
    recordingInterval = null;
  }
  const duration = Math.max(1, recordingSeconds.value);
  isRecordingVoice.value = false;
  recordingSeconds.value = 0;
  // 录音结束，恢复出牌语音播报
  soundFX.stopVoiceChatRecording();

  const activeRecorder = voiceRecorder;
  voiceRecorder = null;

  activeRecorder.onstop = () => {
    try {
      if (voiceStream) {
        voiceStream.getTracks().forEach((track: any) => track.stop());
        voiceStream = null;
      }
      if (recordingAudioCtx) {
        try {
          recordingAudioCtx.close();
        } catch {}
        recordingAudioCtx = null;
      }
      if (voiceChunks.length === 0) return;
      const mime = activeRecorder?.mimeType || 'audio/webm';
      const audioBlob = new Blob(voiceChunks, { type: mime });
      voiceChunks = [];

      void uploadVoiceBlob(audioBlob).then((uploaded) => {
        if (uploaded.audioUrl || uploaded.audio) {
          sendVoiceBroadcastMessage(uploaded, duration);
        }
      });
    } catch {}
  };

  try {
    activeRecorder.stop();
  } catch {}
  soundFX.playTap();
}

function cancelVoiceRecording() {
  if (recordingInterval) {
    clearInterval(recordingInterval);
    recordingInterval = null;
  }
  isRecordingVoice.value = false;
  recordingSeconds.value = 0;
  soundFX.stopVoiceChatRecording();
  if (voiceRecorder) {
    try {
      voiceRecorder.onstop = null;
      voiceRecorder.stop();
    } catch {}
    voiceRecorder = null;
  }
  if (voiceStream) {
    try {
      voiceStream.getTracks().forEach((track: any) => track.stop());
    } catch {}
    voiceStream = null;
  }
  if (recordingAudioCtx) {
    try {
      recordingAudioCtx.close();
    } catch {}
    recordingAudioCtx = null;
  }
  voiceChunks = [];
  triggerSpeechBubble('已取消本次录音');
  soundFX.playTap();
}

function sendVoiceBroadcastMessage(voicePayload: { audioUrl?: string; audio?: string }, duration: number) {
  const roomId = activeRoomId.value;
  if (ws && ws.readyState === WebSocket.OPEN && roomId) {
    ws.send(
      JSON.stringify({
        type: 'game_chat',
        roomId,
        sender: userProfile.name || '牌友',
        senderId: userProfile.id,
        avatar: userProfile.avatar || '👤',
        text: `🎤 [牌桌实时语音 ${duration}s]`,
        voice: true,
        audioUrl: voicePayload.audioUrl,
        audio: voicePayload.audio,
        duration,
      })
    );
    addPacketLog('OUT', `VOICE_MSG: ${duration}s`);
  } else {
    const localUrl = resolveVoicePlayUrl(voicePayload.audioUrl || voicePayload.audio);
    if (localUrl) {
      playVoiceBroadcast(localUrl, userProfile.name || '我', duration);
    }
  }
}

function playVoiceBroadcast(audioUrl: string, sender: string, duration = 2) {
  try {
    if (activePlayingAudio) {
      try {
        activePlayingAudio.pause();
      } catch {}
      activePlayingAudio = null;
    }
    // 播放其他玩家语音时，立即暂停出牌语音播报，确保玩家能听清语音消息
    soundFX.startVoiceChatPlayback();

    const audio = new Audio();
    if (!audioUrl.startsWith('data:') && !audioUrl.startsWith('blob:')) {
      audio.crossOrigin = 'anonymous';
    }
    audio.src = audioUrl;
    audio.volume = 1.0;
    activePlayingAudio = audio;
    activePlayingVoice.value = {
      sender,
      duration: Math.max(1, duration),
    };

    // 播放端复用单一 Web Audio API 上下文提供响度提升，避免频繁创建导致浏览器上限耗尽
    try {
      const AudioContextClass = window.AudioContext || (window as any).webkitAudioContext;
      if (AudioContextClass) {
        if (!sharedVoicePlayCtx || sharedVoicePlayCtx.state === 'closed') {
          sharedVoicePlayCtx = new AudioContextClass();
        }
        if (sharedVoicePlayCtx.state === 'suspended') {
          sharedVoicePlayCtx.resume().catch(() => {});
        }
        const source = sharedVoicePlayCtx.createMediaElementSource(audio);
        const gainNode = sharedVoicePlayCtx.createGain();
        gainNode.gain.value = 2.5; // 250% 播放端响度增强
        source.connect(gainNode);
        gainNode.connect(sharedVoicePlayCtx.destination);
      }
    } catch (e) {
      console.warn('Playback WebAudio gain boost fallback to native audio:', e);
    }

    let hasEnded = false;
    const finishPlayback = () => {
      if (!hasEnded) {
        hasEnded = true;
        soundFX.stopVoiceChatPlayback();
      }
    };

    audio.onended = () => {
      activePlayingVoice.value = null;
      activePlayingAudio = null;
      finishPlayback();
    };
    audio.onerror = () => {
      activePlayingVoice.value = null;
      activePlayingAudio = null;
      finishPlayback();
    };
    audio.play().catch((err) => {
      console.warn('Voice auto-play policy:', err);
      finishPlayback();
    });
  } catch {
    soundFX.stopVoiceChatPlayback();
  }
}

let lastSettledMatchKey = '';
let lastSettledMatchTime = 0;

function onGameMove(payload: any) {
  const currentRoomIdVal = activeRoomId.value || activeRoom.value?.id;

  // 1. 严格过滤非本家出牌广播与内部防回环：避免其他客户端或内部动画回调将远端事件反向广播回 WebSocket 导致死循环
  const matchedPlayer = findSelfInRoomPlayers(currentWaitingRoomPlayers.value);
  const selfSeat = myAssignedSeat.value !== null
    ? myAssignedSeat.value
    : (typeof matchedPlayer?.seat === 'number' ? matchedPlayer.seat : 0);

  // 若该动作为远端动作、已跳过标记、或席位与当前客户端自身席位不一致，坚决不向服务器回传
  const isSelfMove = typeof payload?.seat !== 'number' || payload.seat === selfSeat;
  const shouldSkipWs = payload?.isRemote || payload?.skipWs || !isSelfMove;

  // 烟三与麻将游戏自身在出牌/碰杠/摸牌时已直接通过 props.ws 发送走子报文，此处若为中间走子(winner为null)则无需二次补发
  const isDirectMidMove = (activeGameType.value === 'yansan' || activeGameType.value === 'mahjong') && (payload?.winner === null || payload?.winner === undefined);

  if (!shouldSkipWs && !isDirectMidMove && ws && ws.readyState === WebSocket.OPEN && currentRoomIdVal) {
    ws.send(JSON.stringify({
      type: 'game_move',
      roomId: currentRoomIdVal,
      seat: selfSeat,
      payload: {
        ...payload,
        seat: selfSeat,
      },
      event: {
        ...payload,
        seat: selfSeat,
      }
    }));
    addPacketLog('OUT', `MOVE: seat ${selfSeat}`);
  }

  // Handle outcome
  const currentGameType = activeGameType.value;
  if (currentGameType && payload && payload.winner !== undefined && payload.winner !== null) {
    const roundKey = `${currentGameType}_${currentRoomIdVal || 'local'}_${payload.finishedSeats?.join('-') || payload.winner}_${payload.allianceScoreResult?.summary || payload.rewardCoins || ''}`;
    const now = Date.now();
    if (lastSettledMatchKey === roundKey && now - lastSettledMatchTime < 3500) {
      console.warn('🛡️ [全局对局结算防重] 3.5秒内已处理过本局结算，防止重复结算与多次扣减积分');
      return;
    }
    lastSettledMatchKey = roundKey;
    lastSettledMatchTime = now;

    const { isWin, isTie, scorePoints, coinsDelta, ratingDelta } =
      calculateGameSettlement(currentGameType, payload);

    // 专属输赢分语音播报（仅玩家本地设备能够听到，试玩演练模式也播报给玩家提供完整局内反馈）
    soundFX.speakScoreResult(scorePoints, isWin, isTie);

    // 【单机试玩模拟对局结算】：人机试玩模式仅模拟真实场景供玩家演练推演，坚决不写入玩家的真实积分与钱庄筹码资产
    if (isPracticeMode.value) {
      console.info('[人机试玩模式] 对局结束，模拟结算已完成（按规则不写入玩家真实积分）：', {
        simulatedCoinsDelta: coinsDelta,
        scorePoints,
        gameType: currentGameType,
      });
      return;
    }

    lastClientMatchSettleTs = Date.now();
    const srv = (currentRoomIdVal ? serverSettledRooms.get(currentRoomIdVal) : null) || serverSettledRooms.get('last');
    const hasFreshServerSettle = Boolean(srv && Date.now() - srv.ts < 12000);
    const resolvedDelta = hasFreshServerSettle && srv && typeof srv.delta === 'number' ? srv.delta : coinsDelta;
    if (hasFreshServerSettle && srv) {
      userProfile.coins = srv.coins;
      if (currentRoomIdVal) serverSettledRooms.delete(currentRoomIdVal);
      serverSettledRooms.delete('last');
    } else {
      userProfile.coins = Math.max(0, userProfile.coins + coinsDelta);
    }
    userProfile.rating = Math.max(1000, userProfile.rating + ratingDelta);
    userProfile.level = Math.max(1, Math.min(10, Math.floor(userProfile.rating / 500)));

    if (!userProfile.stats[currentGameType]) {
      userProfile.stats[currentGameType] = { played: 0, won: 0, highestScore: 0 };
    }
    const stat = userProfile.stats[currentGameType]!;
    stat.played += 1;
    if (isWin) {
      stat.won += 1;
      stat.highestScore = Math.max(stat.highestScore, Math.abs(resolvedDelta));
    }

    recordPointsTx(
      resolvedDelta >= 0 ? 'game_win' : 'game_loss',
      `${getGameName(currentGameType)}对局结算`,
      resolvedDelta,
      userProfile.coins,
      userProfile.phone || userProfile.id
    );

    if (activeRoom.value) {
      activeRoom.value.status = 'finished';
      if (activeRoom.value.boardState) {
        activeRoom.value.boardState.phase = 'ended';
      }
    }
    saveLocalProfile(userProfile);
    syncAndCheckProfile();
  }
}

async function syncAndCheckProfile() {
  const res = await syncWithServer(userProfile, []);
  if (res && res.notFound) {
    const guest = resetToDefaultGuestProfile();
    Object.assign(userProfile, guest);
    showAuthModal.value = true;
  }
}

async function fetchFreshProfile() {
  if (userProfile.isLoggedIn && userProfile.id && userProfile.sessionToken) {
    const controller = typeof AbortController !== 'undefined' ? new AbortController() : null;
    const timeoutId = controller ? setTimeout(() => controller.abort(), 8000) : null;
    try {
      const base = getApiBaseUrl();
      const res = await fetch(`${base}/api/auth/check-session`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ userId: userProfile.id, sessionToken: userProfile.sessionToken }),
        signal: controller?.signal,
      });
      if (res.ok) {
        httpConnected.value = true;
      } else {
        httpConnected.value = false;
      }
      const data = await res.json();
      if (data.success && data.sessionExpired) {
        const guest = resetToDefaultGuestProfile();
        Object.assign(userProfile, guest);
        showAuthModal.value = true;
        soundFX.playTap();
      } else if (data.success && typeof data.coins === 'number' && data.coins !== userProfile.coins) {
        const diff = data.coins - userProfile.coins;
        userProfile.coins = data.coins;
        if (data.rating) userProfile.rating = data.rating;
        if (data.level) userProfile.level = data.level;
        saveLocalProfile(userProfile);
        if (Date.now() - lastClientMatchSettleTs >= 15000) {
          recordPointsTx(
            diff >= 0 ? 'admin_grant' : 'admin_deduct',
            `钱庄同步筹码 (${diff >= 0 ? '+' : ''}${diff})`,
            diff,
            userProfile.coins,
            userProfile.phone || userProfile.id
          );
        }
      }
    } catch {
      httpConnected.value = false;
    } finally {
      if (timeoutId) clearTimeout(timeoutId);
    }
  }
}

function openPointsModal() {
  showPointsModal.value = true;
  soundFX.playTap();
  fetchFreshProfile();
}

function onGameRestart() {
  soundFX.playTap();
  if (isPracticeMode.value) {
    // 试玩/人机模式：各端组件已在本地独立重开并现场洗牌，严禁向联机 WebSocket 服务端发送重开房间信令
    return;
  }
  if (ws && ws.readyState === WebSocket.OPEN && activeRoomId.value) {
    try {
      ws.send(JSON.stringify({
        type: 'room_restart',
        roomId: activeRoomId.value,
        gameType: activeGameType.value,
        sceneMode: activeSceneMode.value,
        playerId: myAssignedPlayerId.value || userProfile.id || 'P-me',
        playerName: userProfile.name,
      }));
    } catch {}
  }
}

function onUpdateProfile(p: UserProfile) {
  Object.assign(userProfile, p);
  setAuthToken(userProfile.sessionToken || '');
  saveLocalProfile(userProfile);
  notifyPresence(activeGameType.value || 'lobby', activeSceneMode.value || '');
  syncAndCheckProfile();
}

function toggleSound() {
  soundOn.value = !soundOn.value;
  soundFX.setEnabled(soundOn.value);
  if (!soundOn.value) {
    if (activePlayingAudio) {
      try {
        activePlayingAudio.pause();
      } catch {}
      activePlayingAudio = null;
    }
    activePlayingVoice.value = null;
    soundFX.stopVoiceChatPlayback();
  } else {
    soundFX.playTap();
  }
}

let wsInitGraceTimer: any = null;

function verifyConnectionOnWake(reason = 'wake') {
  const now = Date.now();
  if (now - lastWakeCheckTs < 1200 && reason === 'focus') return;
  lastWakeCheckTs = now;
  reconnectAttempts = 0;

  if (typeof navigator !== 'undefined' && typeof navigator.onLine === 'boolean') {
    isOnline.value = navigator.onLine;
  }

  if (!ws || ws.readyState === WebSocket.CLOSED || ws.readyState === WebSocket.CLOSING) {
    addPacketLog('OUT', `WAKE_RECONNECT_${reason.toUpperCase()}`);
    connectWs(true);
    return;
  }

  if (ws.readyState === WebSocket.CONNECTING) {
    if (now - lastWsConnectStartTs > 5000) {
      connectWs(true);
    }
    return;
  }

  // WebSocket 仍处于 OPEN 状态时，Termux 休眠/切换后台常导致半开 TCP 死连接，立即发送探活 PING 并限定 2.5s 内响应
  try {
    ws.send(JSON.stringify({ type: 'ping', clientTs: now }));
    if (!awaitingPongSince) awaitingPongSince = now;
    if (wakeProbeTimer) clearTimeout(wakeProbeTimer);
    wakeProbeTimer = setTimeout(() => {
      wakeProbeTimer = null;
      if (ws && ws.readyState === WebSocket.OPEN && awaitingPongSince > 0) {
        addPacketLog('OUT', 'WAKE_PROBE_TIMEOUT_RECONNECT');
        connectWs(true);
      }
    }, 2500);
    syncActiveStateAfterReconnect(true);
  } catch {
    connectWs(true);
  }
}

function onVisibilityChange() {
  if (typeof document !== 'undefined' && document.visibilityState === 'visible') {
    verifyConnectionOnWake('visibility');
  }
}

function onPageShowWake(e: PageTransitionEvent) {
  if (e?.persisted || (typeof document !== 'undefined' && document.visibilityState === 'visible')) {
    verifyConnectionOnWake('pageshow');
  }
}

function onWindowFocusWake() {
  if (typeof document === 'undefined' || document.visibilityState === 'visible') {
    verifyConnectionOnWake('focus');
  }
}

function onCapacitorResume() {
  verifyConnectionOnWake('resume');
}

function onBrowserOnline() {
  isOnline.value = true;
  reconnectAttempts = 0;
  clearReconnectTimer();
  verifyConnectionOnWake('online');
}

function onBrowserOffline() {
  isOnline.value = false;
  wsConnected.value = false;
  wsInitGraceActive.value = false;
}

onMounted(() => {
  // 校验是否存在对局锁定 (防止刷页面脱离牌局或结算页面)
  const existingLock = getActiveGameLock();
  if (existingLock) {
    activeRoomId.value = existingLock.roomId;
    activeGameType.value = existingLock.gameType;
    activeSceneMode.value = existingLock.sceneMode;
    if (existingLock.assignedPlayerId) {
      myAssignedPlayerId.value = existingLock.assignedPlayerId;
    }
    if (typeof existingLock.assignedSeat === 'number') {
      myAssignedSeat.value = existingLock.assignedSeat;
    }
    if (Array.isArray(existingLock.roomPlayers) && existingLock.roomPlayers.length > 0) {
      currentWaitingRoomPlayers.value = existingLock.roomPlayers;
    }
    hasSelectedScene.value = true;
    isPracticeMode.value = false;
    if (existingLock.gameType === 'yansan') activeYansanScene.value = existingLock.sceneMode as any;
    if (existingLock.gameType === 'shisanshui') activeShisanshuiScene.value = existingLock.sceneMode as any;
    if (existingLock.gameType === 'mahjong') activeMahjongScene.value = existingLock.sceneMode as any;
    currentTheme.value = getGameTheme(existingLock.gameType);
    if (existingLock.gameType !== 'mahjong' || hasUnexpiredSettledLocalSnapshot(existingLock)) {
      currentView.value = 'arena';
      console.log('🔒 [对局锁定恢复] 页面刷新重载，自动回到对局/结算页面！', existingLock);
    } else {
      // 麻将尚未确认局终或处于掉线待同步期，先等权威 scene_reconnect_ack 再直达结算或牌桌，绝不闪现假牌桌
      currentView.value = 'lobby';
      console.log('🔄 [对局锁定待校验] 页面刷新等待服务端权威状态同步...', existingLock);
    }
  }

  try {
    const savedRot = localStorage.getItem('app_screen_rotated_90');
    if (savedRot !== null) {
      isRotated90.value = savedRot === 'true';
    } else {
      isRotated90.value = true; // 默认横屏对战
    }
    if (typeof window !== 'undefined' && 'screen' in window && 'orientation' in window.screen) {
      (window.screen.orientation as any).lock?.('landscape').catch(() => {});
    }
    if (typeof window !== 'undefined') {
      const urlParams = new URLSearchParams(window.location.search);
      const autoGame = urlParams.get('auto_game') as GameType | null;
      const autoScene = urlParams.get('auto_scene');
      if (autoGame && autoScene) {
        activeGameType.value = autoGame;
        activeSceneMode.value = autoScene;
        if (autoGame === 'mahjong') activeMahjongScene.value = autoScene as any;
        if (autoGame === 'shisanshui') activeShisanshuiScene.value = autoScene as any;
        if (autoGame === 'yansan') activeYansanScene.value = autoScene as any;
        currentTheme.value = getGameTheme(autoGame);
        currentWaitingRoomPlayers.value = [];
        hasSelectedScene.value = true;
        currentView.value = 'chatroom';
      }
    }
  } catch {}
  wsInitGraceTimer = setTimeout(() => {
    wsInitGraceTimer = null;
    wsInitGraceActive.value = false;
  }, 1500);
  connectWs(false);
  pingInterval = setInterval(sendPing, 5000);
  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', onVisibilityChange);
    document.addEventListener('resume', onCapacitorResume);
  }
  if (typeof window !== 'undefined') {
    window.addEventListener('online', onBrowserOnline);
    window.addEventListener('offline', onBrowserOffline);
    window.addEventListener('pageshow', onPageShowWake);
    window.addEventListener('focus', onWindowFocusWake);
  }

  // Immediate check & balance refresh on initial mount
  fetchFreshProfile();
  let lastBgProfileSync = Date.now();
  sessionCheckInterval = setInterval(() => {
    if (typeof document !== 'undefined' && document.hidden) return;
    const now = Date.now();
    const minInterval = wsConnected.value ? 180000 : 20000;
    if (now - lastBgProfileSync >= minInterval) {
      lastBgProfileSync = now;
      fetchFreshProfile();
    }
  }, 20000);
});

onBeforeUnmount(() => {
  clearReconnectTimer();
  clearWsWatchdogs();
  if (wsInitGraceTimer) {
    clearTimeout(wsInitGraceTimer);
    wsInitGraceTimer = null;
  }
  if (pingInterval) clearInterval(pingInterval);
  if (sessionCheckInterval) clearInterval(sessionCheckInterval);
  if (speechTimer) clearTimeout(speechTimer);
  if (smoothReconnectTimer) {
    clearTimeout(smoothReconnectTimer);
    smoothReconnectTimer = null;
  }
  if (micErrorTimer) {
    clearTimeout(micErrorTimer);
    micErrorTimer = null;
  }
  if (recordingInterval) {
    clearInterval(recordingInterval);
    recordingInterval = null;
  }
  if (voiceRecorder) {
    try {
      voiceRecorder.onstop = null;
      voiceRecorder.stop();
    } catch {}
    voiceRecorder = null;
  }
  if (voiceStream) {
    try {
      voiceStream.getTracks().forEach((track: any) => track.stop());
    } catch {}
    voiceStream = null;
  }
  if (recordingAudioCtx) {
    try {
      recordingAudioCtx.close();
    } catch {}
    recordingAudioCtx = null;
  }
  if (sharedVoicePlayCtx) {
    try {
      sharedVoicePlayCtx.close();
    } catch {}
    sharedVoicePlayCtx = null;
  }
  if (activePlayingAudio) {
    try {
      activePlayingAudio.pause();
    } catch {}
    activePlayingAudio = null;
  }
  if (typeof document !== 'undefined') {
    document.removeEventListener('visibilitychange', onVisibilityChange);
    document.removeEventListener('resume', onCapacitorResume);
  }
  if (typeof window !== 'undefined') {
    window.removeEventListener('online', onBrowserOnline);
    window.removeEventListener('offline', onBrowserOffline);
    window.removeEventListener('pageshow', onPageShowWake);
    window.removeEventListener('focus', onWindowFocusWake);
  }
  if (ws) {
    try {
      ws.onopen = null;
      ws.onmessage = null;
      ws.onerror = null;
      ws.onclose = null;
      ws.close();
    } catch {}
    ws = null;
  }
  wsRef.value = null;
});
</script>

<style scoped>


.app-rotated-90 {
  position: fixed;
  top: 0;
  left: 0;
  width: 100dvh;
  height: 100dvw;
  transform-origin: 0 0;
  transform: rotate(90deg) translateY(-100%);
  overflow: hidden;
  display: flex;
  flex-direction: column;
  z-index: 10;
  box-sizing: border-box;
  padding-bottom: env(safe-area-inset-bottom, 0px);
}

.app-standard {
  min-height: 100dvh;
  width: 100%;
  display: flex;
  flex-direction: column;
  position: relative;
  box-sizing: border-box;
  padding-bottom: env(safe-area-inset-bottom, 0px);
}

.game-compact-card {
  perspective: 1000px;
  transform-style: preserve-3d;
}

.game-compact-card:hover {
  transform: translateY(-4px);
}

@keyframes slideLeft {
  from {
    transform: translateX(100%);
    opacity: 0;
  }
  to {
    transform: translateX(0);
    opacity: 1;
  }
}

.animate-slide-left {
  animation: slideLeft 0.25s cubic-bezier(0.16, 1, 0.3, 1) forwards;
}

@keyframes danmakuSlide {
  0% {
    transform: translateX(100vw);
  }
  100% {
    transform: translateX(-150%);
  }
}

.danmaku-item {
  animation-name: danmakuSlide;
  animation-timing-function: linear;
  animation-fill-mode: forwards;
}

@keyframes bounceOnce {
  0% {
    transform: translateY(-20px) scale(0.9);
    opacity: 0;
  }
  60% {
    transform: translateY(4px) scale(1.02);
    opacity: 1;
  }
  100% {
    transform: translateY(0) scale(1);
    opacity: 1;
  }
}

.animate-bounce-once {
  animation: bounceOnce 0.4s cubic-bezier(0.175, 0.885, 0.32, 1.275) forwards;
}

/* Scrollbar styling for Teahouse Dialogue Library */
.scrollbar-thin::-webkit-scrollbar {
  width: 4px;
  height: 4px;
}
.scrollbar-thin::-webkit-scrollbar-track {
  background: rgba(0, 0, 0, 0.3);
}
.scrollbar-thin::-webkit-scrollbar-thumb {
  background: rgba(180, 83, 9, 0.4);
  border-radius: 4px;
}
.scrollbar-thin::-webkit-scrollbar-thumb:hover {
  background: rgba(245, 158, 11, 0.6);
}
</style>
