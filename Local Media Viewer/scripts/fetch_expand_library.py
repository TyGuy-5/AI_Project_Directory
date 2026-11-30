import os
import sys
import ssl
import urllib.request
import subprocess

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOVIES_DIR = os.path.join(BASE_DIR, 'public', 'media', 'movies')
AUDIO_DIR = os.path.join(BASE_DIR, 'public', 'media', 'audio')
COVERS_DIR = os.path.join(BASE_DIR, 'public', 'covers')
LIBRARY_DIR = os.path.join(BASE_DIR, 'Library')

os.makedirs(MOVIES_DIR, exist_ok=True)
os.makedirs(AUDIO_DIR, exist_ok=True)
os.makedirs(COVERS_DIR, exist_ok=True)
os.makedirs(LIBRARY_DIR, exist_ok=True)

ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE

HEADERS = {
    'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36'
}

DOWNLOADS = [
    # --- VIDEOS / FILMS ---
    {
        'id': 'superman_1941',
        'title': 'Superman: The Mad Scientist (1941)',
        'dest': os.path.join(MOVIES_DIR, 'superman_1941.mp4'),
        'url': 'https://archive.org/download/superman_1941/superman_1941_512kb.mp4',
        'min_size': 20_000_000,
        'cover_ts': '00:01:45'
    },
    {
        'id': 'bb_snow_white',
        'title': 'Snow White: Cab Calloway Edition (1933)',
        'dest': os.path.join(MOVIES_DIR, 'snow_white_1933.mp4'),
        'url': 'https://archive.org/download/bb_snow_white/bb_snow_white_512kb.mp4',
        'min_size': 15_000_000,
        'cover_ts': '00:03:10'
    },
    {
        'id': 'bb_old_man_of_the_mountain',
        'title': 'The Old Man of the Mountain (1933)',
        'dest': os.path.join(MOVIES_DIR, 'old_man_of_the_mountain.mp4'),
        'url': 'https://archive.org/download/bb_old_man_of_the_mountain/bb_old_man_of_the_mountain_512kb.mp4',
        'min_size': 15_000_000,
        'cover_ts': '00:02:40'
    },
    {
        'id': 'popeye_private_eye',
        'title': 'Private Eye Popeye (1954)',
        'dest': os.path.join(MOVIES_DIR, 'private_eye_popeye.mp4'),
        'url': 'https://archive.org/download/popeye_private_eye_popeye/popeye_private_eye_popeye_512kb.mp4',
        'min_size': 15_000_000,
        'cover_ts': '00:01:30'
    },
    {
        'id': 'jellyfish_drift',
        'title': 'Abyssal Bioluminescence: Jellyfish Drift',
        'dest': os.path.join(MOVIES_DIR, 'jellyfish_drift.mp4'),
        'url': 'https://test-videos.co.uk/vids/jellyfish/mp4/h264/1080/Jellyfish_1080_10s_10MB.mp4',
        'min_size': 5_000_000,
        'cover_ts': '00:00:04'
    },
    {
        'id': 'echo_hereweare',
        'title': 'Echo: Here We Are (Acoustic Cinema)',
        'dest': os.path.join(MOVIES_DIR, 'echo_hereweare.mp4'),
        'url': 'https://raw.githubusercontent.com/mediaelement/mediaelement-files/master/echo-hereweare.mp4',
        'min_size': 4_000_000,
        'cover_ts': '00:00:15'
    },
    # --- AUDIO TRACKS ---
    {
        'id': 'air_review_chasing_corporate',
        'title': 'Air Review: Chasing Corporate',
        'dest': os.path.join(AUDIO_DIR, 'air_review_chasing_corporate.mp3'),
        'url': 'https://raw.githubusercontent.com/mediaelement/mediaelement-files/master/AirReview-Landmarks-02-ChasingCorporate.mp3',
        'min_size': 3_000_000
    },
    # --- BOOKS / EPUBs ---
    {
        'id': 'sherlock_holmes',
        'title': 'The Adventures of Sherlock Holmes',
        'dest': os.path.join(LIBRARY_DIR, 'Arthur_Conan_Doyle_Sherlock_Holmes.epub'),
        'url': 'https://www.gutenberg.org/ebooks/1661.epub3.images',
        'min_size': 200_000
    },
    {
        'id': 'alice_in_wonderland',
        'title': "Alice's Adventures in Wonderland",
        'dest': os.path.join(LIBRARY_DIR, 'Lewis_Carroll_Alice_in_Wonderland.epub'),
        'url': 'https://www.gutenberg.org/ebooks/11.epub3.images',
        'min_size': 100_000
    },
    {
        'id': 'moby_dick',
        'title': 'Moby Dick; or, The Whale',
        'dest': os.path.join(LIBRARY_DIR, 'Herman_Melville_Moby_Dick.epub'),
        'url': 'https://www.gutenberg.org/ebooks/2701.epub3.images',
        'min_size': 500_000
    },
    {
        'id': 'dracula',
        'title': 'Dracula',
        'dest': os.path.join(LIBRARY_DIR, 'Bram_Stoker_Dracula.epub'),
        'url': 'https://www.gutenberg.org/ebooks/345.epub3.images',
        'min_size': 400_000
    }
]

