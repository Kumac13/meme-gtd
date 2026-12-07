import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import { VitePWA } from 'vite-plugin-pwa';

export default defineConfig({
  plugins: [
    react(),
    VitePWA({
      // 開いている画面が参照する旧チャンクを、画面を閉じるまで保持する。
      registerType: 'prompt',
      injectRegister: false,
      minify: false,
      manifest: {
        name: 'Mëmo',
        short_name: 'Mëmo',
        description: 'GTD-style task and memo management',
        theme_color: '#ffffff',
        background_color: '#ffffff',
        display: 'standalone',
        icons: [
          {
            src: '/pwa-192x192.png',
            sizes: '192x192',
            type: 'image/png',
          },
          {
            src: '/pwa-512x512.png',
            sizes: '512x512',
            type: 'image/png',
          },
        ],
      },
      workbox: {
        mode: 'development',
        globPatterns: ['**/*.{js,css,html,ico,png,svg}'],
        cleanupOutdatedCaches: true,
        navigateFallbackDenylist: [
          /^\/(?:assets|api)(?:\/|$)/,
          /^\/(?:articles|memos|tasks)\/\d+\/?(?:\?|$)/,
        ],
        // A personalized document always comes from the network. The cached
        // generic shell is only a fallback when the network is unavailable.
        runtimeCaching: [{
          urlPattern: ({ request, sameOrigin, url }) => request.mode === 'navigate' && sameOrigin &&
            /^\/(?:articles|memos|tasks)\/\d+\/?$/.test(url.pathname),
          handler: 'NetworkOnly',
          options: { precacheFallback: { fallbackURL: 'index.html' } },
        }],
        sourcemap: false,
        maximumFileSizeToCacheInBytes: 3 * 1024 * 1024,
      },
    }),
  ],
  server: {
    port: 5173,
    proxy: {
      '/api': {
        target: 'http://localhost:3000',
        changeOrigin: true,
      },
    },
  },
  build: {
    outDir: 'dist',
    sourcemap: false,
  },
  test: {
    globals: true,
    environment: 'jsdom',
    setupFiles: './tests/setup.ts',
    exclude: ['**/node_modules/**', '**/dist/**', '**/e2e/**'],
  },
});
