import { Plugin } from 'vite';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import url from 'node:url';
import { spawn, execFile } from 'node:child_process';

const VIDEO_EXTS = ['.mp4', '.m4v', '.webm', '.mov', '.mkv', '.avi', '.ts', '.mpd', '.ogv', '.wmv'];
const AUDIO_EXTS = ['.mp3', '.flac', '.wav', '.m4a', '.aac', '.ogg', '.wma', '.aiff'];
const PHOTO_EXTS = ['.jpg', '.jpeg', '.png', '.webp', '.avif', '.gif', '.svg', '.bmp', '.tiff', '.nef', '.heic', '.raw', '.cr2', '.dng'];
const BOOK_EXTS = ['.pdf', '.epub', '.txt', '.md', '.cbz'];

// Common non-native containers that need fast ffmpeg stream-copy or hardware transcode to fragmented MP4
const NON_NATIVE_CONTAINERS = ['.mkv', '.avi', '.ts', '.wmv', '.vob', '.flv', '.mov'];

const RAW_CACHE_DIR = '/tmp/media_vault_cache';
if (!fs.existsSync(RAW_CACHE_DIR)) {
  try { fs.mkdirSync(RAW_CACHE_DIR, { recursive: true }); } catch {}
}

const albumDirCache = new Map<string, { timestamp: number; files: string[] }>();

function getMimeType(filePath: string): string {
  const ext = path.extname(filePath).toLowerCase();
  switch (ext) {
    case '.mp4': return 'video/mp4';
    case '.m4v': return 'video/mp4';
    case '.webm': return 'video/webm';
    case '.mov': return 'video/mp4';
    case '.mkv': return 'video/mp4'; // When transmuxed via ffmpeg
    case '.avi': return 'video/mp4';
    case '.mp3': return 'audio/mpeg';
    case '.flac': return 'audio/flac';
    case '.wav': return 'audio/wav';
    case '.m4a': return 'audio/mp4';
    case '.aac': return 'audio/aac';
    case '.ogg': return 'audio/ogg';
    case '.jpg':
    case '.jpeg': return 'image/jpeg';
    case '.png': return 'image/png';
    case '.webp': return 'image/webp';
    case '.gif': return 'image/gif';
    case '.svg': return 'image/svg+xml';
    case '.pdf': return 'application/pdf';
    case '.txt': return 'text/plain; charset=utf-8';
    case '.md': return 'text/markdown; charset=utf-8';
    case '.epub': return 'application/epub+zip';
    case '.nef': return 'image/x-nikon-nef';
    case '.heic': return 'image/heic';
    default: return 'application/octet-stream';
  }
}

function cleanTitle(filename: string): string {
  const withoutExt = path.parse(filename).name;
  let clean = withoutExt.replace(/[._\-]/g, ' ');
  clean = clean.replace(/\b(1080p|720p|2160p|4k|bluray|web-dl|x264|x265|hevc|aac|hdr)\b/gi, '');
  return clean.replace(/\s+/g, ' ').trim() || withoutExt;
}

function resolveTarget(p?: string): string {
  if (!p) return '';
  let resolved = p;
  if (resolved.startsWith('~')) resolved = path.join(os.homedir(), resolved.slice(1));
  if (!path.isAbsolute(resolved)) resolved = path.resolve(process.cwd(), resolved);
  if (!fs.existsSync(resolved)) {
    const tryPlus = resolved.replace(/  /g, ' + ');
    if (fs.existsSync(tryPlus)) return tryPlus;
  }
  return resolved;
}

