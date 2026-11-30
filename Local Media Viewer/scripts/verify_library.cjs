const fs = require('fs');
const path = require('path');
const url = require('url');

const tsPath = path.resolve(__dirname, '../src/data/mockCuratedLibrary.ts');
const rawTs = fs.readFileSync(tsPath, 'utf8');

// Strip TypeScript type annotations to evaluate in Node
const jsCode = rawTs
  .replace(/import\s+[^;]+;/g, '')
  .replace(/export\s+const\s+(\w+)\s*:\s*[^=]+=/g, 'const $1 =')
  .replace(/export\s+const\s+(\w+)\s*=/g, 'const $1 =')
  + '\nmodule.exports = { BRAND_HUBS, CURATED_MEDIA };';

const tempJsPath = path.resolve(__dirname, 'temp_eval_lib.cjs');
fs.writeFileSync(tempJsPath, jsCode, 'utf8');

let library;
try {
  library = require(tempJsPath);
} finally {
  if (fs.existsSync(tempJsPath)) fs.unlinkSync(tempJsPath);
}

const { BRAND_HUBS, CURATED_MEDIA } = library;

console.log('--- CURATED LIBRARY VERIFICATION REPORT ---');
console.log(`Total Curated Media Items: ${CURATED_MEDIA.length}`);
console.log(`Total Hub Definitions: ${BRAND_HUBS.length}`);

// 1. Check ID uniqueness
const ids = new Set();
const duplicateIds = [];
for (const item of CURATED_MEDIA) {
  if (ids.has(item.id)) duplicateIds.push(item.id);
  ids.add(item.id);
}
console.log(`Unique IDs check: ${duplicateIds.length === 0 ? 'PASS (0 duplicate IDs)' : 'FAIL: ' + duplicateIds.join(', ')}`);

// 2. Check contentUrl uniqueness across all items
const contentUrls = new Map();
const duplicateContentUrls = [];
for (const item of CURATED_MEDIA) {
  if (contentUrls.has(item.contentUrl)) {
    duplicateContentUrls.push({
      url: item.contentUrl,
      items: [contentUrls.get(item.contentUrl), item.title]
    });
  } else {
    contentUrls.set(item.contentUrl, item.title);
  }
}
if (duplicateContentUrls.length === 0) {
  console.log(`Item contentUrl uniqueness: PASS (Every single title has a distinct URL)`);
} else {
  console.log(`Item contentUrl uniqueness: FAIL (${duplicateContentUrls.length} duplicates)`);
  for (const d of duplicateContentUrls) {
    console.log(`  - URL: ${d.url} shared by: ${d.items.join(' vs ')}`);
  }
}

// 3. Check episode videoUrl uniqueness across all series
const episodeUrls = new Map();
const duplicateEpisodeUrls = [];
for (const item of CURATED_MEDIA) {
  if (item.episodes) {
    for (const ep of item.episodes) {
      if (episodeUrls.has(ep.videoUrl)) {
        duplicateEpisodeUrls.push({
          url: ep.videoUrl,
          episodes: [episodeUrls.get(ep.videoUrl), `${item.title} -> ${ep.title}`]
        });
      } else {
        episodeUrls.set(ep.videoUrl, `${item.title} -> ${ep.title}`);
      }
    }
  }
}
if (duplicateEpisodeUrls.length === 0) {
  console.log(`Episode videoUrl uniqueness: PASS (All episodes have distinct URLs)`);
} else {
  console.log(`Episode videoUrl uniqueness: FAIL (${duplicateEpisodeUrls.length} duplicates)`);
  for (const d of duplicateEpisodeUrls) {
    console.log(`  - URL: ${d.url} shared by: ${d.episodes.join(' vs ')}`);
  }
}

// 4. Check disk existence of referenced local files
console.log('\n--- DISK RESOLUTION CHECK ---');
const projectRoot = path.resolve(__dirname, '..');
let checkedFiles = 0;
let missingFiles = [];

