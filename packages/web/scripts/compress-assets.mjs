// Precompress Vite's immutable assets at build time, outside the request path.
import { readdir, readFile, writeFile } from 'node:fs/promises';
import { promisify } from 'node:util';
import { brotliCompress, constants, gzip } from 'node:zlib';

const assets = new URL('../dist/assets/', import.meta.url);
const brotli = promisify(brotliCompress);
const gzipAsync = promisify(gzip);
for (const name of await readdir(assets)) {
  if (!/\.(?:js|css)$/.test(name)) continue;
  const source = await readFile(new URL(name, assets));
  if (source.length < 4096) continue;
  const [br, gz] = await Promise.all([
    brotli(source, { params: { [constants.BROTLI_PARAM_QUALITY]: 6 } }),
    gzipAsync(source),
  ]);
  await Promise.all([
    writeFile(new URL(name + '.br', assets), br),
    writeFile(new URL(name + '.gz', assets), gz),
  ]);
}
