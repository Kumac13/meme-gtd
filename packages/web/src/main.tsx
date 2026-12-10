import React from 'react';
import ReactDOM from 'react-dom/client';
import App from './App';
import { OpenAPI } from './api';
import './styles/index.css';

OpenAPI.HEADERS = async ({ method }): Promise<Record<string, string>> => (
  method === 'GET' ? {} : { 'X-MGTD-Actor': 'human' }
);

// 編集中の内容を失わないよう、入力後はチャンクエラーによる自動再読込を抑制する。
let hasLocalInput = false;
const rememberInput = () => { hasLocalInput = true; };
window.addEventListener('input', rememberInput, { capture: true, once: true });
window.addEventListener('change', rememberInput, { capture: true, once: true });

// 更新前の画面が削除済みチャンクを参照したとき、同じ画面を一度だけ読み直す。
window.addEventListener('vite:preloadError', (event) => {
  if (!navigator.onLine || hasLocalInput || document.querySelector('textarea, [contenteditable="true"]')) return;
  try {
    const key = 'mgtd:last-preload-reload';
    if (sessionStorage.getItem(key) === import.meta.url) return;
    sessionStorage.setItem(key, import.meta.url);
  } catch {
    return;
  }
  event.preventDefault();
  window.location.reload();
});

// 画面を開く通信が落ち着いてから、オフライン用の全アセットを取得する。
if (import.meta.env.PROD && 'serviceWorker' in navigator) {
  const register = () => {
    void navigator.serviceWorker.register(`${import.meta.env.BASE_URL}sw.js`, {
      scope: import.meta.env.BASE_URL,
      updateViaCache: 'none',
    }).then((registration) => {
      // インストール済みPWAが画面を開いたまま復帰した場合も更新を確認する。
      const checkForUpdate = () => {
        if (document.visibilityState === 'visible' && navigator.onLine) {
          void registration.update().catch(error => console.warn('Service worker update check failed:', error));
        }
      };
      document.addEventListener('visibilitychange', checkForUpdate);
      window.addEventListener('online', checkForUpdate);
      window.addEventListener('pageshow', (event) => {
        if (event.persisted) checkForUpdate();
      });
    }).catch(error => console.error('Service worker registration failed:', error));
  };
  const scheduleRegistration = () => {
    window.setTimeout(() => {
      if (typeof requestIdleCallback === 'function') requestIdleCallback(register, { timeout: 3000 });
      else register();
    }, 1000);
  };
  if (document.readyState === 'complete') scheduleRegistration();
  else window.addEventListener('load', scheduleRegistration, { once: true });
}

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>,
);
