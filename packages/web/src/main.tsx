import 'temporal-polyfill/global';
import React from 'react';
import ReactDOM from 'react-dom/client';
import App from './App';
import { OpenAPI } from './api';
import './styles/index.css';

OpenAPI.HEADERS = async ({ method }): Promise<Record<string, string>> => (
  method === 'GET' ? {} : { 'X-MGTD-Actor': 'human' }
);

// 更新前の画面が削除済みチャンクを参照したとき、同じ画面を一度だけ読み直す。
window.addEventListener('vite:preloadError', (event) => {
  if (!navigator.onLine) return;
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

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>,
);
