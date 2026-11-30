import os
import urllib.request
import ssl

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOVIES_DIR = os.path.join(BASE_DIR, 'public', 'media', 'movies')
AUDIO_DIR = os.path.join(BASE_DIR, 'public', 'media', 'audio')

os.makedirs(MOVIES_DIR, exist_ok=True)
os.makedirs(AUDIO_DIR, exist_ok=True)

ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE

HEADERS = {
    'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36'
}

DOWNLOADS = [
    # Audio from Wikimedia Commons (Public Domain / CC0)
    {
        'dest': os.path.join(AUDIO_DIR, 'beethoven_moonlight.ogg'),
        'url': 'https://upload.wikimedia.org/wikipedia/commons/e/eb/Beethoven_Moonlight_1st_movement.ogg'
    },
    {
        'dest': os.path.join(AUDIO_DIR, 'chopin_nocturne.ogg'),
        'url': 'https://upload.wikimedia.org/wikipedia/commons/2/23/Chopin_Nocturne_in_E_flat_major%2C_Op._9%2C_No._2.ogg'
    },
    {
        'dest': os.path.join(AUDIO_DIR, 'bach_cello_suite.ogg'),
        'url': 'https://upload.wikimedia.org/wikipedia/commons/4/4c/Bach_Cello_Suite_No_1_in_G_-_1_Prelude.ogg'
    },
    {
        'dest': os.path.join(AUDIO_DIR, 'vivaldi_spring.ogg'),
        'url': 'https://upload.wikimedia.org/wikipedia/commons/3/3c/Vivaldi_Spring_mvt_1_Allegro_-_John_Harrison_violin.ogg'
    },
    {
        'dest': os.path.join(AUDIO_DIR, 'debussy_clair_de_lune.ogg'),
        'url': 'https://upload.wikimedia.org/wikipedia/commons/2/2e/Claude_Debussy_-_Clair_de_lune.ogg'
    },
    # Movies from Archive.org
    {
        'dest': os.path.join(MOVIES_DIR, 'caminandes_1.mp4'),
        'url': 'https://archive.org/download/CaminandesLlamaDrama/caminandes_llama_drama_1080p.mp4'
    },
    {
        'dest': os.path.join(MOVIES_DIR, 'caminandes_2.mp4'),
        'url': 'https://archive.org/download/CaminandesGranDillama/caminandes_gran_dillama_1080p.mp4'
    },
    {
        'dest': os.path.join(MOVIES_DIR, 'caminandes_3.mp4'),
        'url': 'https://archive.org/download/Caminandes3Llamigos/caminandes_llamigos_1080p.mp4'
    },
    {
        'dest': os.path.join(MOVIES_DIR, 'elephants_dream.mp4'),
        'url': 'https://archive.org/download/ElephantsDream/ed_hd.mp4'
    }
]

for item in DOWNLOADS:
    dest = item['dest']
    url = item['url']
    if os.path.exists(dest) and os.path.getsize(dest) > 10000:
        print(f"[EXISTS] {os.path.basename(dest)}")
        continue
    print(f"[FETCHING] {os.path.basename(dest)}...")
    try:
        req = urllib.request.Request(url, headers=HEADERS)
        with urllib.request.urlopen(req, context=ctx, timeout=60) as resp:
            data = resp.read()
            with open(dest, 'wb') as f:
                f.write(data)
            print(f"[SUCCESS] {os.path.basename(dest)} ({len(data)} bytes)")
    except Exception as e:
        print(f"[FAILED] {os.path.basename(dest)}: {e}")

print("Batch 2 complete.")
