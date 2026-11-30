import os
import json
import subprocess

TARGET_DIRS = [
    '/Volumes/LaCie/Home Post HS/Movies',
    '/Volumes/LaCie/Home Post HS/Music',
    '/Volumes/LaCie/Home Post HS/07-20-25_nora_emilie_kate_photos',
    "/Volumes/LaCie/Home Post HS/O'ahu 05-24-25",
    '/Volumes/LaCie/Home Post HS/Boat day! Felmans cabin surfing 08-10-25',
    '/Volumes/LaCie/Home Post HS/alaska trip',
    '/Volumes/LaCie/Home Post HS/alaska family trip',
    '/Volumes/LaCie/Reed/Media',
    '/Volumes/LaCie/Reed/Coast w: Brendan Cami Lily 11:16:25',
    '/Volumes/LaCie/Reed/Flying with jesse 11:15:25',
    '/Volumes/LaCie/Reed/Grad photos',
    '/Volumes/LaCie/Reed/Photo walk with Az Nov 23, 2025 ',
    '/Volumes/LaCie/Reed/Sunrise movement Photos',
    '/Volumes/LaCie/Reed/TCM',
    '/Volumes/LaCie/HIGHSCHOOL/Media',
    '/Volumes/LaCie/Media.localized',
    '/Volumes/LaCie/Meera_champagne_photos'
]

VIDEO_EXTS = {'.mp4', '.m4v', '.mov', '.mkv', '.avi', '.ts', '.wmv'}
AUDIO_EXTS = {'.mp3', '.m4a', '.flac', '.wav', '.aac', '.ogg'}
PHOTO_EXTS = {'.jpg', '.jpeg', '.png', '.heic', '.webp', '.nef', '.dng'}
DOC_EXTS = {'.pdf', '.epub', '.docx', '.txt'}

media = {
    'videos': [],
    'audio': [],
    'photos': [],
    'documents': []
}

for d in TARGET_DIRS:
    if not os.path.exists(d):
        continue
    for root, _, files in os.walk(d):
        for f in files:
            if f.startswith('._') or f.startswith('.'):
                continue
            ext = os.path.splitext(f)[1].lower()
            full_path = os.path.join(root, f)
            try:
                stat = os.stat(full_path)
                sz_mb = round(stat.st_size / (1024 * 1024), 2)
                item = {
                    'title': os.path.splitext(f)[0].replace('_', ' ').replace('-', ' ').strip(),
                    'filename': f,
                    'path': full_path,
                    'parent': os.path.basename(root),
                    'size_mb': sz_mb,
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

print(f"Targeted Scan Complete:")
print(f"  Videos: {len(media['videos'])}")
print(f"  Audio: {len(media['audio'])}")
print(f"  Photos: {len(media['photos'])}")
print(f"  Documents: {len(media['documents'])}")

print("\n--- VIDEOS ---")
for v in sorted(media['videos'], key=lambda x: -x['size_mb']):
    print(f"[{v['size_mb']} MB] {v['filename']} (in {v['parent']})")

print("\n--- AUDIO HIGHLIGHTS ---")
for a in sorted(media['audio'], key=lambda x: -x['size_mb'])[:30]:
    print(f"[{a['size_mb']} MB] {a['filename']} (in {a['parent']})")

print("\n--- DOCUMENTS ---")
for doc in sorted(media['documents'], key=lambda x: -x['size_mb']):
    print(f"[{doc['size_mb']} MB] {doc['filename']}")

with open('lacie_targeted_media.json', 'w') as out:
    json.dump(media, out, indent=2)
