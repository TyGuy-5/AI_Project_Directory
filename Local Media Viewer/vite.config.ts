import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import { localMediaPlugin } from './vite-plugins/localMediaPlugin';

// https://vitejs.dev/config/
export default defineConfig({
  plugins: [react(), localMediaPlugin()],
  server: {
    port: 5173,
    host: true,
    watch: {
      usePolling: false,
      ignored: [
        '**/node_modules/**',
        '**/.git/**',
        '**/dist/**',
        '**/Library/**',
        '**/public/**',
        '**/*.mp4',
        '**/*.mkv',
        '**/*.mov',
        '**/*.avi',
        '**/*.jpg',
        '**/*.JPG',
        '**/*.jpeg',
        '**/*.png',
        '**/*.nef',
        '**/*.cr2',
        '**/*.pdf',
        '**/*.epub',
        '**/*.mp3',
        '**/*.flac',
        '**/*.wav',
        '/Volumes/LaCie/HIGHSCHOOL/**',
        '/Volumes/LaCie/Home Post HS/**',
        '/Volumes/LaCie/Reed/**',
        '/tmp/**'
      ]
    }
  }
});