def fetch_item(item):
    dest = item['dest']
    url = item['url']
    min_size = item.get('min_size', 1000)
    title = item['title']

    if os.path.exists(dest) and os.path.getsize(dest) >= min_size:
        print(f"[EXISTS] {title} -> {os.path.basename(dest)} ({os.path.getsize(dest):,} bytes)")
        return True

    print(f"[FETCHING] {title}...")
    try:
        req = urllib.request.Request(url, headers=HEADERS)
        with urllib.request.urlopen(req, context=ctx, timeout=90) as resp:
            total = int(resp.headers.get('content-length', 0))
            done = 0
            with open(dest, 'wb') as f:
                while True:
                    chunk = resp.read(1024 * 256)
                    if not chunk:
                        break
                    f.write(chunk)
                    done += len(chunk)
                    if total > 0:
                        pct = (done / total) * 100
                        print(f"  {done:,} / {total:,} ({pct:.1f}%)", end='\r')
            print(f"\n[DOWNLOADED] {title} -> {os.path.basename(dest)} ({os.path.getsize(dest):,} bytes)")
            return True
    except Exception as e:
        print(f"\n[ERROR] Failed {title}: {e}")
        if os.path.exists(dest) and os.path.getsize(dest) < min_size:
            os.remove(dest)
        return False

print("=== Starting Library & Media Expansion Batch ===")
for item in DOWNLOADS:
    fetch_item(item)

# Generate 1080p covers
print("\n=== Generating High-Quality Video Covers with FFmpeg ===")
for item in DOWNLOADS:
    if 'cover_ts' in item and os.path.exists(item['dest']):
        cov_name = f"{item['id']}_cover.jpg"
        cov_path = os.path.join(COVERS_DIR, cov_name)
        if not os.path.exists(cov_path):
            print(f"Extracting frame from {os.path.basename(item['dest'])} at {item['cover_ts']} -> {cov_name}...")
            cmd = ['ffmpeg', '-y', '-ss', item['cover_ts'], '-i', item['dest'], '-vframes', '1', '-q:v', '2', cov_path]
            try:
                subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
                print(f"[COVER CREATED] {cov_name}")
            except Exception as e:
                print(f"[ERROR cover] {cov_name}: {e}")
        else:
            print(f"[COVER READY] {cov_name}")

# Extract Cab Calloway Jazz master audio from the films
print("\n=== Extracting Standalone Jazz Audio Masters with FFmpeg ===")
snow_white_mov = os.path.join(MOVIES_DIR, 'snow_white_1933.mp4')
cab_audio = os.path.join(AUDIO_DIR, 'cab_calloway_st_james_infirmary.mp3')
if os.path.exists(snow_white_mov) and not os.path.exists(cab_audio):
    print(f"Extracting Cab Calloway - St. James Infirmary Blues score...")
    cmd = ['ffmpeg', '-y', '-ss', '00:03:00', '-t', '00:03:30', '-i', snow_white_mov, '-vn', '-b:a', '320k', cab_audio]
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
        print(f"[AUDIO CREATED] {os.path.basename(cab_audio)} ({os.path.getsize(cab_audio):,} bytes)")
    except Exception as e:
        print(f"[ERROR audio] {e}")

superman_mov = os.path.join(MOVIES_DIR, 'superman_1941.mp4')
superman_audio = os.path.join(AUDIO_DIR, 'superman_orchestral_theme.mp3')
if os.path.exists(superman_mov) and not os.path.exists(superman_audio):
    print(f"Extracting Fleischer Superman - Golden Age Orchestral Theme...")
    cmd = ['ffmpeg', '-y', '-ss', '00:00:00', '-t', '00:01:30', '-i', superman_mov, '-vn', '-b:a', '320k', superman_audio]
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
        print(f"[AUDIO CREATED] {os.path.basename(superman_audio)} ({os.path.getsize(superman_audio):,} bytes)")
    except Exception as e:
        print(f"[ERROR audio] {e}")

print("\n=== Expansion Complete ===")
