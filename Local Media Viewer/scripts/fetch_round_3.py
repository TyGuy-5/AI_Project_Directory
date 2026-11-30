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
    # Movies / Shorts (Blender open projects)
    {
        'name': 'Caminandes 1: Llama Drama',
        'dest': os.path.join(MOVIES_DIR, 'caminandes_1.mp4'),
        'url': 'https://archive.org/download/CaminandesLlamaDrama/caminandes_llama_drama_1080p.mp4',
        'min_size': 20_000_000
    },
    {
        'name': 'Caminandes 2: Gran Dillama',
        'dest': os.path.join(MOVIES_DIR, 'caminandes_2.mp4'),
        'url': 'https://archive.org/download/CaminandesGranDillama/caminandes_gran_dillama_1080p.mp4',
        'min_size': 30_000_000
    },
    {
        'name': 'Caminandes 3: Llamigos',
        'dest': os.path.join(MOVIES_DIR, 'caminandes_3.mp4'),
        'url': 'https://archive.org/download/Caminandes3Llamigos/caminandes_llamigos_1080p.mp4',
        'min_size': 40_000_000
    },
    {
        'name': 'Cosmos Laundromat (First Cycle)',
        'dest': os.path.join(MOVIES_DIR, 'cosmos_laundromat.mp4'),
        'url': 'https://archive.org/download/CosmosLaundromatFirstCycle/Cosmos_Laundromat_First_Cycle_1080p.mp4',
        'min_size': 100_000_000
    },
    # Audio tracks (Wikimedia Commons Master Recordings)
    {
        'name': 'Chopin Nocturne in E-flat Major Op. 9 No. 2',
        'dest': os.path.join(AUDIO_DIR, 'chopin_nocturne.ogg'),
        'url': 'https://upload.wikimedia.org/wikipedia/commons/2/23/Chopin_Nocturne_in_E_flat_major%2C_Op._9%2C_No._2.ogg',
        'min_size': 2_000_000
    },
    {
        'name': 'Bach Cello Suite No. 1 in G Major - Prelude',
        'dest': os.path.join(AUDIO_DIR, 'bach_cello_suite.ogg'),
        'url': 'https://upload.wikimedia.org/wikipedia/commons/4/4c/Bach_Cello_Suite_No_1_in_G_-_1_Prelude.ogg',
        'min_size': 2_000_000
    },
    {
        'name': 'Debussy Clair de Lune',
        'dest': os.path.join(AUDIO_DIR, 'debussy_clair_de_lune.ogg'),
        'url': 'https://upload.wikimedia.org/wikipedia/commons/2/2e/Claude_Debussy_-_Clair_de_lune.ogg',
        'min_size': 3_000_000
    },
    {
        'name': 'Vivaldi Four Seasons - Spring',
        'dest': os.path.join(AUDIO_DIR, 'vivaldi_spring.ogg'),
        'url': 'https://upload.wikimedia.org/wikipedia/commons/3/3c/Vivaldi_Spring_mvt_1_Allegro_-_John_Harrison_violin.ogg',
        'min_size': 2_000_000
    },
    {
        'name': 'Mozart Eine kleine Nachtmusik - Allegro',
        'dest': os.path.join(AUDIO_DIR, 'mozart_nachtmusik.ogg'),
        'url': 'https://upload.wikimedia.org/wikipedia/commons/b/b2/Mozart_-_Eine_kleine_Nachtmusik_-_1._Allegro.ogg',
        'min_size': 3_000_000
    }
]

def download_file(item):
    dest = item['dest']
    url = item['url']
    min_size = item.get('min_size', 1000)
    name = item['name']

    if os.path.exists(dest) and os.path.getsize(dest) >= min_size:
        print(f"[OK EXISTS] {name}: {os.path.basename(dest)} ({os.path.getsize(dest):,} bytes)")
        return True

    print(f"[FETCHING] {name} from {url}...")
    try:
        req = urllib.request.Request(url, headers=HEADERS)
        with urllib.request.urlopen(req, context=ctx, timeout=90) as resp:
            total_size = int(resp.headers.get('content-length', 0))
            downloaded = 0
            with open(dest, 'wb') as f:
                while True:
                    chunk = resp.read(1024 * 512)
                    if not chunk:
                        break
                    f.write(chunk)
                    downloaded += len(chunk)
                    if total_size > 0:
                        pct = (downloaded / total_size) * 100
                        print(f"  -> {downloaded:,} / {total_size:,} bytes ({pct:.1f}%)", end='\r')
            print(f"\n[DOWNLOADED] {name} -> {os.path.basename(dest)} ({os.path.getsize(dest):,} bytes)")
            return True
    except Exception as e:
        print(f"\n[ERROR] Failed {name}: {e}")
        if os.path.exists(dest):
            os.remove(dest)
        return False

print("=== Starting Batch 3 Vault Media Downloads ===")
for item in DOWNLOADS:
    download_file(item)

# Convert downloaded OGGs to 320kbps MP3s for maximum browser compatibility
print("\n=== Transcoding OGG Audio to 320k MP3 ===")
ogg_files = [f for f in os.listdir(AUDIO_DIR) if f.endswith('.ogg')]
for ogg in ogg_files:
    ogg_path = os.path.join(AUDIO_DIR, ogg)
    mp3_name = os.path.splitext(ogg)[0] + '.mp3'
    mp3_path = os.path.join(AUDIO_DIR, mp3_name)
    if not os.path.exists(mp3_path) or os.path.getsize(mp3_path) < 10000:
        print(f"Transcoding {ogg} -> {mp3_name}...")
        cmd = ['ffmpeg', '-y', '-i', ogg_path, '-b:a', '320k', mp3_path]
        try:
            subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
            print(f"[CONVERTED] {mp3_name} ({os.path.getsize(mp3_path):,} bytes)")
        except Exception as e:
            print(f"[ERROR transcoding] {ogg}: {e}")
    else:
        print(f"[MP3 EXISTS] {mp3_name} ({os.path.getsize(mp3_path):,} bytes)")

# Extract 1080p covers from new movies
print("\n=== Generating 1080p Video Covers ===")
movie_files = [
    ('caminandes_1.mp4', 'caminandes_1_cover.jpg', '00:00:25'),
    ('caminandes_2.mp4', 'caminandes_2_cover.jpg', '00:00:30'),
    ('caminandes_3.mp4', 'caminandes_3_cover.jpg', '00:00:35'),
    ('cosmos_laundromat.mp4', 'cosmos_laundromat_cover.jpg', '00:02:15')
]

for mov, cov, ts in movie_files:
    mov_path = os.path.join(MOVIES_DIR, mov)
    cov_path = os.path.join(COVERS_DIR, cov)
    if os.path.exists(mov_path) and os.path.getsize(mov_path) > 10000:
        if not os.path.exists(cov_path):
            print(f"Extracting frame from {mov} at {ts} -> {cov}...")
            cmd = ['ffmpeg', '-y', '-ss', ts, '-i', mov_path, '-vframes', '1', '-q:v', '2', cov_path]
            try:
                subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
                print(f"[COVER READY] {cov}")
            except Exception as e:
                print(f"[ERROR cover] {mov}: {e}")
        else:
            print(f"[COVER EXISTS] {cov}")

print("\n=== Batch 3 Complete ===")
