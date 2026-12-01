import 'temporal-polyfill/global';
import React from 'react';
import ReactDOM from 'react-dom/client';
import App from './App';
import { OpenAPI } from './api';
import './styles/index.css';

OpenAPI.HEADERS = async ({ method }): Promise<Record<string, string>> => (
  method === 'GET' ? {} : { 'X-MGTD-Actor': 'human' }
);

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>,
);
