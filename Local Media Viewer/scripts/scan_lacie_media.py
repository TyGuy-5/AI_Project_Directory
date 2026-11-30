import os
import json
import mimetypes

LACIE_ROOT = '/Volumes/LaCie'

VIDEO_EXTS = {'.mp4', '.m4v', '.mov', '.mkv', '.avi', '.ts', '.wmv', '.flv'}
AUDIO_EXTS = {'.mp3', '.m4a', '.flac', '.wav', '.aac', '.ogg', '.aiff'}
PHOTO_EXTS = {'.jpg', '.jpeg', '.png', '.heic', '.webp', '.nef', '.cr2', '.dng'}
DOC_EXTS = {'.pdf', '.epub', '.txt', '.md', '.docx'}

media = {
    'videos': [],
    'audio': [],
    'photos': [],
    'documents': []
}

for root, dirs, files in os.walk(LACIE_ROOT):
    # skip system / trash / spotlight folders
    if any(p in root for p in ['.Spotlight', '.Trashes', '.TemporaryItems', '.fseventsd']):
        continue
    for f in files:
        if f.startswith('._') or f.startswith('.'):
            continue
        ext = os.path.splitext(f)[1].lower()
        full_path = os.path.join(root, f)
        try:
            stat = os.stat(full_path)
            size_mb = round(stat.st_size / (1024 * 1024), 2)
            rel_dir = os.path.relpath(root, LACIE_ROOT)
            item = {
                'filename': f,
                'path': full_path,
                'rel_dir': rel_dir,
                'size_mb': size_mb,
                'size_bytes': stat.st_size,
                'ext': ext
            }
            if ext in VIDEO_EXTS:
                media['videos'].append(item)
            elif ext in AUDIO_EXTS:
                media['audio'].append(item)
            elif ext in PHOTO_EXTS:
                media['photos'].append(item)
            elif ext in DOC_EXTS:
                media['documents'].append(item)
        except Exception:
            pass

print(f"Scanned {LACIE_ROOT}:")
print(f"  Videos: {len(media['videos'])}")
print(f"  Audio: {len(media['audio'])}")
print(f"  Photos: {len(media['photos'])}")
print(f"  Documents: {len(media['documents'])}")

# Output summary of major items
print("\n--- VIDEOS ---")
for v in sorted(media['videos'], key=lambda x: -x['size_mb'])[:25]:
    print(f"[{v['size_mb']} MB] {v['filename']} ({v['rel_dir']})")

print("\n--- AUDIO ---")
for a in sorted(media['audio'], key=lambda x: -x['size_mb'])[:25]:
    print(f"[{a['size_mb']} MB] {a['filename']} ({a['rel_dir']})")

print("\n--- DOCUMENTS ---")
for d in sorted(media['documents'], key=lambda x: -x['size_mb'])[:25]:
    print(f"[{d['size_mb']} MB] {d['filename']} ({d['rel_dir']})")

print("\n--- PHOTO FOLDERS ---")
photo_dirs = {}
for p in media['photos']:
    photo_dirs[p['rel_dir']] = photo_dirs.get(p['rel_dir'], 0) + 1
for pd, count in sorted(photo_dirs.items(), key=lambda x: -x[1])[:10]:
    print(f"{pd}: {count} photos")

with open('lacie_media_inventory.json', 'w') as out:
    json.dump(media, out, indent=2)
