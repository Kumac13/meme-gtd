// The cached tree is the output of rehype-raw. Every read still goes through
// rehype-sanitize and react-markdown's normal URL and component handling.
import type { Root } from 'hast';
import type { Plugin } from 'unified';

interface Entry {
  id: number;
  source: string;
  tree: Root;
}

// Change the version when the Markdown-to-HAST plugins or their options change.
const CACHE_VERSION = 1;
const STORE = 'comments';
const DISK_SLOTS = 128;
const MEMORY_CHARS = 1024 * 1024;
const memory = new Map<number, Entry>();
let memoryChars = 0;
let database: Promise<IDBDatabase | undefined> | undefined;

function openDatabase() {
  if (!database) {
    database = new Promise(resolve => {
      if (typeof indexedDB === 'undefined') return resolve(undefined);
      const request = indexedDB.open('mgtd-comment-render', CACHE_VERSION);
      request.onupgradeneeded = () => {
        const db = request.result;
        if (db.objectStoreNames.contains(STORE)) db.deleteObjectStore(STORE);
        db.createObjectStore(STORE);
      };
      request.onerror = request.onblocked = () => resolve(undefined);
      request.onsuccess = () => {
        const db = request.result;
        db.onversionchange = () => { db.close(); database = undefined; };
        resolve(db);
      };
    });
  }
  return database;
}

export function cacheableComment(source: string) {
  return source.length >= 256 && source.length <= MEMORY_CHARS / 2;
}

function remember(entry: Entry) {
  const previous = memory.get(entry.id);
  if (previous) {
    memoryChars -= previous.source.length;
    memory.delete(entry.id);
  }
  memory.set(entry.id, entry);
  memoryChars += entry.source.length;
  while (memoryChars > MEMORY_CHARS || memory.size > DISK_SLOTS) {
    const oldest = memory.values().next().value!;
    memoryChars -= oldest.source.length;
    memory.delete(oldest.id);
  }
}

export function cachedCommentTree(id: number, source: string) {
  const entry = memory.get(id);
  return entry?.source === source ? entry.tree : undefined;
}

export const restoreCommentTree: Plugin<[Root], Root> = tree => () => tree;

export const captureCommentTree: Plugin<[number, string], Root> = (id, source) => tree => {
  const entry = { id, source, tree };
  remember(entry);
  const persist = async () => {
    const db = await openDatabase();
    if (!db || memory.get(id) !== entry) return;
    // Fixed slots bound disk use. A collision is just a miss on the next visit.
    const tx = db.transaction(STORE, 'readwrite');
    tx.objectStore(STORE).put(entry, id % DISK_SLOTS);
  };
  const save = () => { void persist().catch(() => {}); };
  if (typeof requestIdleCallback === 'function') requestIdleCallback(save, { timeout: 2000 });
  else setTimeout(save, 0);
};

export async function preloadCommentTrees(comments: ReadonlyArray<{id: number; bodyMd: string}>) {
  const missing = comments.filter(({ id, bodyMd }) => cacheableComment(bodyMd) && !cachedCommentTree(id, bodyMd));
  if (!missing.length) return;
  const load = async () => {
    const db = await openDatabase();
    if (!db) return;
    const tx = db.transaction(STORE, 'readonly');
    const store = tx.objectStore(STORE);
    return new Promise<void>(resolve => {
      tx.oncomplete = tx.onerror = tx.onabort = () => resolve();
      for (const { id, bodyMd } of missing) {
        const request = store.get(id % DISK_SLOTS);
        request.onsuccess = () => {
          const entry: Entry | undefined = request.result;
          if (entry?.id === id && entry.source === bodyMd && entry.tree?.type === 'root') {
            if (!memory.has(id)) remember(entry);
          }
        };
      }
    });
  };
  // A slow/unavailable optional store must not keep a detail view loading.
  let timeout: ReturnType<typeof setTimeout> | undefined;
  try {
    await Promise.race([load(), new Promise<void>(resolve => { timeout = setTimeout(resolve, 40); })]);
  } catch {
    // The normal rendering pipeline handles a cache miss.
  } finally {
    clearTimeout(timeout);
  }
}
