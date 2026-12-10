import { useEffect, useState } from 'react';

export function useAppUpdateAvailable() {
  const [ready, setReady] = useState(false);

  useEffect(() => {
    if (!import.meta.env.PROD || !('serviceWorker' in navigator)) return;
    const { serviceWorker } = navigator;
    let controller = serviceWorker.controller;
    const handleControllerChange = () => {
      const next = serviceWorker.controller;
      if (controller && next && next !== controller) setReady(true);
      controller = next;
    };
    serviceWorker.addEventListener('controllerchange', handleControllerChange);
    return () => serviceWorker.removeEventListener('controllerchange', handleControllerChange);
  }, []);

  return ready;
}

export default function AppUpdateNotice() {
  return (
    <div className="flex items-center justify-between gap-3 border-t border-blue-200 bg-blue-50 px-4 py-2 text-sm text-gray-900">
      <p role="status">An update is ready. Save any edits before reloading.</p>
      <button
        type="button"
        className="shrink-0 rounded border border-blue-300 bg-white px-3 py-1 font-medium hover:bg-blue-100 focus-visible:outline-2 focus-visible:outline-blue-600"
        onClick={() => window.location.reload()}
      >
        Reload
      </button>
    </div>
  );
}
