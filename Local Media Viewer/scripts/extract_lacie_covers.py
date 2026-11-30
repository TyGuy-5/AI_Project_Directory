import os
import subprocess

COVERS_DIR = os.path.abspath('public/covers')
LACIE_COVERS_DIR = '/Volumes/LaCie/Local Media Viewer/public/covers'

os.makedirs(COVERS_DIR, exist_ok=True)
os.makedirs(LACIE_COVERS_DIR, exist_ok=True)

TARGETS = [
    {
        'video': '/Volumes/LaCie/Home Post HS/Movies/Good Will Hunting.mp4',
        'cover': 'good_will_hunting_cover.jpg',
        'ts': '00:15:30'
    },
    {
        'video': '/Volumes/LaCie/Home Post HS/Movies/Being Human.mp4',
        'cover': 'being_human_cover.jpg',
        'ts': '00:05:00'
    },
    {
        'video': '/Volumes/LaCie/Reed/Media/Videos/YT VIDS/Wahkeetna Falls Trip - Movie.mp4',
        'cover': 'wahkeetna_falls_cover.jpg',
        'ts': '00:00:45'
    },
    {
        'video': '/Volumes/LaCie/HIGHSCHOOL/Media/Videos/Cam Corder/Tylers videos/Glaicer On Tape -).mov',
        'cover': 'glacier_on_tape_cover.jpg',
        'ts': '00:02:15'
    },
    {
        'video': '/Volumes/LaCie/HIGHSCHOOL/Media/Videos/Cam Corder/Tylers videos/Italy On Tape -).mov',
        'cover': 'italy_on_tape_cover.jpg',
        'ts': '00:01:30'
    },
    {
        'video': '/Volumes/LaCie/HIGHSCHOOL/Media/Photos/Photos for website/Arrive Alive 2023 Centennial - Blaine P.D..mp4',
        'cover': 'arrive_alive_cover.jpg',
        'ts': '00:01:00'
    },
    {
        'video': "/Volumes/LaCie/Home Post HS/O'ahu 05-24-25/Cousins Hike/Scraps/Cousins Hike O'ahu 05-24-25.mp4",
        'cover': 'oahu_hike_cover.jpg',
        'ts': '00:00:20'
    },
    {
        'video': '/Volumes/LaCie/Reed/TCM/DIY  TWO STAGE  Indirect Evap Air Cooler! No added Humidity! brand new! 2 fans 2 pumps 2 radiators!.mp4',
        'cover': 'tcm_swamp_cooler_cover.jpg',
        'ts': '00:00:10'
    },
    {
        'video': '/Volumes/LaCie/Media.localized/Apple Music/Of Monsters and Men/My Head Is an Animal/14 Little Talks (1080p HD).m4v',
        'cover': 'little_talks_cover.jpg',
        'ts': '00:01:20'
    }
]

for item in TARGETS:
    vid = item['video']
    cov = item['cover']
    ts = item['ts']
    out_path = os.path.join(COVERS_DIR, cov)
    lacie_path = os.path.join(LACIE_COVERS_DIR, cov)

    if not os.path.exists(vid):
        print(f"[MISSING VIDEO] {vid}")
        continue

    print(f"Extracting frame from {os.path.basename(vid)} at {ts} -> {cov}...")
    cmd = ['ffmpeg', '-y', '-ss', ts, '-i', vid, '-vframes', '1', '-q:v', '2', out_path]
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
        if os.path.exists(out_path):
            print(f"[SUCCESS] {cov} ({os.path.getsize(out_path):,} bytes)")
            # also copy to LaCie covers dir
            with open(out_path, 'rb') as f_in, open(lacie_path, 'wb') as f_out:
                f_out.write(f_in.read())
    except Exception as e:
        print(f"[ERROR] {cov}: {e}")

print("Cover extraction complete.")
