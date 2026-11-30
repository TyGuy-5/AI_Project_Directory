import os

with open('scripts/integrate_lacie_master_library.py', 'r', encoding='utf-8') as f:
    code = f.read()

# Replace the Reed Battle of the Bands section
old_tv02 = """  {
    id: 'tv-02',
    title: 'Reed College: Battle of the Bands ’25',
    tagline: 'Live underground multi-track recordings from the student showcase.',
    type: 'series',
    category: 'Live Music Series',
    genres: ['Live Music', 'Indie Rock', 'Reed College', 'LaCie Vault'],
    backdropUrl: '/covers/wahkeetna_falls_cover.jpg',
    posterUrl: '/covers/glacier_on_tape_cover.jpg',
    previewVideoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle of the bands 25\\'/Reed College.m4a',
    contentUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle of the bands 25\\'/Reed College.m4a',
    localPath: '/Volumes/LaCie/Reed/Media/Music/Battle of the bands 25\\'',
    year: 2025,
    ageRating: 'TV-MA',
    duration: 'Season 1 • 4 Concert Episodes',
    description: 'High-energy multi-track audio documentation capturing the annual Battle of the Bands competition at Reed College in Portland, Oregon.',
    directorOrAuthor: 'Reed Student Union Sound Board',
    castOrArtists: ['Shohei Wives Club', 'Reed College Bands'],
    resolution: '1080p Full HD',
    audioFormat: 'Spatial Audio',
    hdrFormat: 'SDR BT.709',
    aspectRatio: '16:9 Widescreen',
    ratingScore: 9.7,
    studiosOrImprint: 'Reed Music Archive • LaCie Vault',
    isLocal: true,
    progress: 0,
    playbackPositionSeconds: 0,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 20,
    episodes: [
      {
        id: 'botb-01',
        seasonNumber: 1,
        episodeNumber: 1,
        title: 'Act I: Opening Sets & Soundcheck',
        duration: '14m',
        durationSeconds: 840,
        synopsis: 'Live acoustic and electric guitar intro sets opening the showcase night.',
        thumbnailUrl: '/covers/wahkeetna_falls_cover.jpg',
        videoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle of the bands 25\\'/Reed College.m4a'
      },
      {
        id: 'botb-02',
        seasonNumber: 1,
        episodeNumber: 2,
        title: 'Act II: High Gain Interlude',
        duration: '16m',
        durationSeconds: 960,
        synopsis: 'Second wave of energetic student ensembles featuring heavy bass grooves.',
        thumbnailUrl: '/covers/glacier_on_tape_cover.jpg',
        videoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle of the bands 25\\'/Reed College 2.m4a'
      },
      {
        id: 'botb-03',
        seasonNumber: 1,
        episodeNumber: 3,
        title: 'Act III: Midnight Climax',
        duration: '18m',
        durationSeconds: 1080,
        synopsis: 'Peak of the competition featuring the crowd favorites and driving drum solos.',
        thumbnailUrl: '/covers/italy_on_tape_cover.jpg',
        videoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle of the bands 25\\'/Reed College 3.m4a'
      },
      {
        id: 'botb-04',
        seasonNumber: 1,
        episodeNumber: 4,
        title: 'Act IV: The Encore Finale',
        duration: '15m',
        durationSeconds: 900,
        synopsis: 'The final set of the evening closing out the 2025 Reed Battle of the Bands.',
        thumbnailUrl: '/covers/tcm_swamp_cooler_cover.jpg',
        videoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle of the bands 25\\'/Reed College 4.m4a'
      }
    ]
  },"""

