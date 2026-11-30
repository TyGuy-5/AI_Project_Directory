import { MediaItem, MediaType, Resolution, AudioFormat } from '../types/media';

const DB_NAME = 'local_media_db';
const DB_VERSION = 1;
const STORE_MEDIA = 'media_items';
const STORE_PROGRESS = 'media_progress';

// In-memory cache for live File objects during the active session
const fileBlobMap = new Map<string, File>();

// Helper to open IndexedDB
function openDB(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, DB_VERSION);
    request.onupgradeneeded = (e) => {
      const db = (e.target as IDBOpenDBRequest).result;
      if (!db.objectStoreNames.contains(STORE_MEDIA)) {
        db.createObjectStore(STORE_MEDIA, { keyPath: 'id' });
      }
      if (!db.objectStoreNames.contains(STORE_PROGRESS)) {
        db.createObjectStore(STORE_PROGRESS, { keyPath: 'id' });
      }
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

// Generate thumbnail from local video file
export function generateVideoThumbnail(videoFile: File): Promise<string> {
  return new Promise((resolve) => {
    const video = document.createElement('video');
    const url = URL.createObjectURL(videoFile);
    video.src = url;
    video.crossOrigin = 'anonymous';
    video.muted = true;
    video.playsInline = true;

    const timeout = setTimeout(() => {
      URL.revokeObjectURL(url);
      resolve('');
    }, 4000);

    video.onloadeddata = () => {
      video.currentTime = Math.min(10, video.duration * 0.15);
    };

    video.onseeked = () => {
      clearTimeout(timeout);
      try {
        const canvas = document.createElement('canvas');
        canvas.width = Math.min(video.videoWidth || 640, 1280);
        canvas.height = Math.min(video.videoHeight || 360, 720);
        const ctx = canvas.getContext('2d');
        if (ctx) {
          ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
          const dataUrl = canvas.toDataURL('image/jpeg', 0.85);
          URL.revokeObjectURL(url);
          resolve(dataUrl);
          return;
        }
      } catch (err) {
        console.warn('Could not generate thumbnail', err);
      }
      URL.revokeObjectURL(url);
      resolve('');
    };

    video.onerror = () => {
      clearTimeout(timeout);
      URL.revokeObjectURL(url);
      resolve('');
    };
  });
}

// Format bytes into readable string
export function formatBytes(bytes: number, decimals = 1): string {
  if (!bytes || bytes === 0) return '0 Bytes';
  const k = 1024;
  const dm = decimals < 0 ? 0 : decimals;
  const sizes = ['Bytes', 'KB', 'MB', 'GB', 'TB'];
  const i = Math.floor(Math.log(bytes) / Math.log(k));
  return parseFloat((bytes / Math.pow(k, i)).toFixed(dm)) + ' ' + sizes[i];
}

// Clean title from filename
export function cleanTitleFromFilename(filename: string): string {
  const withoutExt = filename.substring(0, filename.lastIndexOf('.')) || filename;
  let clean = withoutExt.replace(/[._\-]/g, ' ');
  clean = clean.replace(/\b(1080p|720p|2160p|4k|bluray|web-dl|x264|x265|hevc|aac|hdr)\b/gi, '');
  return clean.replace(/\s+/g, ' ').trim() || withoutExt;
}

// Determine media type from file extension
export function getMediaTypeFromExtension(ext: string): MediaType | null {
  const videoExts = ['mp4', 'm4v', 'webm', 'mov', 'mkv', 'avi', 'ts', 'ogv'];
  const audioExts = ['mp3', 'flac', 'wav', 'm4a', 'aac', 'ogg', 'wma', 'aiff'];
  const photoExts = ['jpg', 'jpeg', 'png', 'webp', 'avif', 'gif', 'svg', 'bmp', 'tiff'];
  const bookExts = ['pdf', 'epub', 'txt', 'md', 'cbz'];

  if (videoExts.includes(ext)) return 'movie';
  if (audioExts.includes(ext)) return 'audio';
  if (photoExts.includes(ext)) return 'photo';
  if (bookExts.includes(ext)) return 'book';
  return null;
}

export class LocalMediaVault {
  // Store File reference in memory
  static registerFile(id: string, file: File) {
    fileBlobMap.set(id, file);
  }

  // Get active playable URL (refreshes expired blob URLs or uses direct local stream)
  static getPlayableUrl(item: MediaItem): string {
    // 1. If it has a local disk path, stream directly with HTTP 206 range requests
    if (item.localPath && (item.localPath.startsWith('/') || item.localPath.includes(':'))) {
      return `/api/fs/stream?path=${encodeURIComponent(item.localPath)}`;
    }

    // 2. If it's cached in memory as a File object, create a fresh valid blob URL
    const file = fileBlobMap.get(item.id);
    if (file) {
      return URL.createObjectURL(file);
    }

    // 3. Fallback to existing contentUrl
    return item.contentUrl || item.previewVideoUrl || '';
  }

  // Store a media item in IndexedDB
  static async saveItem(item: MediaItem): Promise<void> {
    const db = await openDB();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_MEDIA, 'readwrite');
      const store = tx.objectStore(STORE_MEDIA);
      const req = store.put(item);
      req.onsuccess = () => resolve();
      req.onerror = () => reject(req.error);
    });
  }

  // Load all local media items
  static async getAllItems(): Promise<MediaItem[]> {
    try {
      const db = await openDB();
      return new Promise((resolve, reject) => {
        const tx = db.transaction(STORE_MEDIA, 'readonly');
        const store = tx.objectStore(STORE_MEDIA);
        const req = store.getAll();
        req.onsuccess = () => {
          const items: MediaItem[] = req.result || [];
          // Ensure valid playable URLs on reload
          items.forEach((item) => {
            if (item.localPath) {
              item.contentUrl = `/api/fs/stream?path=${encodeURIComponent(item.localPath)}`;
            }
          });
          resolve(items);
        };
        req.onerror = () => reject(req.error);
      });
    } catch {
      return [];
    }
  }

  // Delete an item
  static async removeItem(id: string): Promise<void> {
    fileBlobMap.delete(id);
    const db = await openDB();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_MEDIA, 'readwrite');
      const store = tx.objectStore(STORE_MEDIA);
      const req = store.delete(id);
      req.onsuccess = () => resolve();
      req.onerror = () => reject(req.error);
    });
  }

  // Update progress for an item
  static async updateProgress(id: string, progress: number, positionSeconds: number): Promise<void> {
    try {
      const db = await openDB();
      const tx = db.transaction([STORE_MEDIA, STORE_PROGRESS], 'readwrite');
      const progressStore = tx.objectStore(STORE_PROGRESS);
      progressStore.put({ id, progress, positionSeconds, updatedAt: Date.now() });

      const mediaStore = tx.objectStore(STORE_MEDIA);
      const getReq = mediaStore.get(id);
      getReq.onsuccess = () => {
        if (getReq.result) {
          const item = getReq.result;
          item.progress = progress;
          item.playbackPositionSeconds = positionSeconds;
          mediaStore.put(item);
        }
      };
    } catch (e) {
      console.warn('Progress update failed', e);
    }
  }

  // Scan folder via local server API (fastest & permanent)
  static async scanServerDirectory(dirPath: string): Promise<MediaItem[]> {
    try {
      const res = await fetch(`/api/fs/scan?dir=${encodeURIComponent(dirPath)}`);
      if (!res.ok) throw new Error('Scan failed');
      const data = await res.json();
      const items: MediaItem[] = data.items || [];
      for (const item of items) {
        await LocalMediaVault.saveItem(item);
      }
      return items;
    } catch (err) {
      console.warn('Server directory scan error:', err);
      return [];
    }
  }

  // Fetch quick access Mac folders from server
  static async getQuickFolders(): Promise<{ name: string; path: string; exists: boolean }[]> {
    try {
      const res = await fetch('/api/fs/quick-dirs');
      if (res.ok) {
        return await res.json();
      }
    } catch {}
    return [];
  }

  // Process File list (from browser folder input or drag-and-drop)
  static async processFiles(
    files: File[],
    onProgress?: (processed: number, total: number, currentName: string) => void
  ): Promise<MediaItem[]> {
    const items: MediaItem[] = [];
    const total = files.length;

    for (let i = 0; i < total; i++) {
      const file = files[i];
      const ext = file.name.split('.').pop()?.toLowerCase() || '';
      const mediaType = getMediaTypeFromExtension(ext);

      if (onProgress) {
        onProgress(i + 1, total, file.name);
      }

      if (!mediaType) continue;

      const title = cleanTitleFromFilename(file.name);
      const id = `local_${Date.now()}_${Math.random().toString(36).substring(2, 9)}`;

      // Save file in memory
      fileBlobMap.set(id, file);
      const objectUrl = URL.createObjectURL(file);

      let poster = '';
      let resolution: Resolution = '1080p Full HD';
      let audioFormat: AudioFormat = 'Stereo Master';

      if (mediaType === 'movie') {
        poster = await generateVideoThumbnail(file);
        if (file.size > 2 * 1024 * 1024 * 1024) {
          resolution = '4K Ultra HD';
          audioFormat = 'Dolby Atmos';
        }
      } else if (mediaType === 'photo') {
        poster = objectUrl;
        resolution = 'Retina Pro';
      } else if (mediaType === 'audio') {
        audioFormat = ext === 'flac' ? 'FLAC Lossless 96kHz/24bit' : 'Stereo Master';
      }

      if (!poster) {
        poster = getDefaultPosterForType(mediaType);
      }

      const newItem: MediaItem = {
        id,
        title,
        type: mediaType,
        category: getCategoryFromType(mediaType),
        genres: [mediaType.toUpperCase(), 'Local Media'],
        backdropUrl: poster,
        posterUrl: poster,
        contentUrl: objectUrl,
        year: new Date().getFullYear(),
        ageRating: 'Local File',
        duration: mediaType === 'movie' ? 'Local Video' : formatBytes(file.size),
        description: `Imported local file: ${file.name}.`,
        directorOrAuthor: 'Local Media',
        resolution,
        audioFormat,
        ratingScore: 9.8,
        studiosOrImprint: 'Local Media',
        isLocal: true,
        localPath: file.webkitRelativePath || file.name,
        fileSizeFormatted: formatBytes(file.size),
        fileSizeBytes: file.size,
        mimeType: file.type || `application/${ext}`,
        dateAdded: Date.now(),
        progress: 0,
        playbackPositionSeconds: 0,
        isFavorite: false,
        inWatchlist: false,
      };

      if (mediaType === 'book') {
        if (ext === 'txt' || ext === 'md') {
          try {
            const text = await file.text();
            newItem.bookData = {
              author: 'Local Manuscript',
              totalPages: Math.max(1, Math.ceil(text.length / 1500)),
              currentChapter: 0,
              publishedYear: new Date().getFullYear(),
              chapters: [
                {
                  id: 'c1',
                  title: title,
                  content: text.slice(0, 50000)
                }
              ]
            };
          } catch {}
        }
      }

      await LocalMediaVault.saveItem(newItem);
      items.push(newItem);
    }

    return items;
  }
}

