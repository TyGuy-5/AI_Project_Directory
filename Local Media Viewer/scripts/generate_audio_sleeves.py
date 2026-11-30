import os
from PIL import Image, ImageDraw, ImageFont

out_dir = 'public/covers'
os.makedirs(out_dir, exist_ok=True)

def create_sleeve(filename, header, composer, work, detail, footer, accent_color=(212, 175, 55)):
    w, h = 1200, 1200
    img = Image.new('RGB', (w, h), color=(14, 14, 18))
    draw = ImageDraw.Draw(img)

    # Concentric vinyl record grooves in the center
    cx, cy = w // 2, h // 2
    for r in range(120, 520, 8):
        alpha_val = int(25 + (r % 24))
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(alpha_val, alpha_val, alpha_val + 5), width=1)

    # Center vinyl record spindle label
    label_r = 170
    draw.ellipse([cx - label_r, cy - label_r, cx + label_r, cy + label_r], fill=(22, 22, 28), outline=accent_color, width=3)
    draw.ellipse([cx - 24, cy - 24, cx + 24, cy + 24], fill=(14, 14, 18), outline=(60, 60, 70), width=2)

    # Outer elegant frame
    draw.rectangle([40, 40, w - 40, h - 40], outline=accent_color, width=3)
    draw.rectangle([48, 48, w - 48, h - 48], outline=(50, 50, 60), width=1)

    # Load system serif/sans fonts or default
    try:
        font_header = ImageFont.truetype('/System/Library/Fonts/Supplemental/Futura.ttc', 28)
        font_title = ImageFont.truetype('/System/Library/Fonts/Supplemental/Georgia Bold.ttf', 54)
        font_work = ImageFont.truetype('/System/Library/Fonts/Supplemental/Georgia.ttf', 38)
        font_detail = ImageFont.truetype('/System/Library/Fonts/Supplemental/Georgia Italic.ttf', 30)
        font_footer = ImageFont.truetype('/System/Library/Fonts/Supplemental/Courier New.ttf', 24)
    except Exception:
        font_header = ImageFont.load_default()
        font_title = font_header
        font_work = font_header
        font_detail = font_header
        font_footer = font_header

    # Top Header banner
    draw.rectangle([100, 80, w - 100, 130], fill=(26, 26, 34), outline=accent_color, width=1)
    bbox_h = draw.textbbox((0, 0), header, font=font_header)
    draw.text(((w - (bbox_h[2] - bbox_h[0])) // 2, 92), header, fill=accent_color, font=font_header)

    # Composer / Artist
    bbox_c = draw.textbbox((0, 0), composer, font=font_title)
    draw.text(((w - (bbox_c[2] - bbox_c[0])) // 2, 170), composer, fill=(255, 255, 255), font=font_title)

    # Work title
    bbox_w = draw.textbbox((0, 0), work, font=font_work)
    draw.text(((w - (bbox_w[2] - bbox_w[0])) // 2, 245), work, fill=(220, 220, 230), font=font_work)

    # Movement / detail
    bbox_d = draw.textbbox((0, 0), detail, font=font_detail)
    draw.text(((w - (bbox_d[2] - bbox_d[0])) // 2, 305), detail, fill=accent_color, font=font_detail)

    # Bottom Footer
    bbox_f = draw.textbbox((0, 0), footer, font=font_footer)
    draw.text(((w - (bbox_f[2] - bbox_f[0])) // 2, h - 95), footer, fill=(160, 160, 180), font=font_footer)

    out_path = os.path.join(out_dir, filename)
    img.save(out_path, 'JPEG', quality=95)
    print(f'Created sleeve: {out_path}')

create_sleeve(
    'moonlight_sonata_cover.jpg',
    'HISTORIC CLASSICAL MASTER ARCHIVE',
    'LUDWIG VAN BEETHOVEN',
    'Piano Sonata No. 14 in C♯ Minor, Op. 27 No. 2',
    '“Quasi una fantasia” — Adagio Sostenuto',
    'STEINWAY D CONCERT GRAND • NEUMANN TUBE RECORDING • 320 KBPS'
)

create_sleeve(
    'grand_piano_prelude_cover.jpg',
    'VESPER ACOUSTIC LABORATORY • ANALOGUE TAPE MASTER',
    'SOLO GRAND PIANO',
    'Minimalist Prelude in D Minor',
    'Improvisation on Acoustic Resonance',
    'RIBBON MICROPHONES • DIRECT STEREO REEL-TO-REEL • 96kHz/24bit'
)