new_tv02 = """  {
    id: 'tv-02',
    title: 'Reed College: Battle of the Bands ’25',
    tagline: 'Live underground multi-track recordings from the student showcase.',
    type: 'series',
    category: 'Live Music Series',
    genres: ['Live Music', 'Indie Rock', 'Reed College', 'LaCie Vault'],
    backdropUrl: '/covers/wahkeetna_falls_cover.jpg',
    posterUrl: '/covers/glacier_on_tape_cover.jpg',
    previewVideoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle%20of%20the%20bands%2025%27/Reed%20College.m4a',
    contentUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle%20of%20the%20bands%2025%27/Reed%20College.m4a',
    localPath: "/Volumes/LaCie/Reed/Media/Music/Battle of the bands 25'",
    year: 2025,
    ageRating: 'TV-MA',
    duration: 'Season 1 • 6 Concert Episodes',
    description: 'High-energy multi-track audio documentation capturing the annual Battle of the Bands competition at Reed College in Portland, Oregon.',
    directorOrAuthor: 'Reed Student Union Sound Board',
    castOrArtists: ['Shohei Wives Club', 'Reed College Bands'],
    resolution: '1080p Full HD',
    audioFormat: 'Spatial Audio',
    hdrFormat: 'SDR BT.709',
    aspectRatio: '16:9 Widescreen',
    ratingScore: 9.7,
    studiosOrImprint: 'Reed Music Archive • LaCie Vault',
    isLocal: true,
    progress: 0,
    playbackPositionSeconds: 0,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 20,
    episodes: [
      {
        id: 'botb-01',
        seasonNumber: 1,
        episodeNumber: 1,
        title: 'Act I: Opening Sets & Soundcheck',
        duration: '1m 29s',
        durationSeconds: 89,
        synopsis: 'Live acoustic and electric guitar intro soundcheck opening the student showcase night.',
        thumbnailUrl: '/covers/wahkeetna_falls_cover.jpg',
        videoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle%20of%20the%20bands%2025%27/Reed%20College.m4a'
      },
      {
        id: 'botb-02',
        seasonNumber: 1,
        episodeNumber: 2,
        title: 'Act II: High Gain Interlude',
        duration: '8m 11s',
        durationSeconds: 491,
        synopsis: 'Second wave of energetic student ensembles featuring heavy bass grooves and distorted leads.',
        thumbnailUrl: '/covers/glacier_on_tape_cover.jpg',
        videoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle%20of%20the%20bands%2025%27/Reed%20College%202.m4a'
      },
      {
        id: 'botb-03',
        seasonNumber: 1,
        episodeNumber: 3,
        title: 'Act III: Midnight Climax',
        duration: '6m 23s',
        durationSeconds: 383,
        synopsis: 'Peak of the competition featuring crowd favorites and driving drum solos.',
        thumbnailUrl: '/covers/italy_on_tape_cover.jpg',
        videoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle%20of%20the%20bands%2025%27/Reed%20College%203.m4a'
      },
      {
        id: 'botb-04',
        seasonNumber: 1,
        episodeNumber: 4,
        title: 'Act IV: Heavy Riff Progression',
        duration: '4m 23s',
        durationSeconds: 263,
        synopsis: 'Heavy guitar progression set with intricate rhythm changes.',
        thumbnailUrl: '/covers/tcm_swamp_cooler_cover.jpg',
        videoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle%20of%20the%20bands%2025%27/Reed%20College%204.m4a'
      },
      {
        id: 'botb-05',
        seasonNumber: 1,
        episodeNumber: 5,
        title: 'Act V: Soundboard Breakdown',
        duration: '3m 49s',
        durationSeconds: 229,
        synopsis: 'Intense bass and drum breakdown captured raw on the front-of-house soundboard.',
        thumbnailUrl: '/covers/arrive_alive_cover.jpg',
        videoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle%20of%20the%20bands%2025%27/Reed%20College%205.m4a'
      },
      {
        id: 'botb-06',
        seasonNumber: 1,
        episodeNumber: 6,
        title: 'Act VI: The Encore Finale',
        duration: '4m 11s',
        durationSeconds: 251,
        synopsis: 'The final set of the evening closing out the 2025 Reed Battle of the Bands.',
        thumbnailUrl: '/covers/oahu_hike_cover.jpg',
        videoUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Battle%20of%20the%20bands%2025%27/Reed%20College%206.m4a'
      }
    ]
  },"""

if old_tv02 in code:
    code = code.replace(old_tv02, new_tv02)
    print("Replaced old_tv02 successfully.")
else:
    print("Warning: old_tv02 not found!")

# Add lacie-aud-10 and lacie-aud-11 right after lacie-aud-09
old_aud09 = """    title: 'Galway Girl: Live Irish Folk Acoustic',
    tagline: 'Live pub acoustic session recorded during travels in Ireland.',
    type: 'audio',
    category: 'Celtic & Irish Folk',
    genres: ['Irish Folk', 'Fiddle', 'Live Acoustic', 'LaCie Vault'],
    backdropUrl: '/covers/italy_on_tape_cover.jpg',
    posterUrl: '/covers/italy_on_tape_cover.jpg',
    contentUrl: '/api/fs/stream?path=/Volumes/LaCie/HIGHSCHOOL/Media/Audio/Galway girl.m4a',
    localPath: '/Volumes/LaCie/HIGHSCHOOL/Media/Audio/Galway girl.m4a',
    year: 2023,
    ageRating: 'Lossless Master',
    duration: '3m 50s • 6.64 MB',
    durationSeconds: 230,
    fileSizeFormatted: '6.64 MB',
    fileSizeBytes: 6963200,
    description: 'Authentic live field recording of traditional Irish folk fiddle, acoustic guitar, and bodhrán in Galway, Ireland.',
    directorOrAuthor: 'Tyler Celotta (Ireland Field Tapes)',
    audioFormat: 'Stereo Master',
    ratingScore: 9.8,
    studiosOrImprint: 'Irish Field Recording Archive',
    isLocal: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 9
  },"""

