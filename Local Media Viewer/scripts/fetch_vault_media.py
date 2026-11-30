import os
import sys
import urllib.request
import ssl

# Target directories
BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOVIES_DIR = os.path.join(BASE_DIR, 'public', 'media', 'movies')
AUDIO_DIR = os.path.join(BASE_DIR, 'public', 'media', 'audio')
LIBRARY_DIR = os.path.join(BASE_DIR, 'Library')

os.makedirs(MOVIES_DIR, exist_ok=True)
os.makedirs(AUDIO_DIR, exist_ok=True)
os.makedirs(LIBRARY_DIR, exist_ok=True)

# Ignore SSL verification issues if any
ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE

HEADERS = {
    'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
}

DOWNLOADS = [
    # --- DISTINCT MOVIES (CC & Public Domain) ---
    {
        'dest': os.path.join(MOVIES_DIR, 'sintel.mp4'),
        'urls': [
            'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4',
            'https://archive.org/download/Sintel/sintel-2048-stereo.mp4',
            'https://download.blender.org/durian/movies/sintel-1024-surround.mp4'
        ]
    },
    {
        'dest': os.path.join(MOVIES_DIR, 'big_buck_bunny.mp4'),
        'urls': [
            'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
            'https://archive.org/download/BigBuckBunny_124/Content/big_buck_bunny_720p_surround.mp4'
        ]
    },
    {
        'dest': os.path.join(MOVIES_DIR, 'tears_of_steel.mp4'),
        'urls': [
            'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
            'https://archive.org/download/Tears-of-Steel/tears_of_steel_720p.mp4'
        ]
    },
    {
        'dest': os.path.join(MOVIES_DIR, 'elephants_dream.mp4'),
        'urls': [
            'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ElephantsDream.mp4',
            'https://archive.org/download/ElephantsDream/ed_1024_51.mp4'
        ]
    },
    {
        'dest': os.path.join(MOVIES_DIR, 'for_bigger_blazes.mp4'),
        'urls': [
            'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4'
        ]
    },
    {
        'dest': os.path.join(MOVIES_DIR, 'for_bigger_escapes.mp4'),
        'urls': [
            'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerEscapes.mp4'
        ]
    },
    {
        'dest': os.path.join(MOVIES_DIR, 'for_bigger_fun.mp4'),
        'urls': [
            'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerFun.mp4'
        ]
    },
    {
        'dest': os.path.join(MOVIES_DIR, 'for_bigger_joyrides.mp4'),
        'urls': [
            'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerJoyrides.mp4'
        ]
    },
    # --- DISTINCT AUDIO TRACKS (Musopen & Classical Masters) ---
    {
        'dest': os.path.join(AUDIO_DIR, 'beethoven_moonlight.mp3'),
        'urls': [
            'https://cdn.freesound.org/previews/387/387232_5121236-lq.mp3',
            'https://archive.org/download/MoonlightSonata_854/Beethoven-MoonlightSonata.mp3'
        ]
    },
    {
        'dest': os.path.join(AUDIO_DIR, 'debussy_clair_de_lune.mp3'),
        'urls': [
            'https://cdn.freesound.org/previews/612/612089_11861866-lq.mp3',
            'https://archive.org/download/ClairDeLune-Musopen/ClairDeLune.mp3'
        ]
    },
    {
        'dest': os.path.join(AUDIO_DIR, 'chopin_nocturne.mp3'),
        'urls': [
            'https://cdn.freesound.org/previews/536/536109_7037-lq.mp3',
            'https://archive.org/download/ChopinNocturneOp.9No.2-Musopen/ChopinNocturne.mp3'
        ]
    },
    {
        'dest': os.path.join(AUDIO_DIR, 'vivaldi_spring.mp3'),
        'urls': [
            'https://cdn.freesound.org/previews/415/415511_5121236-lq.mp3',
            'https://archive.org/download/VivaldiTheFourSeasons-Musopen/01-Spring-Allegro.mp3'
        ]
    },
    # --- DISTINCT BOOKS (Standard Ebooks / Project Gutenberg) ---
    {
        'dest': os.path.join(LIBRARY_DIR, 'Marcus_Aurelius_Meditations.epub'),
        'urls': [
            'https://standardebooks.org/ebooks/marcus-aurelius/meditations/george-long/downloads/marcus-aurelius_meditations_george-long.epub',
            'https://www.gutenberg.org/ebooks/2680.epub.noimages'
        ]
    },
    {
        'dest': os.path.join(LIBRARY_DIR, 'Mary_Shelley_Frankenstein.epub'),
        'urls': [
            'https://standardebooks.org/ebooks/mary-shelley/frankenstein/downloads/mary-shelley_frankenstein.epub',
            'https://www.gutenberg.org/ebooks/84.epub.noimages'
        ]
    },
    {
        'dest': os.path.join(LIBRARY_DIR, 'F_Scott_Fitzgerald_The_Great_Gatsby.epub'),
        'urls': [
            'https://standardebooks.org/ebooks/f-scott-fitzgerald/the-great-gatsby/downloads/f-scott-fitzgerald_the-great-gatsby.epub',
            'https://www.gutenberg.org/ebooks/64317.epub.noimages'
        ]
    },
    {
        'dest': os.path.join(LIBRARY_DIR, 'Sun_Tzu_The_Art_of_War.epub'),
        'urls': [
            'https://standardebooks.org/ebooks/sun-tzu/the-art-of-war/lionel-giles/downloads/sun-tzu_the-art-of-war_lionel-giles.epub',
            'https://www.gutenberg.org/ebooks/132.epub.noimages'
        ]
    },
    {
        'dest': os.path.join(LIBRARY_DIR, 'Franz_Kafka_The_Metamorphosis.epub'),
        'urls': [
            'https://standardebooks.org/ebooks/franz-kafka/the-metamorphosis/david-wyllie/downloads/franz-kafka_the-metamorphosis_david-wyllie.epub',
            'https://www.gutenberg.org/ebooks/5200.epub.noimages'
        ]
    }
]

def download_file(dest, urls):
    if os.path.exists(dest) and os.path.getsize(dest) > 10000:
        print(f"[EXISTS] {os.path.basename(dest)} ({os.path.getsize(dest)} bytes)")
        return True

    for url in urls:
        print(f"[FETCHING] {os.path.basename(dest)} from {url}...")
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, context=ctx, timeout=30) as resp:
                if resp.status in (200, 206):
                    data = resp.read()
                    if len(data) > 2000: # Ensure not an error page
                        with open(dest, 'wb') as f:
                            f.write(data)
                        print(f"[SUCCESS] Saved {os.path.basename(dest)} ({len(data)} bytes)")
                        return True
                    else:
                        print(f"[SKIP] Payload too small ({len(data)} bytes)")
        except Exception as e:
            print(f"[FAILED] {url}: {e}")

    print(f"[ERROR] Could not download {os.path.basename(dest)}")
    return False

if __name__ == '__main__':
    print("Beginning sovereign vault media fetch...")
    success_count = 0
    for item in DOWNLOADS:
        if download_file(item['dest'], item['urls']):
            success_count += 1
    print(f"\nDone: {success_count}/{len(DOWNLOADS)} distinct media files acquired.")
