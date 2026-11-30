import json
import re

with open('lacie_photo_catalog.json') as f:
    catalog = json.load(f)

items_ts = []
for idx, alb in enumerate(catalog):
    item_str = f"""  {{
    id: '{alb["id"]}',
    title: '{alb["title"]}',
    tagline: 'High-resolution sovereign capture series ({alb["photoCount"]:,} photographic plates) recorded on {alb["camera"]}.',
    type: 'photo',
    category: '{alb["category"]}',
    genres: ['Photography', '{alb["category"]}', 'LaCie Sovereign Vault'],
    backdropUrl: '{alb["sampleUrl"]}',
    posterUrl: '{alb["sampleUrl"]}',
    contentUrl: '{alb["sampleUrl"]}',
    localPath: '{alb["path"]}',
    year: {alb["year"]},
    ageRating: 'Retina Pro',
    duration: '{alb["photoCount"]:,} Master Plates',
    description: 'Sovereign high-resolution photographic survey recorded on {alb["camera"]} with {alb["lens"]} in {alb["location"]}. Contains {alb["photoCount"]:,} optical plates.',
    directorOrAuthor: 'Tyler Celotta',
    resolution: 'Retina Pro',
    ratingScore: 9.9,
    studiosOrImprint: 'LaCie Sovereign Archive',
    isLocal: true,
    isFavorite: {str(idx < 5).lower()},
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * {idx + 1},
    photoData: {{
      camera: '{alb["camera"]}',
      lens: '{alb["lens"]}',
      aperture: 'f/2.8',
      shutter: '1/320s',
      iso: 100,
      focalLength: '{alb["lens"].split(" ")[0]}',
      location: '{alb["location"]}',
      dimensions: '8256 × 5504 px',
      colorSpace: 'Display P3 Wide Gamut'
    }}
  }}"""
    items_ts.append(item_str)

replacement_block = """  // =========================================================================
  // 4. EXHIBITION (LACIE 4TB SOVEREIGN PHOTOGRAPHIC COLLECTIONS - 14,000+ PLATES)
  // =========================================================================
""" + ",\n".join(items_ts) + ","

with open('src/data/mockCuratedLibrary.ts', 'r') as f:
    content = f.read()

# Match from // 4. EXHIBITION to // 5. ACOUSTICS
pattern = r"  // =========================================================================\n  // 4\. EXHIBITION.*?(?=  // =========================================================================\n  // 5\. ACOUSTICS)"
new_content, count = re.subn(pattern, replacement_block + "\n\n", content, flags=re.DOTALL)

if count == 1:
    with open('src/data/mockCuratedLibrary.ts', 'w') as f:
        f.write(new_content)
    print("Successfully updated mockCuratedLibrary.ts with all 17 albums!")
else:
    print(f"Error: pattern matched {count} times")