for (const item of CURATED_MEDIA) {
  const checkUrl = (targetUrl, label) => {
    if (!targetUrl) return;
    if (targetUrl.startsWith('http://') || targetUrl.startsWith('https://')) return; // Remote ok
    checkedFiles++;

    let targetDiskPath = null;
    if (targetUrl.startsWith('/api/fs/stream?path=')) {
      const parsed = url.parse(targetUrl, true);
      targetDiskPath = parsed.query.path;
      if (targetDiskPath && !fs.existsSync(targetDiskPath)) {
        const tryPlus = targetDiskPath.replace(/  /g, ' + ');
        if (fs.existsSync(tryPlus)) targetDiskPath = tryPlus;
      }
    } else if (targetUrl.startsWith('/library-files/')) {
      const slug = decodeURIComponent(targetUrl.replace('/library-files/', '')).toLowerCase();
      let resolvedFile = null;
      const libraryDir = path.join(projectRoot, 'Library');

      if (slug.includes('investments')) {
        const files = fs.readdirSync(libraryDir);
        const match = files.find(f => f.toLowerCase().includes('investments'));
        if (match) resolvedFile = path.join(libraryDir, match);
      } else if (slug.includes('p231')) {
        const files = fs.readdirSync(libraryDir);
        const match = files.find(f => f.toLowerCase().includes('p231'));
        if (match) resolvedFile = path.join(libraryDir, match);
      } else if (slug.includes('paca')) {
        const files = fs.readdirSync(libraryDir);
        const match = files.find(f => f.toLowerCase().includes('paca'));
        if (match) resolvedFile = path.join(libraryDir, match);
      } else if (slug.includes('swamp') || slug.includes('cooler')) {
        const lacieDoc = '/Volumes/LaCie/Reed/TCM/Swamp cooler docs.pdf';
        if (fs.existsSync(lacieDoc)) resolvedFile = lacieDoc;
      } else if (slug.includes('tcm') || slug.includes('poster')) {
        const lacieDoc = '/Volumes/LaCie/Reed/TCM/TCM Poster.pdf';
        if (fs.existsSync(lacieDoc)) resolvedFile = lacieDoc;
      } else if (slug.includes('maze') || slug.includes('cnc')) {
        const lacieDoc = '/Volumes/LaCie/Reed/TCM/CNC_Maze_v1 Drawing v3.pdf';
        if (fs.existsSync(lacieDoc)) resolvedFile = lacieDoc;
      } else {
        const direct = path.join(libraryDir, slug);
        if (fs.existsSync(direct)) resolvedFile = direct;
      }

      if (resolvedFile && fs.existsSync(resolvedFile)) {
        return; // Valid!
      } else {
        missingFiles.push({ label, path: targetUrl + ` (unresolved by middleware)` });
        return;
      }
    } else if (targetUrl.startsWith('/')) {
      // Served from public/
      const pubPath = path.join(projectRoot, 'public', targetUrl);
      if (fs.existsSync(pubPath)) {
        return; // Valid
      } else {
        missingFiles.push({ label, path: targetUrl });
        return;
      }
    }

    if (targetDiskPath) {
      if (!fs.existsSync(targetDiskPath)) {
        missingFiles.push({ label, path: targetDiskPath });
      }
    }
  };

  checkUrl(item.contentUrl, `${item.title} (contentUrl)`);
  if (item.previewVideoUrl) checkUrl(item.previewVideoUrl, `${item.title} (previewVideoUrl)`);
  if (item.episodes) {
    for (const ep of item.episodes) {
      checkUrl(ep.videoUrl, `${item.title} -> ${ep.title} (videoUrl)`);
    }
  }
}

console.log(`Total disk references verified: ${checkedFiles}`);
if (missingFiles.length === 0) {
  console.log(`Disk resolution: PASS (All ${checkedFiles} files confirmed present on disk!)`);
} else {
  console.log(`Disk resolution: FAIL (${missingFiles.length} missing files)`);
  for (const m of missingFiles) {
    console.log(`  - [${m.label}] ${m.path}`);
  }
}

// 5. Hub breakdown
console.log('\n--- HUB MEDIA DISTRIBUTION ---');
const hubCounts = {};
for (const item of CURATED_MEDIA) {
  const hub = item.type === 'movie' ? 'Movies' :
              item.type === 'series' ? 'TV Shows' :
              item.type === 'book' ? 'Books' :
              item.type === 'photo' ? 'Photos' :
              item.type === 'audio' ? 'Music' : item.type;
  hubCounts[hub] = (hubCounts[hub] || 0) + 1;
}
for (const [hub, count] of Object.entries(hubCounts)) {
  console.log(`  ${hub.padEnd(15)}: ${count} curated titles`);
}