new_aud09 = """    title: 'Galway Girl: Live Irish Folk Acoustic',
    tagline: 'Live pub acoustic session recorded during travels in Ireland.',
    type: 'audio',
    category: 'Celtic & Irish Folk',
    genres: ['Irish Folk', 'Fiddle', 'Live Acoustic', 'LaCie Vault'],
    backdropUrl: '/covers/italy_on_tape_cover.jpg',
    posterUrl: '/covers/italy_on_tape_cover.jpg',
    contentUrl: '/api/fs/stream?path=/Volumes/LaCie/HIGHSCHOOL/Media/Audio/Galway%20girl.m4a',
    localPath: '/Volumes/LaCie/HIGHSCHOOL/Media/Audio/Galway girl.m4a',
    year: 2023,
    ageRating: 'Lossless Master',
    duration: '2m 47s • 9.2 MB',
    durationSeconds: 167,
    fileSizeFormatted: '9.2 MB',
    fileSizeBytes: 9646899,
    description: 'Authentic live field recording of traditional Irish folk fiddle, acoustic guitar, and bodhrán in Galway, Ireland.',
    directorOrAuthor: 'Tyler Celotta (Ireland Field Tapes)',
    audioFormat: 'Stereo Master',
    ratingScore: 9.8,
    studiosOrImprint: 'Irish Field Recording Archive',
    isLocal: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 9
  },
  {
    id: 'lacie-aud-10',
    title: 'Centennial Symphony No. 1 in C',
    tagline: 'High-school symphonic movement in sweeping orchestral arrangement.',
    type: 'audio',
    category: 'Orchestral Symphony',
    genres: ['Orchestral', 'Symphony', 'Classical', 'LaCie Vault'],
    backdropUrl: '/covers/arrive_alive_cover.jpg',
    posterUrl: '/covers/arrive_alive_cover.jpg',
    contentUrl: '/api/fs/stream?path=/Volumes/LaCie/HIGHSCHOOL/Media/Audio/Symphony%20%231.m4a',
    localPath: '/Volumes/LaCie/HIGHSCHOOL/Media/Audio/Symphony #1.m4a',
    year: 2023,
    ageRating: 'Lossless Master',
    duration: '1m 56s • 0.9 MB',
    durationSeconds: 116,
    fileSizeFormatted: '0.9 MB',
    fileSizeBytes: 953000,
    description: 'Full-ensemble symphonic composition featuring soaring woodwinds, brass fanfares, and dynamic concert percussion.',
    directorOrAuthor: 'Centennial Symphonic Band',
    audioFormat: 'Stereo Master',
    ratingScore: 9.6,
    studiosOrImprint: 'Centennial Music Department',
    isLocal: true,
    isFavorite: false,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 10
  },
  {
    id: 'lacie-aud-11',
    title: 'Reed Live Freestyle Cypher',
    tagline: 'Authentic underground student dorm freestyle recorded on Apple Voice Memos.',
    type: 'audio',
    category: 'Live Hip-Hop & Cypher',
    genres: ['Freestyle', 'Hip-Hop', 'Reed College', 'LaCie Vault'],
    backdropUrl: '/covers/wahkeetna_falls_cover.jpg',
    posterUrl: '/covers/wahkeetna_falls_cover.jpg',
    contentUrl: '/api/fs/stream?path=/Volumes/LaCie/Reed/Media/Music/Hum%20Play%20rap%20Battle/Rap%20Battle.m4a',
    localPath: '/Volumes/LaCie/Reed/Media/Music/Hum Play rap Battle/Rap Battle.m4a',
    year: 2025,
    ageRating: 'Parental Advisory',
    duration: '3m 59s • 2.0 MB',
    durationSeconds: 239,
    fileSizeFormatted: '2.0 MB',
    fileSizeBytes: 2051414,
    description: 'Unfiltered live college dorm freestyle cypher showcasing clever internal rhyme schemes and impromptu beat rhythm at Reed College.',
    directorOrAuthor: 'Reed Student Cypher',
    audioFormat: 'Stereo Master',
    ratingScore: 9.5,
    studiosOrImprint: 'Reed Underground Tapes',
    isLocal: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 11
  },"""

if old_aud09 in code:
    code = code.replace(old_aud09, new_aud09)
    print("Replaced old_aud09 successfully.")
else:
    print("Warning: old_aud09 not found!")

with open('scripts/integrate_lacie_master_library.py', 'w', encoding='utf-8') as f:
    f.write(code)

print("Saved updated scripts/integrate_lacie_master_library.py.")
