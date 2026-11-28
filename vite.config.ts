import { defineConfig, type Plugin } from 'vite';
import vue from '@vitejs/plugin-vue';
import tailwindcss from '@tailwindcss/vite';
import path from 'path';
import fs from 'fs';
import net from 'net';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

function createGoProxyGuard(targetUrlStr: string) {
  let targetHost = '127.0.0.1';
  let targetPort = 3001;
  try {
    const parsed = new URL(targetUrlStr);
    targetHost = parsed.hostname || '127.0.0.1';
    targetPort = parsed.port
      ? parseInt(parsed.port, 10)
      : parsed.protocol === 'https:' || parsed.protocol === 'wss:'
        ? 443
        : 80;
  } catch {}

  let lastCheckedAt = 0;
  let lastReachable = false;
  let inFlightCheck: Promise<boolean> | null = null;

  const checkReachable = (): Promise<boolean> => {
    const now = Date.now();
    if (now - lastCheckedAt < 1500) {
      return Promise.resolve(lastReachable);
    }
    if (inFlightCheck) return inFlightCheck;

    inFlightCheck = new Promise<boolean>((resolve) => {
      const sock = net.createConnection({ host: targetHost, port: targetPort });
      let settled = false;
      const done = (ok: boolean) => {
        if (settled) return;
        settled = true;
        lastCheckedAt = Date.now();
        lastReachable = ok;
        inFlightCheck = null;
        try {
          sock.destroy();
        } catch {}
        resolve(ok);
      };
      sock.setTimeout(300);
      sock.once('connect', () => done(true));
      sock.once('timeout', () => done(false));
      sock.once('error', () => done(false));
    });
    return inFlightCheck;
  };

  return { checkReachable };
}

// Read .env files natively without Node runtime dependencies (.env -> ../.env -> ~/.env)
const envCandidates = [
  path.resolve(process.cwd(), '.env'),
  path.resolve(process.cwd(), '..', '.env'),
  process.env.HOME ? path.resolve(process.env.HOME, '.env') : '',
].filter(Boolean);

for (const p of envCandidates) {
  if (!fs.existsSync(p)) continue;
  try {
    const raw = fs.readFileSync(p, 'utf-8');
    for (const line of raw.split('\n')) {
      let trimmed = line.trim();
      if (!trimmed || trimmed.startsWith('#')) continue;
      if (trimmed.startsWith('export ')) trimmed = trimmed.slice(7).trim();
      const idx = trimmed.indexOf('=');
      if (idx <= 0) continue;
      const key = trimmed.slice(0, idx).trim();
      const val = trimmed.slice(idx + 1).trim().replace(/^['"]+|['"]+$/g, '');
      if (key && val && !process.env[key]) {
        process.env[key] = val;
      }
    }
  } catch {}
}

function getResolvedEnvUrl(): string {
  const serverFilePath = path.resolve(__dirname, 'server_url.txt');
  if (fs.existsSync(serverFilePath)) {
    try {
      const content = fs.readFileSync(serverFilePath, 'utf-8');
      for (const line of content.split('\n')) {
        const trimmed = line.trim();
        if (trimmed && !trimmed.startsWith('#') && (trimmed.startsWith('http://') || trimmed.startsWith('https://'))) {
          return trimmed.replace(/\/+$/, '');
        }
      }
    } catch {}
  }

  const envUrl = (process.env.SERVER_URL || process.env.URL || process.env.APP_URL || process.env.WEBHOOK_URL || '').trim().replace(/\/+$/, '');
  if (envUrl && (envUrl.startsWith('http://') || envUrl.startsWith('https://'))) {
    return envUrl;
  }

  return 'https://m.my66.cc.cd';
}

function appConfigPlugin(): Plugin {
  return {
    name: 'app-config-sync-plugin',
    buildStart() {
      const url = getResolvedEnvUrl();
      const cfg = {
        serverUrl: url,
        buildTime: new Date().toLocaleString('zh-CN', { timeZone: 'Asia/Shanghai' }),
        description: 'Auto-generated from .env URL for Android APK and Go Fullstack client',
      };
      const publicDir = path.resolve(__dirname, 'public');
      if (!fs.existsSync(publicDir)) fs.mkdirSync(publicDir, { recursive: true });
      fs.writeFileSync(path.join(publicDir, 'app-config.json'), JSON.stringify(cfg, null, 2), 'utf-8');
    },
    transformIndexHtml(html) {
      const url = getResolvedEnvUrl();
      return html.replace(
        '</head>',
        `  <script>window.__APP_ENV_URL__ = ${JSON.stringify(url)};</script>\n  </head>`
      );
    },
  };
}

export default defineConfig(() => {
  const resolvedUrl = getResolvedEnvUrl();
  const goServerProxyTarget = process.env.GO_SERVER_URL || 'http://127.0.0.1:3001';
  const goProxyGuard = createGoProxyGuard(goServerProxyTarget);
  return {
    define: {
      __APP_ENV_URL__: JSON.stringify(resolvedUrl),
    },
    plugins: [vue(), tailwindcss(), appConfigPlugin()],
    resolve: {
      alias: {
        '@': path.resolve(__dirname, './src'),
      },
    },
    build: {
      outDir: 'dist',
      emptyOutDir: true,
      sourcemap: false,
    },
    server: {
      port: process.env.PORT ? parseInt(process.env.PORT, 10) : 3000,
      host: '0.0.0.0',
      allowedHosts: true,
      hmr: process.env.DISABLE_HMR !== 'true',
      watch: process.env.DISABLE_HMR === 'true' ? null : {},
      proxy: {
        '/api': {
          target: goServerProxyTarget,
          changeOrigin: true,
          async bypass(req, res) {
            const reachable = await goProxyGuard.checkReachable();
            if (!reachable && res) {
              res.statusCode = 503;
              res.setHeader('Content-Type', 'application/json; charset=utf-8');
              res.end(
                JSON.stringify({
                  status: 'offline',
                  engine: 'Go-Authoritative',
                  message: `Go backend is not running on ${goServerProxyTarget}`,
                })
              );
              return req.url || '/api';
            }
          },
        },
        '/ws': {
          target: goServerProxyTarget,
          ws: true,
          changeOrigin: true,
          async bypass() {
            const reachable = await goProxyGuard.checkReachable();
            if (!reachable) {
              return false;
            }
          },
        },
      },
    },
    preview: {
      allowedHosts: true,
    },
  };
});