export function localMediaPlugin(): Plugin {
  const ffmpegPath = fs.existsSync('/usr/local/bin/ffmpeg') ? '/usr/local/bin/ffmpeg' : 'ffmpeg';

  return {
    name: 'vesper-local-media-server',
    configureServer(server) {
      // 0. Dedicated stream endpoint for workspace Library books and PDFs
      server.middlewares.use('/library-files', (req, res) => {
        try {
          const parsed = url.parse(req.url || '', true);
          const rawName = decodeURIComponent(parsed.pathname || '').replace(/^\/+/, '');
          const libraryDir = path.resolve(process.cwd(), 'Library');

          if (!fs.existsSync(libraryDir)) {
            res.statusCode = 404;
            return res.end('Library folder does not exist');
          }

          let resolvedFile = '';
          const lower = rawName.toLowerCase();
          const files = fs.readdirSync(libraryDir).filter(f => !f.startsWith('.') && !f.startsWith('._'));

          if (lower.includes('investments')) {
            const match = files.find(f => f.toLowerCase().includes('investments'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('p231')) {
            const match = files.find(f => f.toLowerCase().includes('p231'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('paca') || lower.includes('contemporary')) {
            const match = files.find(f => f.toLowerCase().includes('paca'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('sherlock')) {
            const match = files.find(f => f.toLowerCase().includes('sherlock'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('alice')) {
            const match = files.find(f => f.toLowerCase().includes('alice'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('moby')) {
            const match = files.find(f => f.toLowerCase().includes('moby'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('dracula')) {
            const match = files.find(f => f.toLowerCase().includes('dracula'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('gatsby')) {
            const match = files.find(f => f.toLowerCase().includes('gatsby'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('kafka') || lower.includes('metamorphosis')) {
            const match = files.find(f => f.toLowerCase().includes('metamorphosis'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('aurelius') || lower.includes('meditations')) {
            const match = files.find(f => f.toLowerCase().includes('meditations'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('frankenstein')) {
            const match = files.find(f => f.toLowerCase().includes('frankenstein'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('sun_tzu') || lower.includes('art_of_war') || lower.includes('war')) {
            const match = files.find(f => f.toLowerCase().includes('art_of_war'));
            if (match) resolvedFile = path.join(libraryDir, match);
          } else if (lower.includes('swamp') || lower.includes('cooler')) {
            const lacieDoc = '/Volumes/LaCie/Reed/TCM/Swamp cooler docs.pdf';
            if (fs.existsSync(lacieDoc)) resolvedFile = lacieDoc;
          } else if (lower.includes('tcm') || lower.includes('poster')) {
            const lacieDoc = '/Volumes/LaCie/Reed/TCM/TCM Poster.pdf';
            if (fs.existsSync(lacieDoc)) resolvedFile = lacieDoc;
          } else if (lower.includes('maze') || lower.includes('cnc')) {
            const lacieDoc = '/Volumes/LaCie/Reed/TCM/CNC_Maze_v1 Drawing v3.pdf';
            if (fs.existsSync(lacieDoc)) resolvedFile = lacieDoc;
          } else if (rawName) {
            const direct = path.join(libraryDir, rawName);
            if (fs.existsSync(direct)) resolvedFile = direct;
          }

          if (!resolvedFile || !fs.existsSync(resolvedFile)) {
            res.statusCode = 404;
            return res.end('Book not found in Library directory');
          }

          const stat = fs.statSync(resolvedFile);
          const fileSize = stat.size;
          const mime = getMimeType(resolvedFile);
          const range = req.headers.range;

          res.setHeader('Accept-Ranges', 'bytes');
          res.setHeader('Content-Type', mime);
          res.setHeader('Access-Control-Allow-Origin', '*');

          const CHUNK_SIZE = 4 * 1024 * 1024; // 4MB chunks

          if (range) {
            const parts = range.replace(/bytes=/, '').split('-');
            const start = parseInt(parts[0], 10);
            let end = parts[1] ? parseInt(parts[1], 10) : start + CHUNK_SIZE - 1;

            if (isNaN(start) || start >= fileSize) {
              res.statusCode = 416;
              res.setHeader('Content-Range', `bytes */${fileSize}`);
              return res.end();
            }

            if (end >= fileSize) end = fileSize - 1;
            if (end - start + 1 > CHUNK_SIZE) end = start + CHUNK_SIZE - 1;

            const chunksize = end - start + 1;
            const fileStream = fs.createReadStream(resolvedFile, { start, end });
            req.on('close', () => fileStream.destroy());
            fileStream.on('error', (err) => {
              console.error('[LibraryStream Error]', err.message);
              if (!res.headersSent) res.statusCode = 500;
              res.end();
            });
            res.writeHead(206, {
              'Content-Range': `bytes ${start}-${end}/${fileSize}`,
              'Accept-Ranges': 'bytes',
              'Content-Length': chunksize,
              'Content-Type': mime,
            });
            fileStream.pipe(res);
          } else {
            const fileStream = fs.createReadStream(resolvedFile);
            req.on('close', () => fileStream.destroy());
            fileStream.on('error', (err) => {
              console.error('[LibraryStream Error]', err.message);
              if (!res.headersSent) res.statusCode = 500;
              res.end();
            });
            res.writeHead(200, {
              'Content-Length': fileSize,
              'Content-Type': mime,
            });
            fileStream.pipe(res);
          }
        } catch (err: any) {
          res.statusCode = 500;
          res.end('Library stream error: ' + err.message);
        }
      });

      // 0b. Parse and extract EPUB chapters, title, and typography on the fly
      server.middlewares.use('/api/fs/epub-chapters', (req, res) => {
        try {
          const parsed = url.parse(req.url || '', true);
          const rawPath = (parsed.query.path as string) || '';
          let targetPath = resolveTarget(rawPath);
          const libraryDir = path.resolve(process.cwd(), 'Library');

          // Guard against AppleDouble files
          if (targetPath && path.basename(targetPath).startsWith('._')) {
            const cleanTarget = path.join(path.dirname(targetPath), path.basename(targetPath).slice(2));
            if (fs.existsSync(cleanTarget)) targetPath = cleanTarget;
          }

          // If target is a /library-files/... slug or relative name:
          if (!targetPath || !fs.existsSync(targetPath)) {
            const cleanSlug = rawPath.replace('/library-files/', '').replace(/^\/+/, '').toLowerCase();
            const files = fs.existsSync(libraryDir) 
              ? fs.readdirSync(libraryDir).filter(f => !f.startsWith('.') && !f.startsWith('._'))
              : [];
            
            // Search by filename or keyword
            const matched = files.find(f => {
              const fLower = f.toLowerCase();
              return fLower.endsWith('.epub') && (
                fLower.includes(cleanSlug) ||
                cleanSlug.includes(fLower.replace('.epub', '')) ||
                (cleanSlug.includes('frankenstein') && fLower.includes('frankenstein')) ||
                (cleanSlug.includes('dracula') && fLower.includes('dracula')) ||
                (cleanSlug.includes('gatsby') && fLower.includes('gatsby')) ||
                (cleanSlug.includes('metamorphosis') && fLower.includes('metamorphosis')) ||
                (cleanSlug.includes('moby') && fLower.includes('moby')) ||
                (cleanSlug.includes('alice') && fLower.includes('alice')) ||
                (cleanSlug.includes('meditations') && fLower.includes('meditations')) ||
                (cleanSlug.includes('war') && fLower.includes('art_of_war')) ||
                (cleanSlug.includes('sherlock') && fLower.includes('sherlock'))
              );
            });

            if (matched) {
              targetPath = path.join(libraryDir, matched);
            }
          }

          if (!targetPath || !fs.existsSync(targetPath)) {
            res.statusCode = 404;
            res.setHeader('Content-Type', 'application/json');
            res.setHeader('Access-Control-Allow-Origin', '*');
            return res.end(JSON.stringify({ error: 'EPUB file not found' }));
          }

          const scriptPath = path.resolve(process.cwd(), 'scripts', 'parse_epub.py');
          const pythonProc = spawn('python3', [scriptPath, targetPath]);
          let stdoutData = '';
          let stderrData = '';

          pythonProc.stdout.on('data', d => { stdoutData += d.toString(); });
          pythonProc.stderr.on('data', d => { stderrData += d.toString(); });

          pythonProc.on('close', code => {
            res.setHeader('Content-Type', 'application/json');
            res.setHeader('Access-Control-Allow-Origin', '*');
            if (code === 0 && stdoutData) {
              res.end(stdoutData);
            } else {
              res.statusCode = 500;
              res.end(JSON.stringify({ error: stderrData || 'Failed to parse EPUB' }));
            }
          });
        } catch (err: any) {
          res.statusCode = 500;
          res.setHeader('Content-Type', 'application/json');
          res.setHeader('Access-Control-Allow-Origin', '*');
          res.end(JSON.stringify({ error: err.message }));
        }
      });

      // 0c. Get all LaCie curated photo albums from lacie_photo_catalog.json
      server.middlewares.use('/api/fs/photo-albums', (_req, res) => {
        try {
          const catalogPaths = [
            path.resolve(process.cwd(), 'lacie_photo_catalog.json'),
            '/Volumes/LaCie/Local Media Viewer/lacie_photo_catalog.json'
          ];
          let catalogData = '[]';
          for (const cp of catalogPaths) {
            if (fs.existsSync(cp)) {
              catalogData = fs.readFileSync(cp, 'utf8');
              break;
            }
          }
          res.setHeader('Content-Type', 'application/json');
          res.setHeader('Access-Control-Allow-Origin', '*');
          res.end(catalogData);
        } catch (err: any) {
          res.statusCode = 500;
          res.setHeader('Content-Type', 'application/json');
          res.setHeader('Access-Control-Allow-Origin', '*');
          res.end(JSON.stringify({ error: err.message }));
        }
      });

      // 0d. Get paginated list of photos in a specific album directory
      server.middlewares.use('/api/fs/album-photos', (req, res) => {
        try {
          const parsed = url.parse(req.url || '', true);
          let targetPath = (parsed.query.path as string) || '';
          const albumId = (parsed.query.albumId as string) || '';
          const offset = Math.max(0, parseInt((parsed.query.offset as string) || '0', 10));
          const limit = Math.min(200, Math.max(1, parseInt((parsed.query.limit as string) || '48', 10)));

          // If albumId was provided, resolve path from catalog
          let albumMeta: any = null;
          const catalogPaths = [
            path.resolve(process.cwd(), 'lacie_photo_catalog.json'),
            '/Volumes/LaCie/Local Media Viewer/lacie_photo_catalog.json'
          ];
          for (const cp of catalogPaths) {
            if (fs.existsSync(cp)) {
              try {
                const catalog = JSON.parse(fs.readFileSync(cp, 'utf8'));
                if (albumId) {
                  albumMeta = catalog.find((a: any) => a.id === albumId);
                  if (albumMeta && !targetPath) targetPath = albumMeta.path;
                } else if (targetPath) {
                  albumMeta = catalog.find((a: any) => a.path === targetPath);
                }
              } catch {}
              break;
            }
          }

          targetPath = resolveTarget(targetPath);

          if (!targetPath || !fs.existsSync(targetPath)) {
            res.statusCode = 404;
            res.setHeader('Content-Type', 'application/json');
            res.setHeader('Access-Control-Allow-Origin', '*');
            return res.end(JSON.stringify({ error: 'Album path not found: ' + targetPath }));
          }

          // Check in-memory folder cache (valid for 5 minutes)
          const now = Date.now();
          const cached = albumDirCache.get(targetPath);
          let allFiles: string[] = [];

          if (cached && (now - cached.timestamp < 300000)) {
            allFiles = cached.files;
          } else {
            const rawEntries = fs.readdirSync(targetPath);
            allFiles = rawEntries
              .filter(f => !f.startsWith('.') && !f.startsWith('._') && PHOTO_EXTS.includes(path.extname(f).toLowerCase()))
              .sort((a, b) => a.localeCompare(b, undefined, { numeric: true, sensitivity: 'base' }));
            albumDirCache.set(targetPath, { timestamp: now, files: allFiles });
          }

          const total = allFiles.length;
          const slice = allFiles.slice(offset, offset + limit);

          const photos = slice.map((filename, idx) => {
            const fullFilePath = path.join(targetPath, filename);
            const ext = path.extname(filename).toLowerCase();
            const streamUrl = `/api/fs/stream?path=${encodeURIComponent(fullFilePath)}`;
            let statSize = 0;
            let mtimeMs = now;
            try {
              const stat = fs.statSync(fullFilePath);
              statSize = stat.size;
              mtimeMs = stat.mtimeMs;
            } catch {}

            const photoTitle = cleanTitle(filename);
            const photoId = `lacie_p_${Buffer.from(fullFilePath).toString('base64url').slice(0, 20)}`;

            const thumbUrl = `/api/fs/thumbnail?path=${encodeURIComponent(fullFilePath)}`;

            return {
              id: photoId,
              title: photoTitle,
              filename,
              type: 'photo',
              category: albumMeta ? albumMeta.title : path.basename(targetPath),
              genres: ['Photography', albumMeta?.category || 'High-Resolution', 'LaCie Drive'],
              backdropUrl: thumbUrl,
              posterUrl: thumbUrl,
              contentUrl: streamUrl,
              year: albumMeta?.year || 2024,
              ageRating: ext.toUpperCase().replace('.', ''),
              duration: statSize > 0 ? `${(statSize / (1024 * 1024)).toFixed(1)} MB` : 'RAW Capture',
              description: `${albumMeta?.title || 'Plate'} capture #${offset + idx + 1}. Location: ${albumMeta?.location || 'Pacific Vault'}. Rig: ${albumMeta?.camera || 'Nikon System'} with ${albumMeta?.lens || 'Optics'}.`,
              directorOrAuthor: 'Tyler Celotta',
              photoData: {
                camera: albumMeta?.camera || 'Nikon Full Frame',
                lens: albumMeta?.lens || 'NIKKOR Z Optics',
                aperture: 'f/2.8',
                shutter: '1/320s',
                iso: 100,
                focalLength: albumMeta?.lens ? albumMeta.lens.split(' ')[0] : '50mm',
                location: albumMeta?.location || 'Field Station',
                dimensions: '8256 × 5504',
                colorSpace: 'DCI-P3 Wide Gamut'
              },
              isLocal: true,
              localPath: fullFilePath,
              fileSizeBytes: statSize,
              dateAdded: mtimeMs,
              isFavorite: false,
              inWatchlist: false
            };
          });

          res.setHeader('Content-Type', 'application/json');
          res.setHeader('Access-Control-Allow-Origin', '*');
          res.end(JSON.stringify({
            album: albumMeta,
            total,
            offset,
            limit,
            hasMore: offset + limit < total,
            photos
          }));
        } catch (err: any) {
          res.statusCode = 500;
          res.setHeader('Content-Type', 'application/json');
          res.setHeader('Access-Control-Allow-Origin', '*');
          res.end(JSON.stringify({ error: err.message }));
        }
      });

      // 0e. Extract REAL thumbnail from sovereign video, EPUB, PDF, or audio file
      server.middlewares.use('/api/fs/thumbnail', (req, res) => {
        try {
          const parsed = url.parse(req.url || '', true);
          const rawPath = parsed.query.path as string;
          const targetPath = resolveTarget(rawPath);

          if (!targetPath || !fs.existsSync(targetPath)) {
            res.statusCode = 404;
            return res.end('File not found for thumbnail');
          }

          const ext = path.extname(targetPath).toLowerCase();
          const hash = Buffer.from(targetPath).toString('base64url').slice(0, 32);
          const thumbJpg = path.join(RAW_CACHE_DIR, `thumb_${hash}.jpg`);

          // If already extracted, stream cached thumbnail immediately
          if (fs.existsSync(thumbJpg)) {
            res.writeHead(200, {
              'Content-Type': 'image/jpeg',
              'Access-Control-Allow-Origin': '*',
              'Cache-Control': 'public, max-age=604800'
            });
            const stream = fs.createReadStream(thumbJpg);
            req.on('close', () => stream.destroy());
            return stream.pipe(res);
          }

          // Case 1: Video file -> Extract REAL frame via ffmpeg
          if (VIDEO_EXTS.includes(ext)) {
            execFile(ffmpegPath, [
              '-hide_banner',
              '-loglevel', 'error',
              '-ss', '00:00:10',
              '-i', targetPath,
              '-vframes', '1',
              '-vf', 'scale=800:-1',
              '-q:v', '3',
              '-y',
              thumbJpg
            ], (err) => {
              if (!err && fs.existsSync(thumbJpg)) {
                res.writeHead(200, {
                  'Content-Type': 'image/jpeg',
                  'Access-Control-Allow-Origin': '*',
                  'Cache-Control': 'public, max-age=604800'
                });
                const stream = fs.createReadStream(thumbJpg);
                req.on('close', () => stream.destroy());
                return stream.pipe(res);
              } else {
                // If 10s failed (e.g. video shorter than 10s), retry at 00:00:01
                execFile(ffmpegPath, [
                  '-hide_banner',
                  '-loglevel', 'error',
                  '-ss', '00:00:01',
                  '-i', targetPath,
                  '-vframes', '1',
                  '-vf', 'scale=800:-1',
                  '-q:v', '3',
                  '-y',
                  thumbJpg
                ], (err2) => {
                  if (!err2 && fs.existsSync(thumbJpg)) {
                    res.writeHead(200, {
                      'Content-Type': 'image/jpeg',
                      'Access-Control-Allow-Origin': '*',
                      'Cache-Control': 'public, max-age=604800'
                    });
                    const stream = fs.createReadStream(thumbJpg);
                    req.on('close', () => stream.destroy());
                    return stream.pipe(res);
                  } else {
                    res.statusCode = 500;
                    return res.end('Failed to extract video thumbnail');
                  }
                });
              }
            });
            return;
          }

          // Case 2: Photo file -> Fast, lightweight 600px thumbnail via macOS sips
          if (PHOTO_EXTS.includes(ext)) {
            if (fs.existsSync(thumbJpg)) {
              res.writeHead(200, {
                'Content-Type': 'image/jpeg',
                'Access-Control-Allow-Origin': '*',
                'Cache-Control': 'public, max-age=604800'
              });
              const stream = fs.createReadStream(thumbJpg);
              req.on('close', () => stream.destroy());
              return stream.pipe(res);
            }

            // Generate thumbnail in background with macOS native sips
            execFile('sips', ['-Z', '600', '-s', 'format', 'jpeg', targetPath, '--out', thumbJpg], (err) => {
              if (!err && fs.existsSync(thumbJpg)) {
                res.writeHead(200, {
                  'Content-Type': 'image/jpeg',
                  'Access-Control-Allow-Origin': '*',
                  'Cache-Control': 'public, max-age=604800'
                });
                const stream = fs.createReadStream(thumbJpg);
                req.on('close', () => stream.destroy());
                return stream.pipe(res);
              } else {
                res.writeHead(302, { Location: `/api/fs/stream?path=${encodeURIComponent(targetPath)}` });
                return res.end();
              }
            });
            return;
          }

          // Case 3: EPUB file -> Extract genuine cover from ZIP
          if (ext === '.epub') {
            const pyScript = `import zipfile, sys
with zipfile.ZipFile(sys.argv[1]) as z:
    candidates = [n for n in z.namelist() if 'cover' in n.lower() and any(n.lower().endswith(e) for e in ('.jpg', '.jpeg', '.png'))]
    if candidates:
        data = z.read(candidates[0])
        with open(sys.argv[2], 'wb') as f:
            f.write(data)
        sys.exit(0)
    sys.exit(1)
`;
            execFile('python3', ['-c', pyScript, targetPath, thumbJpg], (err) => {
              if (!err && fs.existsSync(thumbJpg)) {
                res.writeHead(200, {
                  'Content-Type': 'image/jpeg',
                  'Access-Control-Allow-Origin': '*',
                  'Cache-Control': 'public, max-age=604800'
                });
                const stream = fs.createReadStream(thumbJpg);
                req.on('close', () => stream.destroy());
                return stream.pipe(res);
              } else {
                res.statusCode = 404;
                return res.end('No cover found in EPUB');
              }
            });
            return;
          }

          // Case 4: Audio file -> Extract embedded ID3 / FLAC album art
          if (AUDIO_EXTS.includes(ext)) {
            execFile(ffmpegPath, [
              '-hide_banner',
              '-loglevel', 'error',
              '-i', targetPath,
              '-an',
              '-vcodec', 'copy',
              '-y',
              thumbJpg
            ], (err) => {
              if (!err && fs.existsSync(thumbJpg) && fs.statSync(thumbJpg).size > 1000) {
                res.writeHead(200, {
                  'Content-Type': 'image/jpeg',
                  'Access-Control-Allow-Origin': '*',
                  'Cache-Control': 'public, max-age=604800'
                });
                const stream = fs.createReadStream(thumbJpg);
                req.on('close', () => stream.destroy());
                return stream.pipe(res);
              } else {
                const title = cleanTitle(path.basename(targetPath));
                const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="600" height="600" viewBox="0 0 600 600">
                  <rect width="600" height="600" fill="#0d0d11"/>
                  <circle cx="300" cy="300" r="280" fill="none" stroke="#22222e" stroke-width="2"/>
                  <circle cx="300" cy="300" r="200" fill="none" stroke="#2a2a38" stroke-width="1"/>
                  <circle cx="300" cy="300" r="110" fill="#161622" stroke="#d4af37" stroke-width="2"/>
                  <circle cx="300" cy="300" r="16" fill="#0d0d11" stroke="#555" stroke-width="2"/>
                  <text x="300" y="240" font-family="-apple-system, sans-serif" font-size="20" font-weight="bold" fill="#ffffff" text-anchor="middle">${title.slice(0, 30)}</text>
                  <text x="300" y="270" font-family="-apple-system, monospace" font-size="12" fill="#d4af37" text-anchor="middle" letter-spacing="3">ANALOGUE MASTER</text>
                  <text x="300" y="380" font-family="-apple-system, monospace" font-size="11" fill="#777788" text-anchor="middle" letter-spacing="2">VESPER SOVEREIGN ACOUSTICS</text>
                </svg>`;
                res.writeHead(200, {
                  'Content-Type': 'image/svg+xml',
                  'Access-Control-Allow-Origin': '*',
                  'Cache-Control': 'public, max-age=604800'
                });
                return res.end(svg);
              }
            });
            return;
          }

          // Case 5: PDF file -> Render page 1 via macOS sips
          if (ext === '.pdf') {
            execFile('sips', ['-s', 'format', 'jpeg', targetPath, '--out', thumbJpg], (err) => {
              if (!err && fs.existsSync(thumbJpg)) {
                res.writeHead(200, {
                  'Content-Type': 'image/jpeg',
                  'Access-Control-Allow-Origin': '*',
                  'Cache-Control': 'public, max-age=604800'
                });
                const stream = fs.createReadStream(thumbJpg);
                req.on('close', () => stream.destroy());
                return stream.pipe(res);
              } else {
                res.statusCode = 404;
                return res.end('Cannot render PDF page');
              }
            });
            return;
          }

          res.statusCode = 404;
          res.end('No thumbnail available');
        } catch (err: any) {
          res.statusCode = 500;
          res.end('Thumbnail error: ' + err.message);
        }
      });

      // 1. Get system quick paths (including workspace Library folder)
      server.middlewares.use('/api/fs/quick-dirs', (_req, res) => {
        const home = os.homedir();
        const workspaceLibrary = path.resolve(process.cwd(), 'Library');
        const dirs = [
          { 
            name: 'LaCie 4TB Media Vault', 
            path: '/Volumes/LaCie', 
            exists: fs.existsSync('/Volumes/LaCie'),
            isFeatured: true 
          },
          { 
            name: 'LaCie Feature Movies', 
            path: '/Volumes/LaCie/Home Post HS/Movies', 
            exists: fs.existsSync('/Volumes/LaCie/Home Post HS/Movies'),
            isFeatured: true 
          },
          { 
            name: 'LaCie Music & Playlists', 
            path: '/Volumes/LaCie/Home Post HS/Music', 
            exists: fs.existsSync('/Volumes/LaCie/Home Post HS/Music'),
            isFeatured: true 
          },
          { 
            name: 'LaCie Reed College Media', 
            path: '/Volumes/LaCie/Reed/Media', 
            exists: fs.existsSync('/Volumes/LaCie/Reed/Media'),
            isFeatured: true 
          },
          { 
            name: 'LaCie Meera Champagne Photos (Nikon RAW)', 
            path: '/Volumes/LaCie/Meera_champagne_photos', 
            exists: fs.existsSync('/Volumes/LaCie/Meera_champagne_photos'),
            isFeatured: true 
          },
          { 
            name: 'Workspace Library Folder (Books & PDFs)', 
            path: workspaceLibrary, 
            exists: fs.existsSync(workspaceLibrary),
            isFeatured: true 
          },
          { name: 'Movies', path: path.join(home, 'Movies'), exists: fs.existsSync(path.join(home, 'Movies')) },
          { name: 'Downloads', path: path.join(home, 'Downloads'), exists: fs.existsSync(path.join(home, 'Downloads')) },
          { name: 'Pictures', path: path.join(home, 'Pictures'), exists: fs.existsSync(path.join(home, 'Pictures')) },
          { name: 'Music', path: path.join(home, 'Music'), exists: fs.existsSync(path.join(home, 'Music')) },
          { name: 'Desktop', path: path.join(home, 'Desktop'), exists: fs.existsSync(path.join(home, 'Desktop')) },
          { name: 'Home (~)', path: home, exists: true }
        ];
        res.setHeader('Content-Type', 'application/json');
        res.end(JSON.stringify(dirs));
      });

      // 2. Open file natively with macOS default player / Books / Preview
      server.middlewares.use('/api/fs/open', (req, res) => {
        try {
          const parsed = url.parse(req.url || '', true);
          const rawPath = parsed.query.path as string;
          const targetPath = resolveTarget(rawPath);
          if (targetPath && fs.existsSync(targetPath)) {
            execFile('open', [targetPath], (err) => {
              if (err) console.warn('Failed to open native player/viewer:', err);
            });
            res.setHeader('Content-Type', 'application/json');
            res.end(JSON.stringify({ success: true, path: targetPath }));
          } else {
            res.statusCode = 404;
            res.end(JSON.stringify({ error: 'File not found' }));
          }
        } catch (e: any) {
          res.statusCode = 500;
          res.end(JSON.stringify({ error: e.message }));
        }
      });

      // 3. Reveal in macOS Finder
      server.middlewares.use('/api/fs/reveal', (req, res) => {
        try {
          const parsed = url.parse(req.url || '', true);
          const rawPath = parsed.query.path as string;
          const targetPath = resolveTarget(rawPath);
          if (targetPath && fs.existsSync(targetPath)) {
            execFile('open', ['-R', targetPath], () => {});
            res.setHeader('Content-Type', 'application/json');
            res.end(JSON.stringify({ success: true, path: targetPath }));
          } else {
            res.statusCode = 404;
            res.end(JSON.stringify({ error: 'File not found' }));
          }
        } catch (e: any) {
          res.statusCode = 500;
          res.end(JSON.stringify({ error: e.message }));
        }
      });

      // 4. Browse directory items
      server.middlewares.use('/api/fs/browse', (req, res) => {
        try {
          const parsed = url.parse(req.url || '', true);
          let dirPath = (parsed.query.dir as string) || os.homedir();

          if (dirPath.startsWith('~')) {
            dirPath = path.join(os.homedir(), dirPath.slice(1));
          }

          if (!fs.existsSync(dirPath)) {
            res.statusCode = 404;
            res.setHeader('Content-Type', 'application/json');
            return res.end(JSON.stringify({ error: 'Directory does not exist' }));
          }

          const entries = fs.readdirSync(dirPath, { withFileTypes: true });
          const items = [];

          for (const ent of entries) {
            if (ent.name.startsWith('.')) continue;
            const fullPath = path.join(dirPath, ent.name);
            const isDir = ent.isDirectory();
            const ext = path.extname(ent.name).toLowerCase();

            let mediaType: string | null = null;
            if (VIDEO_EXTS.includes(ext)) mediaType = 'movie';
            else if (AUDIO_EXTS.includes(ext)) mediaType = 'audio';
            else if (PHOTO_EXTS.includes(ext)) mediaType = 'photo';
            else if (BOOK_EXTS.includes(ext)) mediaType = 'book';

            items.push({
              name: ent.name,
              fullPath,
              isDirectory: isDir,
              mediaType,
              ext
            });
          }

          items.sort((a, b) => {
            if (a.isDirectory && !b.isDirectory) return -1;
            if (!a.isDirectory && b.isDirectory) return 1;
            return a.name.localeCompare(b.name);
          });

          res.setHeader('Content-Type', 'application/json');
          res.end(JSON.stringify({ currentDir: dirPath, parentDir: path.dirname(dirPath), items }));
        } catch (err: any) {
          res.statusCode = 500;
          res.setHeader('Content-Type', 'application/json');
          res.end(JSON.stringify({ error: err.message }));
        }
      });

      // 5. Scan directory recursively for media items
      server.middlewares.use('/api/fs/scan', (req, res) => {
        try {
          const parsed = url.parse(req.url || '', true);
          let targetDir = (parsed.query.dir as string) || os.homedir();

          if (targetDir.startsWith('~')) {
            targetDir = path.join(os.homedir(), targetDir.slice(1));
          }

          if (!fs.existsSync(targetDir)) {
            res.statusCode = 404;
            res.setHeader('Content-Type', 'application/json');
            return res.end(JSON.stringify({ error: 'Directory not found' }));
          }

          const results: any[] = [];
          const maxFiles = 300;

          function walk(dir: string, depth = 0) {
            if (depth > 4 || results.length >= maxFiles) return;
            try {
              const entries = fs.readdirSync(dir, { withFileTypes: true });
              for (const ent of entries) {
                if (ent.name.startsWith('.')) continue;
                const fullPath = path.join(dir, ent.name);
                if (ent.isDirectory()) {
                  walk(fullPath, depth + 1);
                } else if (ent.isFile()) {
                  const ext = path.extname(ent.name).toLowerCase();
                  let mediaType: string | null = null;
                  if (VIDEO_EXTS.includes(ext)) mediaType = 'movie';
                  else if (AUDIO_EXTS.includes(ext)) mediaType = 'audio';
                  else if (PHOTO_EXTS.includes(ext)) mediaType = 'photo';
                  else if (BOOK_EXTS.includes(ext)) mediaType = 'book';

                  if (mediaType) {
                    try {
                      const stat = fs.statSync(fullPath);
                      let title = cleanTitle(ent.name);
                      const streamUrl = `/api/fs/stream?path=${encodeURIComponent(fullPath)}`;

                      let poster = '';
                      let author = path.basename(path.dirname(fullPath));
                      let category = mediaType === 'movie' ? 'Cinema' : mediaType === 'audio' ? 'Acoustics' : mediaType === 'photo' ? 'Exhibition' : 'The Library';
                      let genres = [mediaType.toUpperCase(), 'Mac Vault'];

                      if (mediaType === 'photo') {
                        poster = streamUrl;
                      } else if (mediaType === 'movie') {
                        poster = `/api/fs/thumbnail?path=${encodeURIComponent(fullPath)}`;
                      } else if (mediaType === 'audio') {
                        poster = `/api/fs/thumbnail?path=${encodeURIComponent(fullPath)}`;
                      } else {
                        // Check for generated or known covers for books
                        const lowerName = ent.name.toLowerCase();
                        if (lowerName.includes('investments')) {
                          title = 'Investments (13th Edition)';
                          author = 'Zvi Bodie, Alex Kane, Alan J. Marcus';
                          poster = '/covers/investments_cover.jpg';
                          category = 'Finance & Portfolio Theory';
                          genres = ['Finance', 'Economics', 'Portfolio Theory', 'McGraw Hill', 'PDF Master'];
                        } else if (lowerName.includes('p231')) {
                          title = 'P231 Laboratory Manual';
                          author = 'Department of Physics';
                          poster = '/covers/p231_cover.jpg';
                          category = 'Experimental Physics';
                          genres = ['Physics', 'Laboratory Sciences', 'Electromagnetism', 'Academic', 'PDF Master'];
                        } else if (lowerName.includes('paca') || lowerName.includes('contemporary art')) {
                          title = 'The Photograph as Contemporary Art';
                          author = 'Charlotte Cotton';
                          poster = '/covers/paca_cover.jpg';
                          category = 'Contemporary Visual Art';
                          genres = ['Contemporary Art', 'Photography', 'Visual Culture', 'Monograph', 'PDF Master'];
                        } else if (lowerName.includes('frankenstein')) {
                          poster = '/covers/frankenstein_cover.jpg';
                        } else if (lowerName.includes('dracula')) {
                          poster = '/covers/dracula_cover.jpg';
                        } else if (lowerName.includes('gatsby')) {
                          poster = '/covers/great_gatsby_cover.jpg';
                        } else if (lowerName.includes('metamorphosis')) {
                          poster = '/covers/metamorphosis_cover.jpg';
                        } else if (lowerName.includes('moby')) {
                          poster = '/covers/moby_dick_cover.jpg';
                        } else if (lowerName.includes('alice')) {
                          poster = '/covers/alice_in_wonderland_cover.jpg';
                        } else if (lowerName.includes('meditations')) {
                          poster = '/covers/meditations_cover.jpg';
                        } else if (lowerName.includes('art_of_war') || lowerName.includes('sun_tzu')) {
                          poster = '/covers/art_of_war_cover.jpg';
                        } else if (lowerName.includes('sherlock')) {
                          poster = '/covers/sherlock_holmes_cover.jpg';
                        } else {
                          poster = `/api/fs/thumbnail?path=${encodeURIComponent(fullPath)}`;
                          genres = ['Literature', 'Local Library', 'PDF Master'];
                        }
                      }

                      results.push({
                        id: `mac_${Buffer.from(fullPath).toString('base64url').slice(0, 16)}`,
                        title,
                        type: mediaType,
                        category,
                        genres,
                        backdropUrl: poster,
                        posterUrl: poster,
                        contentUrl: streamUrl,
                        year: new Date(stat.mtime).getFullYear(),
                        ageRating: ext.toUpperCase().replace('.', ''),
                        duration: `${(stat.size / (1024 * 1024)).toFixed(1)} MB`,
                        description: `Local sovereign file located at: ${fullPath}`,
                        directorOrAuthor: author,
                        resolution: stat.size > 1.5 * 1024 * 1024 * 1024 ? '4K Ultra HD' : '1080p Full HD',
                        audioFormat: ext === '.flac' ? 'FLAC Lossless 96kHz/24bit' : 'Stereo Master',
                        ratingScore: 9.9,
                        studiosOrImprint: 'Local SSD Storage',
                        isLocal: true,
                        localPath: fullPath,
                        fileSizeBytes: stat.size,
                        dateAdded: stat.mtimeMs,
                        progress: 0,
                        isFavorite: false,
                        inWatchlist: false
                      });
                    } catch {}
                  }
                }
              }
            } catch {}
          }

          walk(targetDir);

          res.setHeader('Content-Type', 'application/json');
          res.end(JSON.stringify({ directory: targetDir, totalFound: results.length, items: results }));
        } catch (err: any) {
          res.statusCode = 500;
          res.setHeader('Content-Type', 'application/json');
          res.end(JSON.stringify({ error: err.message }));
        }
      });

      // 5.5 Video & Audio Media Info Inspector (ffprobe)
      server.middlewares.use('/api/fs/video-info', (req, res) => {
        try {
          const parsed = url.parse(req.url || '', true);
          const rawPath = parsed.query.path as string;
          const targetPath = resolveTarget(rawPath);

          res.setHeader('Access-Control-Allow-Origin', '*');
          res.setHeader('Content-Type', 'application/json');

          if (!targetPath || !fs.existsSync(targetPath)) {
            res.statusCode = 404;
            return res.end(JSON.stringify({ error: 'File not found' }));
          }

          execFile('ffprobe', [
            '-v', 'quiet',
            '-print_format', 'json',
            '-show_format',
            '-show_streams',
            targetPath
          ], (err, stdout) => {
            if (err) {
              return res.end(JSON.stringify({
                path: targetPath,
                hasVideo: true,
                hardwareEncoder: 'Apple VideoToolbox H.264',
                video: { codec: 'h264', width: 1920, height: 1080, fps: '24' },
                audio: [{ track: 1, codec: 'aac', channels: 2, channelLayout: 'stereo', title: 'Stereo Track' }]
              }));
            }
            try {
              const data = JSON.parse(stdout);
              const videoStream = data.streams?.find((s: any) => s.codec_type === 'video');
              const audioStreams = data.streams?.filter((s: any) => s.codec_type === 'audio') || [];

              return res.end(JSON.stringify({
                path: targetPath,
                format: data.format?.format_name,
                duration: parseFloat(data.format?.duration || '0'),
                bitrate: parseInt(data.format?.bit_rate || '0', 10),
                hardwareEncoder: 'Apple VideoToolbox H.264 / HEVC',
                video: videoStream ? {
                  codec: videoStream.codec_name,
                  profile: videoStream.profile,
                  width: videoStream.width,
                  height: videoStream.height,
                  fps: videoStream.r_frame_rate,
                  pixFmt: videoStream.pix_fmt,
                  aspectRatio: videoStream.display_aspect_ratio || `${videoStream.width}:${videoStream.height}`
                } : null,
                audio: audioStreams.map((a: any, i: number) => ({
                  index: a.index,
                  track: i + 1,
                  codec: a.codec_name,
                  channels: a.channels,
                  channelLayout: a.channel_layout || (a.channels === 6 ? '5.1' : 'stereo'),
                  sampleRate: a.sample_rate,
                  bitrate: a.bit_rate,
                  language: a.tags?.language || 'und',
                  title: a.tags?.title || `Track ${i + 1} (${a.codec_name?.toUpperCase() || 'Audio'})`
                }))
              }));
            } catch {
              return res.end(JSON.stringify({ error: 'Failed to parse probe data' }));
            }
          });
        } catch (e: any) {
          res.statusCode = 500;
          res.end(JSON.stringify({ error: e.message }));
        }
      });

      // 6. Native Streaming Endpoint with Fast FFmpeg Transmuxing & HTTP Range Support
      server.middlewares.use('/api/fs/stream', (req, res) => {
        try {
          const parsed = url.parse(req.url || '', true);
          const rawPath = parsed.query.path as string;
          const targetPath = resolveTarget(rawPath);
          const forceTransmux = parsed.query.transmux === '1';
          const qualityParam = (parsed.query.quality as string) || '';
          const codecParam = (parsed.query.codec as string) || (parsed.query.vcodec as string) || 'h264';
          const audioBitrateParam = (parsed.query.ab as string) || '256k';
          const seekSecParam = parseFloat((parsed.query.ss as string) || '0');
          const isEncodeMode = parsed.query.encode === '1' || (qualityParam && qualityParam !== 'original');

          if (!targetPath || !fs.existsSync(targetPath)) {
            res.statusCode = 404;
            return res.end('File not found');
          }

          const ext = path.extname(targetPath).toLowerCase();

          // Enable CORS
          res.setHeader('Access-Control-Allow-Origin', '*');

          // Case RAW Photo: If Nikon NEF, Apple HEIC, or Canon CR2, auto-convert & cache to JPEG for instant browser display
          if (ext === '.nef' || ext === '.heic' || ext === '.cr2') {
            const rawHash = Buffer.from(targetPath).toString('base64url').slice(0, 32);
            const cachedJpg = path.join(RAW_CACHE_DIR, `${rawHash}.jpg`);

            if (fs.existsSync(cachedJpg)) {
              const fileStream = fs.createReadStream(cachedJpg);
              req.on('close', () => fileStream.destroy());
              res.writeHead(200, {
                'Content-Type': 'image/jpeg',
                'Access-Control-Allow-Origin': '*',
                'Cache-Control': 'public, max-age=31536000'
              });
              return fileStream.pipe(res);
            }

            // Convert on the fly via macOS sips
            execFile('sips', ['-s', 'format', 'jpeg', targetPath, '--out', cachedJpg], (err) => {
              if (!err && fs.existsSync(cachedJpg)) {
                const fileStream = fs.createReadStream(cachedJpg);
                req.on('close', () => fileStream.destroy());
                res.writeHead(200, {
                  'Content-Type': 'image/jpeg',
                  'Access-Control-Allow-Origin': '*',
                  'Cache-Control': 'public, max-age=31536000'
                });
                fileStream.pipe(res);
              } else {
                console.error('[RAW Conversion Error]', err);
                if (!res.headersSent) {
                  res.statusCode = 500;
                  res.end('Failed to convert RAW photo');
                }
              }
            });
            return;
          }

          const isNonNative = NON_NATIVE_CONTAINERS.includes(ext) || forceTransmux || isEncodeMode;

          // Case A: Hardware VideoToolbox Transcoding or MKV / AVI / TS stream-copy via FFmpeg
          if (isNonNative) {
            res.writeHead(200, {
              'Content-Type': 'video/mp4',
              'Cache-Control': 'no-cache, no-store, must-revalidate',
              'Connection': 'keep-alive',
              'Access-Control-Allow-Origin': '*',
              'X-Video-Codec': codecParam,
              'X-Video-Quality': qualityParam || 'original',
              'X-Hardware-Encoder': 'VideoToolbox'
            });

            const ffmpegArgs: string[] = [
              '-hide_banner',
              '-loglevel', 'error',
              '-err_detect', '+ignore_err',
            ];

            // If seeking in transcoded stream, -ss before -i is instantaneous keyframe seek
            if (!isNaN(seekSecParam) && seekSecParam > 0) {
              ffmpegArgs.push('-ss', String(seekSecParam));
            }

            ffmpegArgs.push('-i', targetPath);

            // Determine video scaling and codec
            const isMov = ext === '.mov';
            if (!isEncodeMode && !isMov && (qualityParam === 'original' || !qualityParam)) {
              // Direct video stream copy (0% CPU)
              ffmpegArgs.push('-c:v', 'copy');
            } else {
              // Hardware-accelerated Apple VideoToolbox encoding
              const vEncoder = codecParam === 'hevc' ? 'hevc_videotoolbox' : 'h264_videotoolbox';
              ffmpegArgs.push('-c:v', vEncoder);

              const vfFilters: string[] = [];
              if (qualityParam === '1080p') {
                vfFilters.push('scale=min(1920\\,iw):-2');
                ffmpegArgs.push('-b:v', '6000k');
              } else if (qualityParam === '720p') {
                vfFilters.push('scale=min(1280\\,iw):-2');
                ffmpegArgs.push('-b:v', '3000k');
              } else if (qualityParam === '480p') {
                vfFilters.push('scale=min(854\\,iw):-2');
                ffmpegArgs.push('-b:v', '1500k');
              } else {
                // original resolution, re-encoded
                ffmpegArgs.push('-b:v', '6000k');
              }

              if (vfFilters.length > 0) {
                ffmpegArgs.push('-vf', vfFilters.join(','));
              }
            }

            // Audio track: direct stream copy if in original profile (resilient to bitstream errors), or universal AAC with reinit protection
            if (!isEncodeMode) {
              ffmpegArgs.push('-c:a', 'copy');
            } else {
              ffmpegArgs.push('-c:a', 'aac', '-b:a', audioBitrateParam, '-reinit_filter', '0');
            }

            // Live fragmented MP4 output for browser streaming
            ffmpegArgs.push(
              '-f', 'mp4',
              '-movflags', 'frag_keyframe+empty_moov+default_base_moof',
              'pipe:1'
            );

            const ffmpegProc = spawn(ffmpegPath, ffmpegArgs);

            ffmpegProc.stdout.pipe(res);

            ffmpegProc.stderr.on('data', (d) => {
              console.warn('[FFmpeg Stream Warning]', d.toString());
            });

            const killFfmpeg = () => {
              try {
                if (!ffmpegProc.killed) {
                  ffmpegProc.kill('SIGKILL');
                }
              } catch {}
            };

            req.on('close', killFfmpeg);
            res.on('close', killFfmpeg);
            res.on('finish', killFfmpeg);
            ffmpegProc.on('error', killFfmpeg);
            return;
          }

          // Case B: Native browser format (MP4, WebM, MP3, WAV, JPG, PDF) -> HTTP Range Streaming
          const stat = fs.statSync(targetPath);
          const fileSize = stat.size;
          const mimeType = getMimeType(targetPath);
          const range = req.headers.range;

          res.setHeader('Accept-Ranges', 'bytes');
          res.setHeader('Access-Control-Allow-Origin', '*');
          res.setHeader('Access-Control-Allow-Headers', 'Range, Accept-Ranges, Content-Range, Content-Type');
          res.setHeader('Access-Control-Expose-Headers', 'Content-Range, Content-Length, Accept-Ranges');

          if (range) {
            const parts = range.replace(/bytes=/, '').split('-');
            const start = parseInt(parts[0], 10);
            const isBounded = Boolean(parts[1] && parts[1].trim() !== '');
            let end = isBounded ? parseInt(parts[1], 10) : fileSize - 1;

            if (isNaN(start) || start >= fileSize) {
              res.statusCode = 416;
              res.setHeader('Content-Range', `bytes */${fileSize}`);
              return res.end();
            }

            if (end >= fileSize) {
              end = fileSize - 1;
            }

            // For unbounded requests ("bytes=0-"), cap chunk window to 16MB to prevent holding a 7GB stream open indefinitely
            // For bounded requests (like browser fetching the 7.5MB moov atom at EOF), NEVER truncate client-requested range!
            const UNBOUNDED_CHUNK = 16 * 1024 * 1024;
            if (!isBounded && end - start + 1 > UNBOUNDED_CHUNK) {
              end = start + UNBOUNDED_CHUNK - 1;
            }

            const chunksize = end - start + 1;
            const fileStream = fs.createReadStream(targetPath, { start, end });

            // Abort stream immediately if client disconnects or seeks
            req.on('close', () => {
              fileStream.destroy();
            });
            res.on('close', () => {
              fileStream.destroy();
            });

            fileStream.on('error', (err) => {
              console.error('[Stream Error]', err.message);
              if (!res.headersSent) res.statusCode = 500;
              res.end();
            });

            res.writeHead(206, {
              'Content-Range': `bytes ${start}-${end}/${fileSize}`,
              'Accept-Ranges': 'bytes',
              'Content-Length': chunksize,
              'Content-Type': mimeType,
              'Cache-Control': 'no-cache',
            });

            fileStream.pipe(res);
          } else {
            // Standard HTTP 200 response when client does not send a Range header
            const fileStream = fs.createReadStream(targetPath);
            req.on('close', () => {
              fileStream.destroy();
            });
            res.on('close', () => {
              fileStream.destroy();
            });

            fileStream.on('error', (err) => {
              console.error('[Stream Error]', err.message);
              if (!res.headersSent) res.statusCode = 500;
              res.end();
            });

            res.writeHead(200, {
              'Content-Length': fileSize,
              'Content-Type': mimeType,
              'Accept-Ranges': 'bytes',
              'Cache-Control': 'no-cache',
            });

            fileStream.pipe(res);
          }
        } catch (err: any) {
          res.statusCode = 500;
          res.end('Streaming error: ' + err.message);
        }
      });
    }
  };
}