function getDefaultPosterForType(type: MediaType): string {
  const icon = type === 'movie' ? 'MOVIES' : type === 'series' ? 'TV SHOWS' : type === 'book' ? 'BOOKS' : type === 'photo' ? 'PHOTOS' : 'MUSIC';
  const symbol = type === 'movie' ? '🎬' : type === 'series' ? '📺' : type === 'book' ? '📖' : type === 'photo' ? '📷' : '🎵';
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="600" height="900" viewBox="0 0 600 900">
    <rect width="600" height="900" fill="#0d0d12"/>
    <rect x="24" y="24" width="552" height="852" rx="20" fill="none" stroke="#252533" stroke-width="2"/>
    <circle cx="300" cy="400" r="90" fill="#14141e" stroke="#d4af37" stroke-width="2"/>
    <text x="300" y="420" font-family="-apple-system, sans-serif" font-size="52" text-anchor="middle">${symbol}</text>
    <text x="300" y="550" font-family="-apple-system, sans-serif" font-size="28" font-weight="bold" fill="#ffffff" text-anchor="middle" letter-spacing="2">${icon}</text>
    <text x="300" y="590" font-family="-apple-system, monospace" font-size="14" fill="#d4af37" text-anchor="middle" letter-spacing="4">LOCAL MEDIA</text>
    <text x="300" y="810" font-family="-apple-system, monospace" font-size="12" fill="#555566" text-anchor="middle" letter-spacing="2">LOCAL STORAGE</text>
  </svg>`;
  return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
}

function getCategoryFromType(type: MediaType): string {
  switch (type) {
    case 'movie': return 'Movies';
    case 'series': return 'TV Shows';
    case 'book': return 'Books';
    case 'photo': return 'Photos';
    case 'audio': return 'Music';
  }
}
