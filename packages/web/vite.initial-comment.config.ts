import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],
  ssr: { noExternal: true },
  build: {
    ssr: 'src/server/initialComment.tsx',
    outDir: 'dist-server',
    rollupOptions: {
      output: {
        entryFileNames: 'initial-comment.mjs',
      },
    },
  },
});
