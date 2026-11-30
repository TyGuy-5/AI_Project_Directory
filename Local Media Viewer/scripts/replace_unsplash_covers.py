import re

with open('src/data/mockCuratedLibrary.ts', 'r') as f:
    content = f.read()

# Map of replacements
replacements = [
    # cin-01
    (r"(id:\s*'cin-01'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/sample_cinema_frame.jpg"),
    (r"(id:\s*'cin-01'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/sample_cinema_frame.jpg"),
    # cin-02
    (r"(id:\s*'cin-02'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/sample_trailer_frame.jpg"),
    (r"(id:\s*'cin-02'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/sample_trailer_frame.jpg"),
    # paca-01
    (r"(id:\s*'paca-01'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/paca_cover.jpg"),
    (r"(id:\s*'paca-01'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/paca_cover.jpg"),
    # bk-01 / gg-01 (Gatsby)
    (r"(id:\s*'bk-01'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/great_gatsby_cover.jpg"),
    (r"(id:\s*'bk-01'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/great_gatsby_cover.jpg"),
    (r"(id:\s*'gg-01'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/great_gatsby_cover.jpg"),
    (r"(id:\s*'gg-01'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/great_gatsby_cover.jpg"),
    # bk-02 (Meditations)
    (r"(id:\s*'bk-02'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/meditations_cover.jpg"),
    (r"(id:\s*'bk-02'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/meditations_cover.jpg"),
    # bk-03 (Frankenstein)
    (r"(id:\s*'bk-03'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/frankenstein_cover.jpg"),
    (r"(id:\s*'bk-03'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/frankenstein_cover.jpg"),
    # bk-04 (Art of War)
    (r"(id:\s*'bk-04'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/art_of_war_cover.jpg"),
    (r"(id:\s*'bk-04'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/art_of_war_cover.jpg"),
    # bk-05 (Metamorphosis)
    (r"(id:\s*'bk-05'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/metamorphosis_cover.jpg"),
    (r"(id:\s*'bk-05'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/metamorphosis_cover.jpg"),
    # bk-06 (Sherlock Holmes)
    (r"(id:\s*'bk-06'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/sherlock_holmes_cover.jpg"),
    (r"(id:\s*'bk-06'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/sherlock_holmes_cover.jpg"),
    # bk-07 (Alice)
    (r"(id:\s*'bk-07'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/alice_in_wonderland_cover.jpg"),
    (r"(id:\s*'bk-07'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/alice_in_wonderland_cover.jpg"),
    # bk-08 (Moby Dick)
    (r"(id:\s*'bk-08'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/moby_dick_cover.jpg"),
    (r"(id:\s*'bk-08'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/moby_dick_cover.jpg"),
    # bk-09 (Dracula)
    (r"(id:\s*'bk-09'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/dracula_cover.jpg"),
    (r"(id:\s*'bk-09'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/dracula_cover.jpg"),
    # aud-01 (Moonlight Sonata)
    (r"(id:\s*'aud-01'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/moonlight_sonata_cover.jpg"),
    (r"(id:\s*'aud-01'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/moonlight_sonata_cover.jpg"),
    # aud-09 (Grand Piano)
    (r"(id:\s*'aud-09'.*?backdropUrl:\s*')[^']+", r"\g<1>/covers/grand_piano_prelude_cover.jpg"),
    (r"(id:\s*'aud-09'.*?posterUrl:\s*')[^']+", r"\g<1>/covers/grand_piano_prelude_cover.jpg"),
]

for pat, repl in replacements:
    content = re.sub(pat, repl, content, count=1, flags=re.DOTALL)

with open('src/data/mockCuratedLibrary.ts', 'w') as f:
    f.write(content)

print("Updated mockCuratedLibrary.ts with all real covers!")
