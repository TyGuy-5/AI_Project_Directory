import os
import sys
import ssl
import urllib.request
import subprocess

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOVIES_DIR = os.path.join(BASE_DIR, 'public', 'media', 'movies')
AUDIO_DIR = os.path.join(BASE_DIR, 'public', 'media', 'audio')
COVERS_DIR = os.path.join(BASE_DIR, 'public', 'covers')

os.makedirs(MOVIES_DIR, exist_ok=True)
os.makedirs(AUDIO_DIR, exist_ok=True)
os.makedirs(COVERS_DIR, exist_ok=True)

ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE

HEADERS = {
    'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
}

DOWNLOADS = [
    {
        'id': 'for_bigger_blazes',
        'title': 'Solaris Ignition: The Fusion Core',
        'file': 'for_bigger_blazes.mp4',
        'url': 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4'
    },
    {
        'id': 'for_bigger_escapes',
        'title': 'Alpine Horizon: The Great Traverse',
        'file': 'for_bigger_escapes.mp4',
        'url': 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerEscapes.mp4'
    },
    {
        'id': 'for_bigger_fun',
        'title': 'Kinetic Rhythm: Urban Velocity',
        'file': 'for_bigger_fun.mp4',
        'url': 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerFun.mp4'
    },
    {
        'id': 'for_bigger_joyrides',
        'title': 'Aero Odyssey: Flight Over Patagonia',
        'file': 'for_bigger_joyrides.mp4',
        'url': 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerJoyrides.mp4'
    },
    {
        'id': 'for_bigger_meltdowns',
        'title': 'Cryosphere: The Antarctic Shelf',
        'file': 'for_bigger_meltdowns.mp4',
        'url': 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerMeltdowns.mp4'
    },
    {
        'id': 'adventure_traverse',
        'title': 'Nomad: The High Sierra Expedition',
        'file': 'adventure_traverse.mp4',
        'url': 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/SubaruOutbackSeeTheWorld.mp4'
    },
    {
        'id': 'bullrun_rally',
        'title': 'Apex: Transcontinental Rallye',
        'file': 'bullrun_rally.mp4',
        'url': 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/WeAreGoingOnBullrun.mp4'
    }
]

print("=== Downloading High-Bitrate Master Videos ===")
for item in DOWNLOADS:
    dest = os.path.join(MOVIES_DIR, item['file'])
    if os.path.exists(dest) and os.path.getsize(dest) > 1_000_000:
        print(f"[EXISTS] {item['title']} -> {item['file']} ({os.path.getsize(dest):,} bytes)")
        continue

    print(f"[FETCHING] {item['title']} from {item['url']}...")
    try:
        req = urllib.request.Request(item['url'], headers=HEADERS)
        with urllib.request.urlopen(req, context=ctx, timeout=60) as resp:
            data = resp.read()
            with open(dest, 'wb') as f:
                f.write(data)
            print(f"[SAVED] {item['file']} ({len(data):,} bytes)")
    except Exception as e:
        print(f"[ERROR] {item['file']}: {e}")

print("\n=== Generating 1080p Video Covers via FFmpeg ===")
for item in DOWNLOADS:
    mov_path = os.path.join(MOVIES_DIR, item['file'])
    cov_name = f"{item['id']}_cover.jpg"
    cov_path = os.path.join(COVERS_DIR, cov_name)
    if os.path.exists(mov_path) and os.path.getsize(mov_path) > 100_000:
        if not os.path.exists(cov_path):
            print(f"Extracting frame from {item['file']} -> {cov_name}...")
            cmd = ['ffmpeg', '-y', '-ss', '00:00:05', '-i', mov_path, '-vframes', '1', '-q:v', '2', cov_path]
            try:
                subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
                print(f"[COVER READY] {cov_name}")
            except Exception as e:
                print(f"[ERROR cover] {item['file']}: {e}")
        else:
            print(f"[COVER EXISTS] {cov_name}")

print("\n=== Extracting Dedicated Studio Audio Scores via FFmpeg ===")
for item in DOWNLOADS:
    mov_path = os.path.join(MOVIES_DIR, item['file'])
    audio_name = f"{item['id']}_score.mp3"
    audio_path = os.path.join(AUDIO_DIR, audio_name)
    if os.path.exists(mov_path) and os.path.getsize(mov_path) > 100_000:
        if not os.path.exists(audio_path):
            print(f"Extracting 320k score from {item['file']} -> {audio_name}...")
            cmd = ['ffmpeg', '-y', '-i', mov_path, '-vn', '-b:a', '320k', audio_path]
            try:
                subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
                print(f"[AUDIO READY] {audio_name} ({os.path.getsize(audio_path):,} bytes)")
            except Exception as e:
                print(f"[ERROR audio] {item['file']}: {e}")
        else:
            print(f"[AUDIO EXISTS] {audio_name}")

print("\n=== All Media Processing Complete ===")
