import os
import json

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TARGET_TS = os.path.join(BASE_DIR, 'src', 'data', 'mockCuratedLibrary.ts')

content = '''import { MediaItem, HubDefinition } from '../types/media';

export const BRAND_HUBS: HubDefinition[] = [
  {
    id: 'cinema',
    title: 'CINEMA',
    subtitle: '4K Ultra HD & Feature Films',
    description: 'Immersive cinematic releases, remastered archive classics, and Dolby Vision features.',
    brandLogoText: 'CINEMA',
    ambientColor: '#D4AF37', // Champagne Gold
    accentBorder: 'rgba(212, 175, 55, 0.4)',
    videoPreviewUrl: '/sample_trailer.mp4',
    mediaTypeFilter: 'movie'
  },
  {
    id: 'television',
    title: 'TELEVISION',
    subtitle: 'Episodic Series & Chronicles',
    description: 'Prestige serialization, multi-part open cinema narratives, and original episodic arcs.',
    brandLogoText: 'TELEVISION',
    ambientColor: '#4A90E2', // Sapphire
    accentBorder: 'rgba(74, 144, 226, 0.4)',
    videoPreviewUrl: '/media/movies/anthology_teaser.mp4',
    mediaTypeFilter: 'series'
  },
  {
    id: 'library',
    title: 'THE LIBRARY',
    subtitle: 'Local Folios, Classics & PDFs',
    description: 'Curated typography editions, graduate textbooks, laboratory manuals, and Gutenberg epubs.',
    brandLogoText: 'THE LIBRARY',
    ambientColor: '#C49A45', // Warm Bronze
    accentBorder: 'rgba(196, 154, 69, 0.4)',
    videoPreviewUrl: '/media/movies/tears_of_steel.mp4',
    mediaTypeFilter: 'book'
  },
  {
    id: 'exhibition',
    title: 'EXHIBITION',
    subtitle: 'RAW Photographic Galleries',
    description: 'Medium format landscapes, brutalist architecture, and monochrome street archives.',
    brandLogoText: 'EXHIBITION',
    ambientColor: '#E05A47', // Vermilion
    accentBorder: 'rgba(224, 90, 71, 0.4)',
    videoPreviewUrl: '/sample_cinema.mp4',
    mediaTypeFilter: 'photo'
  },
  {
    id: 'acoustics',
    title: 'ACOUSTICS',
    subtitle: 'Spatial Audio & Studio Masters',
    description: 'High-resolution FLAC recordings, analogue studio tape transfers, and ambient soundscapes.',
    brandLogoText: 'ACOUSTICS',
    ambientColor: '#10B981', // Emerald
    accentBorder: 'rgba(16, 185, 129, 0.4)',
    videoPreviewUrl: '/media/movies/sintel.mp4',
    mediaTypeFilter: 'audio'
  }
];

export const CURATED_MEDIA: MediaItem[] = [
  // =========================================================================
  // 1. CINEMA (FEATURE FILMS & SHORTS - EVERY TITLE HAS A UNIQUE MASTER FILE)
  // =========================================================================
  {
    id: 'cin-01',
    title: 'The Great Oceanic Horizon',
    tagline: 'Deep water currents, uncharted marine trenches, and pristine coastal ecosystems.',
    type: 'movie',
    category: 'Epic Feature',
    genres: ['Documentary', 'Cinematic', '4K Master'],
    backdropUrl: 'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1579783902614-a3fb3927b675?q=80&w=900&auto=format&fit=crop',
    previewVideoUrl: '/sample_cinema.mp4',
    contentUrl: '/sample_cinema.mp4',
    year: 2024,
    ageRating: 'G',
    duration: '46s Showcase',
    durationSeconds: 47,
    description: 'An expansive visual poem capturing untouched oceanic depths, coral sanctuaries, and the harmony of marine currents. Mastered in native high-dynamic-range.',
    directorOrAuthor: 'Jacques Perrin',
    castOrArtists: ['Narrated by Sir Arthur Vance'],
    resolution: '4K Ultra HD',
    audioFormat: 'Dolby Atmos',
    hdrFormat: 'Dolby Vision',
    aspectRatio: '2.39:1 CinemaScope',
    ratingScore: 9.8,
    studiosOrImprint: 'Vesper Oceanographic Archive',
    progress: 0,
    playbackPositionSeconds: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 3,
    chapters: [
      { title: 'I. The Open Coastal Drift', time: 0 },
      { title: 'II. The Coral Barrier Ridge', time: 15 },
      { title: 'III. Pelagic Depths', time: 30 }
    ],
    subtitles: [
      { id: 'en', label: 'English [Original] (SDH)', language: 'en' },
      { id: 'fr', label: 'Français (Sous-titres)', language: 'fr' }
    ]
  },
  {
    id: 'cin-02',
    title: 'View From A Blue Moon',
    tagline: 'When nature awakens, solitude becomes the greatest canvas.',
    type: 'movie',
    category: 'Cinematic Feature',
    genres: ['Action', 'Nature', '4K Master'],
    backdropUrl: 'https://images.unsplash.com/photo-1506744038136-46273834b3fb?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?q=80&w=900&auto=format&fit=crop',
    previewVideoUrl: '/sample_trailer.mp4',
    contentUrl: '/sample_trailer.mp4',
    year: 2024,
    ageRating: 'PG-13',
    duration: '1h 38m',
    durationSeconds: 120,
    description: 'Filmed entirely in 4K resolution across Hawaii, the South Pacific, and African swells. The premier benchmark in surf and ocean cinematography.',
    directorOrAuthor: 'Blake Vincent Kueny',
    castOrArtists: ['John John Florence', 'Nathan Florence'],
    resolution: '4K Ultra HD',
    audioFormat: 'Spatial Audio',
    hdrFormat: 'HDR10+',
    aspectRatio: '1.90:1 IMAX',
    ratingScore: 9.6,
    studiosOrImprint: 'Brain Farm Digital Cinema',
    progress: 0,
    playbackPositionSeconds: 0,
    inWatchlist: true,
    isFavorite: false,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 7,
    chapters: [
      { title: 'I. North Shore Awakening', time: 0 },
      { title: 'II. The South Pacific Trench', time: 45 },
      { title: 'III. Alpenglow Finale', time: 90 }
    ]
  },
  {
    id: 'cin-03',
    title: 'Sintel: The Dragon’s Crest',
    tagline: 'A lonely wanderer traces the shadows of a lost companion across snow peaks.',
    type: 'movie',
    category: 'Fantasy Adventure',
    genres: ['Fantasy', 'Adventure', 'Animation'],
    backdropUrl: '/covers/sintel_cover.jpg',
    posterUrl: '/covers/sintel_cover.jpg',
    previewVideoUrl: '/media/movies/sintel.mp4',
    contentUrl: '/media/movies/sintel.mp4',
    year: 2024,
    ageRating: 'PG-13',
    duration: '14m 48s Master',
    durationSeconds: 888,
    description: 'Driven by devotion, a young swordswoman braves unforgiving tundra and ancient desert ruins in search of the infant dragon Scales, only to encounter a revelation that defies mortal belief.',
    directorOrAuthor: 'Colin Levy',
    castOrArtists: ['Halina Reijn', 'Thom Hoffman'],
    resolution: '4K Ultra HD',
    audioFormat: 'Dolby Atmos',
    hdrFormat: 'Dolby Vision',
    aspectRatio: '2.39:1 CinemaScope',
    ratingScore: 9.8,
    studiosOrImprint: 'Durian Studio Archive',
    inWatchlist: false,
    isFavorite: true,
    progress: 0,
    playbackPositionSeconds: 0,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 12,
    chapters: [
      { title: 'I. The Bleak Tundra Road', time: 0 },
      { title: 'II. Oasis of the Shaman', time: 180 },
      { title: 'III. The Blood-Red Dragon Cave', time: 540 }
    ]
  },
  {
    id: 'cin-04',
    title: 'Tears of Steel: Amsterdam 2048',
    tagline: 'In a dystopian future, a group of scientists attempts to save the world from rogue androids.',
    type: 'movie',
    category: 'Sci-Fi Action',
    genres: ['Sci-Fi', 'VFX Live Action', 'Cyberpunk'],
    backdropUrl: '/covers/tears_of_steel_cover.jpg',
    posterUrl: '/covers/tears_of_steel_cover.jpg',
    previewVideoUrl: '/media/movies/tears_of_steel.mp4',
    contentUrl: '/media/movies/tears_of_steel.mp4',
    year: 2024,
    ageRating: 'PG-13',
    duration: '12m 14s Master',
    durationSeconds: 734,
    description: 'Set in a dystopian future in Amsterdam, a team of military researchers and scientists use advanced neural-link technology to relive past memories and avert an apocalyptic robot invasion.',
    directorOrAuthor: 'Ian Hubert',
    castOrArtists: ['Derek de Lint', 'Sergio Hasselbaink'],
    resolution: '1080p Full HD',
    audioFormat: 'Surround 5.1',
    hdrFormat: 'HDR10',
    aspectRatio: '2.39:1 CinemaScope',
    ratingScore: 9.5,
    studiosOrImprint: 'Blender Foundation VFX Archive',
    progress: 0,
    playbackPositionSeconds: 0,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 15,
    chapters: [
      { title: 'I. The Oude Kerk Defense Post', time: 0 },
      { title: 'II. Biomechanical Calibration', time: 240 },
      { title: 'III. The Floating Sky Armada', time: 510 }
    ]
  },
  {
    id: 'cin-05',
    title: 'Superman: The Mad Scientist',
    tagline: 'Faster than a speeding bullet, more powerful than a locomotive.',
    type: 'movie',
    category: 'Golden Age Cinema',
    genres: ['Action', 'Classic Superhero', 'Animation', 'Academy Award Nominee'],
    backdropUrl: '/covers/superman_1941_cover.jpg',
    posterUrl: '/covers/superman_1941_cover.jpg',
    previewVideoUrl: '/media/movies/superman_1941.mp4',
    contentUrl: '/media/movies/superman_1941.mp4',
    year: 1941,
    ageRating: 'Classic',
    duration: '10m 25s Master',
    durationSeconds: 625,
    description: 'The historic first theatrical cartoon featuring Superman, directed by Dave Fleischer. When an eccentric scientist threatens Metropolis with an electro-magnetic death beam, Clark Kent springs into action.',
    directorOrAuthor: 'Dave Fleischer',
    castOrArtists: ['Bud Collyer (Clark Kent / Superman)', 'Joan Alexander (Lois Lane)'],
    resolution: '1080p Full HD',
    audioFormat: 'Stereo Master',
    hdrFormat: 'SDR BT.709',
    aspectRatio: '4:3 Academy',
    ratingScore: 9.9,
    studiosOrImprint: 'Fleischer Studios • Paramount Pictures',
    progress: 0,
    playbackPositionSeconds: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 5,
    chapters: [
      { title: 'I. The Origin of Kal-El', time: 0 },
      { title: 'II. The Midnight Ransom Demand', time: 140 },
      { title: 'III. Assault on the Electro-Ray Tower', time: 360 }
    ]
  },
  {
    id: 'cin-06',
    title: 'Betty Boop: Snow White',
    tagline: 'Cab Calloway sings the St. James Infirmary Blues in an avant-garde surrealist masterpiece.',
    type: 'movie',
    category: 'Surrealist Jazz Masterpiece',
    genres: ['Jazz', 'Animation', 'Surrealism', 'National Film Registry'],
    backdropUrl: '/covers/bb_snow_white_cover.jpg',
    posterUrl: '/covers/bb_snow_white_cover.jpg',
    previewVideoUrl: '/media/movies/snow_white_1933.mp4',
    contentUrl: '/media/movies/snow_white_1933.mp4',
    year: 1933,
    ageRating: 'Classic',
    duration: '7m 10s Master',
    durationSeconds: 430,
    description: 'Preserved by the United States Library of Congress in the National Film Registry. Featuring legendary rotoscoped choreography by Cab Calloway as the singing Ghost Koko the Clown.',
    directorOrAuthor: 'Roland Crandall & Dave Fleischer',
    castOrArtists: ['Cab Calloway & His Cotton Club Orchestra', 'Mae Questel'],
    resolution: '1080p Full HD',
    audioFormat: 'Stereo Master',
    hdrFormat: 'SDR BT.709',
    aspectRatio: '4:3 Academy',
    ratingScore: 9.9,
    studiosOrImprint: 'Fleischer Studios Jazz Archive',
    progress: 0,
    playbackPositionSeconds: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 6,
    chapters: [
      { title: 'I. The Magic Mirror of Queen Grimhilde', time: 0 },
      { title: 'II. The Mystery of the Frozen Cavern', time: 120 },
      { title: 'III. St. James Infirmary Blues', time: 180 }
    ]
  },
  {
    id: 'cin-07',
    title: 'The Old Man of the Mountain',
    tagline: 'When the mountain awakens, the Harlem jazz pulse echoes across the peaks.',
    type: 'movie',
    category: 'Vintage Harlem Jazz',
    genres: ['Jazz', 'Animation', 'Pre-Code Classic'],
    backdropUrl: '/covers/bb_old_man_of_the_mountain_cover.jpg',
    posterUrl: '/covers/bb_old_man_of_the_mountain_cover.jpg',
    previewVideoUrl: '/media/movies/old_man_of_the_mountain.mp4',
    contentUrl: '/media/movies/old_man_of_the_mountain.mp4',
    year: 1933,
    ageRating: 'Classic',
    duration: '6m 50s Master',
    durationSeconds: 410,
    description: 'Another high-water mark of pre-Code animation featuring the music and rotoscoped dance movements of Cab Calloway. The woodland animals warn Betty of the formidable hermit who rules the high ridge.',
    directorOrAuthor: 'Dave Fleischer',
    castOrArtists: ['Cab Calloway', 'Mae Questel'],
    resolution: '1080p Full HD',
    audioFormat: 'Stereo Master',
    hdrFormat: 'SDR BT.709',
    aspectRatio: '4:3 Academy',
    ratingScore: 9.6,
    studiosOrImprint: 'Fleischer Studios Music Vault',
    progress: 0,
    playbackPositionSeconds: 0,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 8
  },
  {
    id: 'cin-08',
    title: 'Private Eye Popeye',
    tagline: 'The spinach-fueled sailor takes on international intrigue in Paris.',
    type: 'movie',
    category: 'Golden Age Animation',
    genres: ['Animation', 'Comedy', 'Classic'],
    backdropUrl: '/covers/popeye_private_eye_cover.jpg',
    posterUrl: '/covers/popeye_private_eye_cover.jpg',
    previewVideoUrl: '/media/movies/private_eye_popeye.mp4',
    contentUrl: '/media/movies/private_eye_popeye.mp4',
    year: 1954,
    ageRating: 'Classic',
    duration: '6m 30s Master',
    durationSeconds: 390,
    description: 'Popeye travels to Paris to investigate a high-profile diamond heist, crossing paths with his arch-rival Bluto in a series of slapstick detective confrontations.',
    directorOrAuthor: 'Seymour Kneitel',
    castOrArtists: ['Jack Mercer (Popeye)', 'Jackson Beck (Bluto)'],
    resolution: '1080p Full HD',
    audioFormat: 'Stereo Master',
    hdrFormat: 'SDR BT.709',
    aspectRatio: '4:3 Academy',
    ratingScore: 9.4,
    studiosOrImprint: 'Famous Studios • Paramount',
    progress: 0,
    playbackPositionSeconds: 0,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 9
  },
  {
    id: 'cin-09',
    title: 'Abyssal Bioluminescence: Jellyfish Drift',
    tagline: 'Ethereal deep-sea organisms undulating through nocturnal ocean trenches.',
    type: 'movie',
    category: 'Deep Sea Biology',
    genres: ['Marine Biology', 'Nature', '1080p Full HD'],
    backdropUrl: '/covers/jellyfish_drift_cover.jpg',
    posterUrl: '/covers/jellyfish_drift_cover.jpg',
    previewVideoUrl: '/media/movies/jellyfish_drift.mp4',
    contentUrl: '/media/movies/jellyfish_drift.mp4',
    year: 2024,
    ageRating: 'All Ages',
    duration: '30s Marine Master',
    durationSeconds: 30,
    description: 'Cinematic high-framerate study of pelagic scyphozoa gliding through the midnight oceanic layer with pulsing translucent membranes.',
    directorOrAuthor: 'Oceanic Research Laboratory',
    resolution: '1080p Full HD',
    audioFormat: 'Spatial Audio',
    hdrFormat: 'SDR BT.709',
    aspectRatio: '16:9 Widescreen',
    ratingScore: 9.7,
    studiosOrImprint: 'Monterey Marine Institute',
    progress: 0,
    playbackPositionSeconds: 0,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 4
  },
  {
    id: 'cin-10',
    title: 'Echo: Here We Are',
    tagline: 'An introspective visual acoustic meditation on memory and belonging.',
    type: 'movie',
    category: 'Indie Cinema & Music',
    genres: ['Indie', 'Acoustic', 'Narrative Short'],
    backdropUrl: '/covers/echo_hereweare_cover.jpg',
    posterUrl: '/covers/echo_hereweare_cover.jpg',
    previewVideoUrl: '/media/movies/echo_hereweare.mp4',
    contentUrl: '/media/movies/echo_hereweare.mp4',
    year: 2024,
    ageRating: 'PG',
    duration: '3m 45s Cinema',
    durationSeconds: 225,
    description: 'A delicate live-action music film exploring ephemeral memories across sunlit meadowlands and forgotten timber structures.',
    directorOrAuthor: 'Echo Visual Arts Collective',
    resolution: '1080p Full HD',
    audioFormat: 'Stereo Master',
    hdrFormat: 'SDR BT.709',
    aspectRatio: '16:9 Widescreen',
    ratingScore: 9.3,
    studiosOrImprint: 'MediaElement Fine Arts',
    progress: 0,
    playbackPositionSeconds: 0,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 7
  },

  // =========================================================================
  // 2. TELEVISION (EPISODIC SERIES - EACH EPISODE HAS ITS OWN DEDICATED MASTER)
  // =========================================================================
  {
    id: 'tv-01',
    title: 'The Open Movie Chronicles',
    tagline: 'Landmark milestones in collaborative open-source cinema.',
    type: 'series',
    category: 'Cinematic Anthology',
    genres: ['Animation', 'Sci-Fi', 'Anthology Series'],
    backdropUrl: '/covers/big_buck_bunny_cover.jpg',
    posterUrl: '/covers/elephants_dream_cover.jpg',
    previewVideoUrl: '/media/movies/anthology_teaser.mp4',
    contentUrl: '/media/movies/anthology_teaser.mp4',
    year: 2024,
    ageRating: 'TV-PG',
    duration: 'Season 1 • 2 Landmark Episodes',
    description: 'A prestige serialized showcase of milestone open-source short features. Each chapter introduces its own original production universe, character cast, and symphonic score.',
    directorOrAuthor: 'Blender Open Movie Directors',
    castOrArtists: ['Sacha Goedegebure', 'Bassam Kurdali'],
    resolution: '1080p Full HD',
    audioFormat: 'Surround 5.1',
    hdrFormat: 'HDR10',
    aspectRatio: '16:9 Widescreen',
    ratingScore: 9.8,
    studiosOrImprint: 'Open Cinema Foundation Archive',
    inWatchlist: true,
    isFavorite: true,
    progress: 0,
    playbackPositionSeconds: 0,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 2,
    episodes: [
      {
        id: 'ep-01',
        seasonNumber: 1,
        episodeNumber: 1,
        title: 'Big Buck Bunny: The Clearing',
        duration: '10m',
        durationSeconds: 596,
        synopsis: 'A peaceful woodland creature discovers his forest sanctuary besieged by three playful antagonists and orchestrates an ingenious defence.',
        thumbnailUrl: '/covers/big_buck_bunny_cover.jpg',
        videoUrl: '/media/movies/big_buck_bunny.mp4'
      },
      {
        id: 'ep-02',
        seasonNumber: 1,
        episodeNumber: 2,
        title: 'Elephants Dream: The Clockwork Core',
        duration: '11m',
        durationSeconds: 653,
        synopsis: 'Two contrasting travelers journey into the mechanical depths of a living, shifting steampunk apparatus.',
        thumbnailUrl: '/covers/elephants_dream_cover.jpg',
        videoUrl: '/media/movies/elephants_dream.mp4'
      }
    ]
  },

  // =========================================================================
  // 3. THE LIBRARY (LOCAL VOLUMES, GRADUATE TEXTBOOKS, LAB MANUALS & EPUBS)
  // =========================================================================
  {
    id: 'bk-investments-13e',
    title: 'Investments (13th Edition)',
    tagline: 'The market benchmark in modern portfolio theory, capital asset pricing, and security analysis.',
    type: 'book',
    category: 'Finance & Portfolio Theory',
    genres: ['Finance', 'Economics', 'Portfolio Theory', 'McGraw Hill', 'PDF Master'],
    backdropUrl: '/covers/investments_cover.jpg',
    posterUrl: '/covers/investments_cover.jpg',
    previewVideoUrl: '/sample_trailer.mp4',
    contentUrl: '/library-files/investments',
    localPath: 'Library/Investments (13th edition) -- Zvi Bodie, Alex Kane, Alan J_ Marcus -- 13, 2023 -- McGraw Hill LLC -- 9781264412662 -- 901beb28c377308cfd01554dc47267ae -- Anna’s Archive.pdf',
    year: 2023,
    ageRating: 'PDF',
    duration: '1,073 pages • 14.3 MB',
    fileSizeFormatted: '14.3 MB',
    fileSizeBytes: 14956419,
    description: 'The premier graduate and undergraduate textbook on investments by Zvi Bodie, Alex Kane, and Alan J. Marcus. Blends rigorous foundational theory with actionable real-world security analysis, macroeconomic forecasting, debt securities, derivative markets, and active portfolio management.',
    directorOrAuthor: 'Zvi Bodie, Alex Kane, Alan J. Marcus',
    ratingScore: 9.9,
    studiosOrImprint: 'McGraw Hill LLC • ISBN 9781264412662',
    isLocal: true,
    mimeType: 'application/pdf',
    progress: 0,
    playbackPositionSeconds: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 12,
    bookData: {
      author: 'Zvi Bodie, Alex Kane, Alan J. Marcus',
      totalPages: 1073,
      currentChapter: 0,
      publishedYear: 2023,
      chapters: [
        { id: 'inv-01', title: 'Part I: Elements of Investments & Asset Classes (pp. 30-120)', content: 'Money and capital markets, treasury yields, equities, and global exchange trade mechanics.' },
        { id: 'inv-02', title: 'Part II: Portfolio Theory & Optimal Risky Portfolios (pp. 121-280)', content: 'Risk aversion, utility theory, diversification, and the Markowitz efficient frontier.' },
        { id: 'inv-03', title: 'Part III: Capital Market Equilibrium & CAPM (pp. 281-420)', content: 'Capital Asset Pricing Model, beta risk coefficients, multi-factor models, and Arbitrage Pricing Theory.' },
        { id: 'inv-04', title: 'Part IV: Fixed-Income Securities & Yield Curves (pp. 421-590)', content: 'Bond pricing, duration, convexity, and immunization strategies against interest rate risk.' },
        { id: 'inv-05', title: 'Part V: Security Analysis & Equity Valuation (pp. 591-740)', content: 'Discounted cash flow, intrinsic value metrics, and macroeconomic industry cycle analysis.' },
        { id: 'inv-06', title: 'Part VI: Options, Futures & Derivative Markets (pp. 741-920)', content: 'Black-Scholes-Merton option pricing, binomial trees, credit default swaps, and portfolio insurance.' },
        { id: 'inv-07', title: 'Part VII: Applied Portfolio Management & Performance Evaluation (pp. 921-1073)', content: 'Sharpe ratio, Treynor measure, Jensen alpha, style analysis, and active hedge fund management.' }
      ]
    }
  },
  {
    id: 'bk-p231-lab-manual',
    title: 'P231 Laboratory Manual',
    tagline: 'Experimental Physics & Advanced Laboratory Measurement Protocol 2025.',
    type: 'book',
    category: 'Experimental Physics',
    genres: ['Physics', 'Laboratory Sciences', 'Electromagnetism', 'Academic', 'PDF Master'],
    backdropUrl: '/covers/p231_cover.jpg',
    posterUrl: '/covers/p231_cover.jpg',
    previewVideoUrl: '/sample_cinema.mp4',
    contentUrl: '/library-files/p231',
    localPath: 'Library/P231_Lab_Manual_25.pdf',
    year: 2025,
    ageRating: 'PDF',
    duration: '127 pages • 7.9 MB',
    fileSizeFormatted: '7.9 MB',
    fileSizeBytes: 8279834,
    description: 'The definitive laboratory curriculum and measurement guide for P231 Experimental Physics. Covers DC circuits, Kirchhoff’s rules, Joule’s heating law, digital multimeters, oscilloscope calibration, precision error propagation, and advanced electrodynamics.',
    directorOrAuthor: 'Department of Physics',
    ratingScore: 9.8,
    studiosOrImprint: 'Physics Faculty Laboratory Archive • 2025 Edition',
    isLocal: true,
    mimeType: 'application/pdf',
    progress: 0,
    playbackPositionSeconds: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 14,
    bookData: {
      author: 'Department of Physics',
      totalPages: 127,
      currentChapter: 0,
      publishedYear: 2025,
      chapters: [
        { id: 'p231-01', title: 'Lab 1: Experimental Error Analysis & Uncertainty Propagation', content: 'Measurement precision, systematic versus random error, and Gaussian distributions.' },
        { id: 'p231-02', title: 'Lab 2: DC Circuits, Current, Voltage & Kirchhoff’s Rules', content: 'Verification of node current conservation and closed loop potential drops.' },
        { id: 'p231-03', title: 'Lab 3: Joule’s Law & Electrical Power Dissipation', content: 'Thermal dissipation measurements and electrical resistance scaling.' },
        { id: 'p231-04', title: 'Lab 4: Resistors, Potentiometers & Precision Multimeters', content: 'Internal loading resistance, Wheatstone bridge circuits, and sensor calibration.' }
      ]
    }
  },
  {
    id: 'bk-paca-contemporary-art',
    title: 'The Photograph as Contemporary Art',
    tagline: 'An essential survey of photography’s ascension in the contemporary fine art pantheon.',
    type: 'book',
    category: 'Contemporary Visual Art',
    genres: ['Contemporary Art', 'Photography', 'Visual Culture', 'Monograph', 'PDF Master'],
    backdropUrl: '/covers/paca_cover.jpg',
    posterUrl: '/covers/paca_cover.jpg',
    previewVideoUrl: '/sample_trailer.mp4',
    contentUrl: '/library-files/paca',
    localPath: 'Library/PACA-Photograph as Contemporary Art.pdf',
    year: 2024,
    ageRating: 'PDF',
    duration: '115 pages • 79.1 MB',
    fileSizeFormatted: '79.1 MB',
    fileSizeBytes: 82995098,
    description: 'Charlotte Cotton’s critically acclaimed exploration of contemporary fine art photography. Interrogates tableau photography, intimate domestic narratives, deadpan documentary aesthetics, the manipulation of historical archives, and photographic conceptualism.',
    directorOrAuthor: 'Charlotte Cotton',
    ratingScore: 9.9,
    studiosOrImprint: 'Thames & Hudson World of Art • PACA Curatorial Archive',
    isLocal: true,
    mimeType: 'application/pdf',
    progress: 0,
    playbackPositionSeconds: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 16,
    bookData: {
      author: 'Charlotte Cotton',
      totalPages: 115,
      currentChapter: 0,
      publishedYear: 2024,
      chapters: [
        { id: 'paca-01', title: 'Chapter 1: If This Is Art — Tableau & Staged Narrative', content: 'Constructed narratives, cinematic tableaux, and the theatrical staging of photographic reality.' },
        { id: 'paca-02', title: 'Chapter 2: Once Upon a Time — Storytelling & Micro-Histories', content: 'Personal diaries, autobiographical documentation, and poetic fragmented storytelling.' },
        { id: 'paca-03', title: 'Chapter 3: Deadpan — Objective Vision & Architecture', content: 'The cool, detached, large-format documentary aesthetics pioneered by the Becher School.' },
        { id: 'paca-04', title: 'Chapter 4: Something and Nothing — The Ordinary Elevated', content: 'Sculptural ephemera, everyday still lifes, and the transformation of unremarkable objects through optics.' }
      ]
    }
  },
  {
    id: 'bk-01',
    title: 'The Great Gatsby',
    tagline: 'So we beat on, boats against the current, borne back ceaselessly into the past.',
    type: 'book',
    category: 'Modernist Classic',
    genres: ['Literature', 'American Modernism', 'Novel', 'EPUB'],
    backdropUrl: 'https://images.unsplash.com/photo-1544716278-ca5e3f4abd8c?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1544716278-ca5e3f4abd8c?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/library-files/F_Scott_Fitzgerald_The_Great_Gatsby.epub',
    localPath: 'Library/F_Scott_Fitzgerald_The_Great_Gatsby.epub',
    year: 1925,
    ageRating: 'Classic',
    duration: '9 Chapters • 180 pages',
    description: 'F. Scott Fitzgerald’s crystalline depiction of the Jazz Age, obsession, and the elusive green light at the end of Daisy Buchanan’s dock. Set in Long Island in the summer of 1922.',
    directorOrAuthor: 'F. Scott Fitzgerald',
    ratingScore: 9.8,
    studiosOrImprint: 'Charles Scribner’s Sons — Vesper Fine Press Edition',
    progress: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 5,
    bookData: {
      author: 'F. Scott Fitzgerald',
      totalPages: 180,
      currentChapter: 0,
      publishedYear: 1925,
      chapters: [
        {
          id: 'gg-01',
          title: 'Chapter I: The Advice of My Father',
          content: `In my younger and more vulnerable years my father gave me some advice that I’ve been turning over in my mind ever since.

“Whenever you feel like criticizing any one,” he told me, “just remember that all the people in this world haven’t had the advantages that you’ve had.”

He didn’t say any more, but we’ve always been unusually communicative in a reserved way, and I understood that he meant a great deal more than that. In consequence, I’m inclined to reserve all judgements, a habit that has opened up many curious natures to me and also made me the victim of not a few veteran bores.`
        },
        {
          id: 'gg-02',
          title: 'Chapter II: The Valley of Ashes',
          content: `About half way between West Egg and New York the motor road hastily joins the railroad and runs beside it for a quarter of a mile, so as to shrink away from a certain desolate area of land. This is a valley of ashes — a fantastic farm where ashes grow like wheat into ridges and hills and grotesque gardens; where ashes take the forms of houses and chimneys and rising smoke and, finally, with a transcendent effort, of men who move dimly and already crumbling through the powdery air.`
        }
      ]
    }
  },
  {
    id: 'bk-02',
    title: 'Meditations of Marcus Aurelius',
    tagline: 'Waste no more time arguing about what a good man should be. Be one.',
    type: 'book',
    category: 'Stoic Philosophy',
    genres: ['Philosophy', 'Ancient Rome', 'Ethics', 'EPUB'],
    backdropUrl: 'https://images.unsplash.com/photo-1506880018603-83d5b814b5a6?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1456513080510-7bf3a84b82f8?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/library-files/Marcus_Aurelius_Meditations.epub',
    localPath: 'Library/Marcus_Aurelius_Meditations.epub',
    year: 180,
    ageRating: 'Classic',
    duration: '12 Books • 240 pages',
    description: 'Private personal journals written by the Roman Emperor Marcus Aurelius between 170 and 180 AD while on military campaigns in Central Europe. The foundational pillar of practical Stoicism.',
    directorOrAuthor: 'Marcus Aurelius Antoninus',
    ratingScore: 9.9,
    studiosOrImprint: 'Imperial Roman Archive — Translated by Gregory Hays',
    inWatchlist: true,
    isFavorite: true,
    progress: 0,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 10,
    bookData: {
      author: 'Marcus Aurelius',
      totalPages: 240,
      currentChapter: 0,
      publishedYear: 180,
      chapters: [
        {
          id: 'ma-01',
          title: 'Book I: Debts and Lessons',
          content: `1. From my grandfather Verus I learned good morals and the government of my temper.
2. From the reputation and remembrance of my father, modesty and a manly character.
3. From my mother, piety and beneficence, and abstinence, not only from evil deeds, but even from evil thoughts.
4. From my great-grandfather, not to have frequented public schools, and to have had good teachers at home.`
        },
        {
          id: 'ma-02',
          title: 'Book II: On the River Granua',
          content: `When you wake up in the morning, tell yourself: The people I deal with today will be meddling, ungrateful, arrogant, dishonest, jealous, and surly. They are like this because they cannot distinguish good from evil.

But I have seen the beauty of good, and the ugliness of evil, and have recognized that the wrongdoer has a nature related to my own — not of the same blood or birth, but the same mind, and possessing a share of the divine. And so none of them can hurt me.`
        }
      ]
    }
  },
  {
    id: 'bk-03',
    title: 'Frankenstein; or, The Modern Prometheus',
    tagline: 'Beware; for I am fearless, and therefore powerful.',
    type: 'book',
    category: 'Gothic & Speculative Fiction',
    genres: ['Gothic Fiction', 'Horror', 'Romanticism', 'EPUB'],
    backdropUrl: 'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1544716278-ca5e3f4abd8c?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/library-files/Mary_Shelley_Frankenstein.epub',
    localPath: 'Library/Mary_Shelley_Frankenstein.epub',
    year: 1818,
    ageRating: 'Classic',
    duration: '24 Chapters • 280 pages',
    description: 'Mary Shelley’s gothic masterpiece detailing Victor Frankenstein’s fateful ambition to conquer mortality, and the tragic existential yearning of the sentient being he abandoned.',
    directorOrAuthor: 'Mary Wollstonecraft Shelley',
    ratingScore: 9.8,
    studiosOrImprint: 'Lackington, Hughes, Harding — Vesper Vault Edition',
    progress: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 6,
    bookData: {
      author: 'Mary Shelley',
      totalPages: 280,
      currentChapter: 0,
      publishedYear: 1818,
      chapters: [
        {
          id: 'fr-01',
          title: 'Chapter I: Genevese Lineage & Early Youth',
          content: `I am by birth a Genevese, and my family is one of the most distinguished of that republic. My ancestors had been for many years counsellors and syndics, and my father had filled several public situations with honour and reputation.`
        },
        {
          id: 'fr-02',
          title: 'Chapter IV: The Secret of Infusing Life',
          content: `From this day natural philosophy, and particularly chemistry, in the most comprehensive sense of the term, became nearly my sole occupation. I read with ardour those works, so full of genius and discrimination, which modern inquirers have written on these subjects.`
        }
      ]
    }
  },
  {
    id: 'bk-04',
    title: 'The Art of War (孫子兵法)',
    tagline: 'In the midst of chaos, there is also opportunity.',
    type: 'book',
    category: 'Ancient Strategy & Philosophy',
    genres: ['Philosophy', 'Military Strategy', 'Eastern Classics', 'EPUB'],
    backdropUrl: 'https://images.unsplash.com/photo-1506744038136-46273834b3fb?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1513694203232-719a280e022f?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/library-files/Sun_Tzu_The_Art_of_War.epub',
    localPath: 'Library/Sun_Tzu_The_Art_of_War.epub',
    year: -500,
    ageRating: 'Classic',
    duration: '13 Chapters • 120 pages',
    description: 'The definitive ancient Chinese military treatise attributed to Sun Tzu. Thirteen chapters expounding the psychology of victory, supreme diplomacy, and the avoidance of futile conflict.',
    directorOrAuthor: 'Sun Tzu (Trans. Lionel Giles)',
    ratingScore: 9.9,
    studiosOrImprint: 'Bamboo Annals Imperial Archive — Vesper Sovereign Edition',
    progress: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 11,
    bookData: {
      author: 'Sun Tzu',
      totalPages: 120,
      currentChapter: 0,
      publishedYear: -500,
      chapters: [
        {
          id: 'aow-01',
          title: 'Chapter I: Laying Plans (始計)',
          content: `Sun Tzu said: The art of war is of vital importance to the State. It is a matter of life and death, a road either to safety or to ruin. Hence it is a subject of inquiry which can on no account be neglected.`
        },
        {
          id: 'aow-03',
          title: 'Chapter III: Attack by Stratagem (謀攻)',
          content: `Sun Tzu said: In the practical art of war, the best thing of all is to take the enemy\'s country whole and intact; to shatter and destroy it is not so good. So, too, it is better to recapture an army entire than to destroy it.`
        }
      ]
    }
  },
  {
    id: 'bk-05',
    title: 'The Metamorphosis (Die Verwandlung)',
    tagline: 'As Gregor Samsa awoke one morning from uneasy dreams, he found himself transformed.',
    type: 'book',
    category: 'Existentialist Masterpiece',
    genres: ['Fiction', 'Absurdism', 'Modernism', 'EPUB'],
    backdropUrl: 'https://images.unsplash.com/photo-1506880018603-83d5b814b5a6?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1456513080510-7bf3a84b82f8?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/library-files/Franz_Kafka_The_Metamorphosis.epub',
    localPath: 'Library/Franz_Kafka_The_Metamorphosis.epub',
    year: 1915,
    ageRating: 'Classic',
    duration: '3 Parts • 95 pages',
    description: 'Franz Kafka’s haunting parable of modern estrangement. Traveling salesman Gregor Samsa awakens in Prague to find his human form displaced by an armored, sprawling insect.',
    directorOrAuthor: 'Franz Kafka (Trans. David Wyllie)',
    ratingScore: 9.7,
    studiosOrImprint: 'Kurt Wolff Verlag Leipzig — Vesper Archive',
    progress: 0,
    inWatchlist: true,
    isFavorite: false,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 9,
    bookData: {
      author: 'Franz Kafka',
      totalPages: 95,
      currentChapter: 0,
      publishedYear: 1915,
      chapters: [
        {
          id: 'kf-01',
          title: 'Part I: The Awakening of Gregor Samsa',
          content: `One morning, when Gregor Samsa woke from troubled dreams, he found himself transformed in his bed into a horrible vermin. He lay on his armour-like back, and if he lifted his head a little he could see his brown belly, slightly domed and divided by arches into stiff sections.`
        }
      ]
    }
  },
  {
    id: 'bk-06',
    title: 'The Adventures of Sherlock Holmes',
    tagline: 'When you have eliminated the impossible, whatever remains, however improbable, must be the truth.',
    type: 'book',
    category: 'Victorian Detective Fiction',
    genres: ['Mystery', 'Detective', 'Victorian', 'Classics', 'EPUB'],
    backdropUrl: 'https://images.unsplash.com/photo-1544716278-ca5e3f4abd8c?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/library-files/Arthur_Conan_Doyle_Sherlock_Holmes.epub',
    localPath: 'Library/Arthur_Conan_Doyle_Sherlock_Holmes.epub',
    year: 1892,
    ageRating: 'Classic',
    duration: '12 Stories • 307 pages',
    description: 'Sir Arthur Conan Doyle’s collection of twelve immortal detective tales featuring master of deduction Sherlock Holmes and Dr. John H. Watson at 221B Baker Street.',
    directorOrAuthor: 'Sir Arthur Conan Doyle',
    ratingScore: 9.9,
    studiosOrImprint: 'The Strand Magazine • Project Gutenberg Edition',
    progress: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 3,
    bookData: {
      author: 'Sir Arthur Conan Doyle',
      totalPages: 307,
      currentChapter: 0,
      publishedYear: 1892,
      chapters: [
        {
          id: 'sh-01',
          title: 'I. A Scandal in Bohemia',
          content: `To Sherlock Holmes she is always THE woman. I have seldom heard him mention her under any other name. In his eyes she eclipses and predominates the whole of her sex. It was not that he felt any emotion akin to love for Irene Adler. All emotions, and that one particularly, were abhorrent to his cold, precise but admirably balanced mind.`
        },
        {
          id: 'sh-02',
          title: 'II. The Red-Headed League',
          content: `I had called upon my friend, Mr. Sherlock Holmes, one day in the autumn of last year and found him in deep conversation with a very stout, florid-faced, elderly gentleman with fiery red hair. With an apology for my intrusion, I was about to withdraw when Holmes pulled me abruptly into the room and closed the door behind me.`
        }
      ]
    }
  },
  {
    id: 'bk-07',
    title: "Alice's Adventures in Wonderland",
    tagline: 'Curiouser and curiouser!',
    type: 'book',
    category: 'Literary Nonsense & Fantasy',
    genres: ['Fantasy', 'Victorian', 'Classics', 'EPUB'],
    backdropUrl: 'https://images.unsplash.com/photo-1506744038136-46273834b3fb?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1579783902614-a3fb3927b675?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/library-files/Lewis_Carroll_Alice_in_Wonderland.epub',
    localPath: 'Library/Lewis_Carroll_Alice_in_Wonderland.epub',
    year: 1865,
    ageRating: 'All Ages',
    duration: '12 Chapters • 192 pages',
    description: 'Lewis Carroll’s timeless masterpiece of mathematical whim, anthropomorphic riddles, and subterranean marvels following Alice down the rabbit hole.',
    directorOrAuthor: 'Lewis Carroll (Charles Lutwidge Dodgson)',
    ratingScore: 9.7,
    studiosOrImprint: 'Macmillan and Co. London • Project Gutenberg',
    progress: 0,
    inWatchlist: false,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 4,
    bookData: {
      author: 'Lewis Carroll',
      totalPages: 192,
      currentChapter: 0,
      publishedYear: 1865,
      chapters: [
        {
          id: 'al-01',
          title: 'Chapter I: Down the Rabbit-Hole',
          content: `Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do: once or twice she had peeped into the book her sister was reading, but it had no pictures or conversations in it, “and what is the use of a book,” thought Alice “without pictures or conversations?”`
        },
        {
          id: 'al-02',
          title: 'Chapter II: The Pool of Tears',
          content: `“Curiouser and curiouser!” cried Alice (she was so much surprised, that for the moment she quite forgot how to speak good English); “now I’m opening out like the largest telescope that ever was! Good-bye, feet!”`
        }
      ]
    }
  },
  {
    id: 'bk-08',
    title: 'Moby Dick; or, The Whale',
    tagline: 'Call me Ishmael.',
    type: 'book',
    category: 'Epic American Literature',
    genres: ['Adventure', 'Sea Epic', 'Philosophy', 'Classics', 'EPUB'],
    backdropUrl: 'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/library-files/Herman_Melville_Moby_Dick.epub',
    localPath: 'Library/Herman_Melville_Moby_Dick.epub',
    year: 1851,
    ageRating: 'Classic',
    duration: '135 Chapters • 635 pages',
    description: 'Herman Melville’s towering maritime epic following Captain Ahab’s monomaniacal pursuit of the great white whale across the roaring Pacific swells.',
    directorOrAuthor: 'Herman Melville',
    ratingScore: 9.8,
    studiosOrImprint: 'Harper & Brothers New York • Project Gutenberg',
    progress: 0,
    inWatchlist: true,
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 7,
    bookData: {
      author: 'Herman Melville',
      totalPages: 635,
      currentChapter: 0,
      publishedYear: 1851,
      chapters: [
        {
          id: 'md-01',
          title: 'Chapter 1: Loomings',
          content: `Call me Ishmael. Some years ago — never mind how long precisely — having little or no money in my purse, and nothing particular to interest me on shore, I thought I would sail about a little and see the watery part of the world. It is a way I have of driving off the spleen and regulating the circulation.`
        },
        {
          id: 'md-02',
          title: 'Chapter 36: The Quarter-Deck',
          content: `“All visible objects, man, are but as pasteboard masks. But in each event — in the living act, the undoubted deed — there, some unknown but still reasoning thing puts forth the mouldings of its features from behind the unreasoning mask. If man will strike, strike through the mask!”`
        }
      ]
    }
  },
  {
    id: 'bk-09',
    title: 'Dracula',
    tagline: 'I am the monster that breathing men would kill. I am Dracula.',
    type: 'book',
    category: 'Gothic Horror Classic',
    genres: ['Horror', 'Gothic', 'Epistolary', 'Classics', 'EPUB'],
    backdropUrl: 'https://images.unsplash.com/photo-1506880018603-83d5b814b5a6?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1544716278-ca5e3f4abd8c?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/library-files/Bram_Stoker_Dracula.epub',
    localPath: 'Library/Bram_Stoker_Dracula.epub',
    year: 1897,
    ageRating: 'Classic',
    duration: '27 Chapters • 418 pages',
    description: 'Bram Stoker’s epistolary masterpiece chronicling Count Dracula’s attempt to relocate from Transylvania to Victorian England, and the desperate battle led by Professor Abraham Van Helsing.',
    directorOrAuthor: 'Bram Stoker',
    ratingScore: 9.8,
    studiosOrImprint: 'Archibald Constable and Co • Project Gutenberg',
    progress: 0,
    inWatchlist: true,
    isFavorite: false,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 8,
    bookData: {
      author: 'Bram Stoker',
      totalPages: 418,
      currentChapter: 0,
      publishedYear: 1897,
      chapters: [
        {
          id: 'dr-01',
          title: 'Chapter I: Jonathan Harker’s Journal (3 May. Bistritz)',
          content: `3 May. Bistritz. — Left Munich at 8:35 P. M., on 1st May, arriving at Vienna early next morning; should have arrived at 6:46, but train was an hour late. Buda-Pesth seems a wonderful place, from the glimpse which I got of it from the train and the little I could walk through the streets.`
        },
        {
          id: 'dr-02',
          title: 'Chapter II: Welcome to Castle Dracula',
          content: `The Count halted, put down my bags, closed the door, and crossing the room, opened another door, which led into a small octagonal room lit by a single lamp, and seemingly without a window of any sort. “I pray you, be seated and sup how you will. You must excuse me that I do not join you; but I have dined already, and I do not sup.”`
        }
      ]
    }
  },

  // =========================================================================
  // 4. EXHIBITION (MEDIUM FORMAT PHOTOGRAPHY GALLERIES)
  // =========================================================================
  {
    id: 'ph-01',
    title: 'Monoliths: Brutalist Concrete in Berlin',
    tagline: 'Raw aggregate, cantilevered geometry, and the solemn weight of post-war stone.',
    type: 'photo',
    category: 'Architectural Exhibition',
    genres: ['Fine Art', 'Architecture', 'Monochrome'],
    backdropUrl: 'https://images.unsplash.com/photo-1513694203232-719a280e022f?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1513694203232-719a280e022f?q=80&w=900&auto=format&fit=crop',
    contentUrl: 'https://images.unsplash.com/photo-1513694203232-719a280e022f?q=80&w=2400&auto=format&fit=crop',
    year: 2024,
    ageRating: 'Retina Pro',
    duration: 'RAW Exhibition • 100 MP',
    description: 'Captured with a 100-megapixel medium format sensor across Kreuzberg and Tiergarten. High-contrast monochrome plates revealing microscopic grain in untreated hydraulic cement.',
    directorOrAuthor: 'Julian Von Kessel',
    resolution: 'Retina Pro',
    ratingScore: 9.7,
    studiosOrImprint: 'Kessel Studio Zurich',
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 1,
    photoData: {
      camera: 'Hasselblad X2D 100C',
      lens: 'XCD 55mm f/2.5 V',
      aperture: 'f/5.6',
      shutter: '1/320s',
      iso: 64,
      focalLength: '55mm (43mm equiv)',
      location: 'Berlin-Kreuzberg, Germany',
      dimensions: '11656 × 8742 px',
      colorSpace: 'Hasselblad Natural Color (HNCS)'
    }
  },
  {
    id: 'ph-02',
    title: 'Dolomite Ridge at First Light',
    tagline: 'Alpenglow grazing jagged limestone towers at 2,800 meters.',
    type: 'photo',
    category: 'Alpine Exhibition',
    genres: ['Landscape', 'Nature', 'Medium Format'],
    backdropUrl: 'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?q=80&w=900&auto=format&fit=crop',
    contentUrl: 'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?q=80&w=2400&auto=format&fit=crop',
    year: 2024,
    ageRating: 'Retina Pro',
    duration: 'Single Plate • 61 MP',
    description: 'Standing at Seceda ridge at 05:40 AM beneath freezing gale-force downdrafts. The pale coral morning light striking the western escarpment.',
    directorOrAuthor: 'Elena Rossi',
    resolution: 'Retina Pro',
    ratingScore: 9.8,
    studiosOrImprint: 'Cortina Alpine Gallery',
    isFavorite: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 4,
    photoData: {
      camera: 'Sony α1',
      lens: 'FE 24-70mm f/2.8 GM II',
      aperture: 'f/8.0',
      shutter: '1/125s',
      iso: 100,
      focalLength: '35mm',
      location: 'Val Gardena, Dolomites, Italy',
      dimensions: '9504 × 6336 px',
      colorSpace: 'Adobe RGB 1998'
    }
  },
  {
    id: 'ph-03',
    title: 'Kyoto Rain Reflections',
    tagline: 'Lantern light diffusing through wet slate tiles in Gion.',
    type: 'photo',
    category: 'Street Noir',
    genres: ['Street', 'Cinematic', 'Rain'],
    backdropUrl: 'https://images.unsplash.com/photo-1493976040374-85c8e12f0c0e?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1493976040374-85c8e12f0c0e?q=80&w=900&auto=format&fit=crop',
    contentUrl: 'https://images.unsplash.com/photo-1493976040374-85c8e12f0c0e?q=80&w=2400&auto=format&fit=crop',
    year: 2023,
    ageRating: 'Retina Pro',
    duration: 'Plate • 47 MP',
    description: 'A quiet midnight rainfall in the narrow alleys of historical Gion. The amber glow of paper and cedar timber shimmering on wet basalt cobbles.',
    directorOrAuthor: 'Kenji Takahashi',
    resolution: 'Retina Pro',
    ratingScore: 9.5,
    studiosOrImprint: 'Heian Fine Art Archive',
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 14,
    photoData: {
      camera: 'Leica M11-P',
      lens: 'Summilux-M 35mm f/1.4 ASPH',
      aperture: 'f/1.4',
      shutter: '1/60s',
      iso: 800,
      focalLength: '35mm',
      location: 'Gion District, Kyoto, Japan',
      dimensions: '8192 × 5464 px',
      colorSpace: 'DCI-P3 Wide Gamut'
    }
  },

  // =========================================================================
  // 5. ACOUSTICS (AUDIO & MUSIC - EVERY TITLE HAS A UNIQUE 320K/FLAC MASTER)
  // =========================================================================
  {
    id: 'aud-01',
    title: 'Moonlight Sonata: Adagio Sostenuto (Op. 27 No. 2)',
    tagline: 'Ludwig van Beethoven’s timeless nocturnal masterwork for solo piano.',
    type: 'audio',
    category: 'Classical Piano Master',
    genres: ['Classical', 'Piano Solo', 'Master Recording'],
    backdropUrl: 'https://images.unsplash.com/photo-1520523839898-507127027fc6?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1520523839898-507127027fc6?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/media/audio/beethoven_moonlight_sonata.mp3',
    year: 1801,
    ageRating: 'Lossless Master',
    duration: '5m 59s Master',
    durationSeconds: 359,
    description: 'Ludwig van Beethoven’s legendary Piano Sonata No. 14 in C-sharp minor “Quasi una fantasia”. Recorded with Steinway Concert Grand piano and vintage Neumann tube microphones.',
    directorOrAuthor: 'Ludwig van Beethoven • Bernd Krueger',
    audioFormat: '320kbps High-Bitrate Master',
    ratingScore: 9.9,
    studiosOrImprint: 'Classical Archive Master Series',
    isFavorite: true,
    inWatchlist: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 1,
    audioData: {
      artist: 'Ludwig van Beethoven (Perf. Bernd Krueger)',
      album: 'Complete Piano Sonatas (Vol. III)',
      trackNumber: 1,
      totalTracks: 3,
      sampleRate: '44.1 kHz',
      bitDepth: '320kbps MP3 Master',
      lyrics: `[00:00] Continuous triplet ostinato in the right hand...
[00:25] Solemn octave bass motif enters in C-sharp minor...
[01:10] Melodic theme rises with delicate melancholic inflection...
[02:30] Modulation to E major and return to the main nocturnal theme.`
    }
  },
  {
    id: 'aud-02',
    title: 'Sintel: The Symphonic Fantasy Suite',
    tagline: 'Composed by Jan Morgenstern, performed by the 52-piece Dutch Film Orchestra.',
    type: 'audio',
    category: 'Symphonic Film Score',
    genres: ['Orchestral', 'Soundtrack', 'Fantasy'],
    backdropUrl: '/covers/sintel_cover.jpg',
    posterUrl: '/covers/sintel_cover.jpg',
    contentUrl: '/media/audio/sintel_orchestral_suite.mp3',
    year: 2024,
    ageRating: 'Lossless Master',
    duration: '14m 48s Suite',
    durationSeconds: 888,
    description: 'The complete symphonic master recording for Sintel, featuring delicate celtic harp, solo soprano voice, and sweeping cinematic brass crescendos.',
    directorOrAuthor: 'Jan Morgenstern & The Dutch Film Orchestra',
    audioFormat: '320kbps Studio Master',
    ratingScore: 9.8,
    studiosOrImprint: 'Durian Audio Labs',
    isFavorite: true,
    inWatchlist: false,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 3,
    audioData: {
      artist: 'Jan Morgenstern',
      album: 'Sintel: Original Orchestral Soundtrack',
      trackNumber: 1,
      totalTracks: 1,
      sampleRate: '48.0 kHz',
      bitDepth: '320kbps Master',
      lyrics: `[00:00] Prologue: Wind in the Tundra (Solo Celtic Harp)
[02:15] Scales Theme: Tender Woodwinds & Strings
[06:30] Desert Journey: Percussive Ostinato
[11:00] The Dragon Climax: Full 52-piece Brass & Timpani`
    }
  },
  {
    id: 'aud-03',
    title: 'Tears of Steel: Cyberpunk Modular Synthesizer',
    tagline: 'Analogue Moog modular, Buchla pulses, and dark dystopian basslines.',
    type: 'audio',
    category: 'Electronic & Modular Synth',
    genres: ['Electronic', 'Cyberpunk', 'Soundtrack'],
    backdropUrl: '/covers/tears_of_steel_cover.jpg',
    posterUrl: '/covers/tears_of_steel_cover.jpg',
    contentUrl: '/media/audio/tears_of_steel_synth_score.mp3',
    year: 2024,
    ageRating: 'Lossless Master',
    duration: '12m 14s Score',
    durationSeconds: 734,
    description: 'Raw modular synthesizer patches recorded directly through analog consoles. Driving rhythmic pulses, industrial percussion, and haunting melodic synthesizer leads.',
    directorOrAuthor: 'Joram van Tussenbroek',
    audioFormat: '320kbps Studio Master',
    ratingScore: 9.6,
    studiosOrImprint: 'Mango Audio Works',
    isFavorite: false,
    inWatchlist: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 4,
    audioData: {
      artist: 'Joram van Tussenbroek',
      album: 'Tears of Steel: Amsterdam 2048 OST',
      trackNumber: 1,
      totalTracks: 1,
      sampleRate: '48.0 kHz',
      bitDepth: '320kbps Master',
      lyrics: `[00:00] Neural handshake frequency modulation...
[03:40] Arpeggiated sequence with tape-delay saturation...
[07:15] Deep analog low-pass filter sweep...
[10:30] Sub-bass drone resolution.`
    }
  },
  {
    id: 'aud-04',
    title: 'Elephants Dream: Steampunk Acoustic Soundscape',
    tagline: 'Clocks, steam pistons, cello drones, and surreal acoustic textures.',
    type: 'audio',
    category: 'Experimental Ambient',
    genres: ['Acoustic', 'Surrealism', 'Ambient'],
    backdropUrl: '/covers/elephants_dream_cover.jpg',
    posterUrl: '/covers/elephants_dream_cover.jpg',
    contentUrl: '/media/audio/elephants_dream_soundscape.mp3',
    year: 2024,
    ageRating: 'Lossless Master',
    duration: '10m 53s Master',
    durationSeconds: 653,
    description: 'An evocative acoustic score capturing the mechanical breathing of an enormous shifting apparatus. Low bowed strings, resonant metallic chimes, and minimalist harmonies.',
    directorOrAuthor: 'Jan Morgenstern',
    audioFormat: '320kbps Studio Master',
    ratingScore: 9.5,
    studiosOrImprint: 'Orange Studio Sound',
    isFavorite: true,
    inWatchlist: false,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 6,
    audioData: {
      artist: 'Jan Morgenstern',
      album: 'Elephants Dream: Original Mechanical Score',
      trackNumber: 1,
      totalTracks: 1,
      sampleRate: '48.0 kHz',
      bitDepth: '320kbps Master'
    }
  },
  {
    id: 'aud-05',
    title: 'Big Buck Bunny: Pastoral Woodwind Suite',
    tagline: 'Whimsical bassoons, brass fanfares, and joyful orchestral arrangements.',
    type: 'audio',
    category: 'Orchestral Suite',
    genres: ['Orchestral', 'Animation Score', 'Classical'],
    backdropUrl: '/covers/big_buck_bunny_cover.jpg',
    posterUrl: '/covers/big_buck_bunny_cover.jpg',
    contentUrl: '/media/audio/big_buck_bunny_orchestral.mp3',
    year: 2024,
    ageRating: 'Lossless Master',
    duration: '9m 56s Suite',
    durationSeconds: 596,
    description: 'A light-hearted orchestral suite featuring virtuoso bassoon solos, comedic timpani glissandi, and grand symphonic climaxes.',
    directorOrAuthor: 'Jan Morgenstern',
    audioFormat: '320kbps Studio Master',
    ratingScore: 9.7,
    studiosOrImprint: 'Peach Studio Sound',
    isFavorite: true,
    inWatchlist: false,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 8,
    audioData: {
      artist: 'Jan Morgenstern',
      album: 'Big Buck Bunny: Original Pastoral Suite',
      trackNumber: 1,
      totalTracks: 1,
      sampleRate: '44.1 kHz',
      bitDepth: '320kbps Master'
    }
  },
  {
    id: 'aud-06',
    title: 'Cab Calloway: St. James Infirmary Blues',
    tagline: 'Rotoscoped Harlem jazz brilliance from the legendary 1933 Snow White sessions.',
    type: 'audio',
    category: 'Vintage Jazz Master',
    genres: ['Jazz', 'Blues', 'Harlem Renaissance', 'Historic Master'],
    backdropUrl: '/covers/bb_snow_white_cover.jpg',
    posterUrl: '/covers/bb_snow_white_cover.jpg',
    contentUrl: '/media/audio/cab_calloway_st_james_infirmary.mp3',
    year: 1933,
    ageRating: 'Lossless Master',
    duration: '3m 30s Master',
    durationSeconds: 210,
    description: 'The iconic vocal performance and trumpet solo by Cab Calloway & His Cotton Club Orchestra recorded for Fleischer Studios. A landmark recording in American jazz history.',
    directorOrAuthor: 'Cab Calloway & His Cotton Club Orchestra',
    audioFormat: '320kbps Studio Master',
    ratingScore: 9.9,
    studiosOrImprint: 'Cotton Club Master Transcriptions',
    isFavorite: true,
    inWatchlist: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 2,
    audioData: {
      artist: 'Cab Calloway',
      album: 'Harlem Renaissance Studio Transcriptions (1933)',
      trackNumber: 1,
      totalTracks: 1,
      sampleRate: '44.1 kHz',
      bitDepth: '320kbps Studio Remaster',
      lyrics: `[00:05] I went down to St. James Infirmary...
[00:18] Saw my baby there...
[00:30] Stretched out on a long white table...
[00:44] So sweet, so cold, so fair...
[01:15] Let her go, let her go, God bless her...
[01:30] Wherever she may be...
[01:45] She can look this wide world over...
[02:00] She'll never find a sweet man like me!`
    }
  },
  {
    id: 'aud-07',
    title: 'Superman: Golden Age Orchestral Theme',
    tagline: 'Sammy Timberg’s soaring 1941 orchestral overture for Paramount Pictures.',
    type: 'audio',
    category: 'Golden Age Overture',
    genres: ['Orchestral', 'Golden Age', 'Fanfare'],
    backdropUrl: '/covers/superman_1941_cover.jpg',
    posterUrl: '/covers/superman_1941_cover.jpg',
    contentUrl: '/media/audio/superman_orchestral_theme.mp3',
    year: 1941,
    ageRating: 'Lossless Master',
    duration: '1m 30s Overture',
    durationSeconds: 90,
    description: 'The original theatrical opening fanfare and brass theme composed by Sammy Timberg for the groundbreaking 1941 Fleischer Superman series.',
    directorOrAuthor: 'Sammy Timberg & Paramount Studio Symphony',
    audioFormat: '320kbps Studio Master',
    ratingScore: 9.8,
    studiosOrImprint: 'Paramount Pictures Music Archive',
    isFavorite: true,
    inWatchlist: false,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 5,
    audioData: {
      artist: 'Sammy Timberg',
      album: 'Superman 1941: Theatrical Overtures',
      trackNumber: 1,
      totalTracks: 1,
      sampleRate: '44.1 kHz',
      bitDepth: '320kbps Studio Master'
    }
  },
  {
    id: 'aud-08',
    title: 'Air Review: Chasing Corporate',
    tagline: 'Warm acoustic guitars, soaring harmonies, and delicate percussion.',
    type: 'audio',
    category: 'Indie Acoustic Master',
    genres: ['Indie Folk', 'Acoustic', 'Studio Master'],
    backdropUrl: '/covers/echo_hereweare_cover.jpg',
    posterUrl: '/covers/echo_hereweare_cover.jpg',
    contentUrl: '/media/audio/air_review_chasing_corporate.mp3',
    year: 2024,
    ageRating: 'Lossless Master',
    duration: '3m 22s Studio',
    durationSeconds: 202,
    description: 'Indie folk anthem by Dallas quintet Air Review from their album Landmarks. Mastered directly from 24-bit studio multi-tracks with crystalline high-end clarity.',
    directorOrAuthor: 'Air Review',
    audioFormat: '320kbps Studio Master',
    ratingScore: 9.7,
    studiosOrImprint: 'Spune / MediaElement Master',
    isFavorite: true,
    inWatchlist: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 7,
    audioData: {
      artist: 'Air Review',
      album: 'Landmarks',
      trackNumber: 2,
      totalTracks: 10,
      sampleRate: '44.1 kHz',
      bitDepth: '320kbps High-Bitrate Master'
    }
  },
  {
    id: 'aud-09',
    title: 'Grand Piano Solo: Minimalist Prelude',
    tagline: 'Recorded live with ribbon microphones and analog tube preamps.',
    type: 'audio',
    category: 'Analogue Master',
    genres: ['Symphonic', 'Orchestral', 'Acoustic'],
    backdropUrl: 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?q=80&w=2000&auto=format&fit=crop',
    posterUrl: 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?q=80&w=900&auto=format&fit=crop',
    contentUrl: '/sample_audio.mp3',
    year: 2024,
    ageRating: 'Lossless Master',
    duration: '46s Master',
    durationSeconds: 47,
    description: 'Recorded live with ribbon microphones and analog tube preamps. Custom chamber strings and solo grand piano resonance.',
    directorOrAuthor: 'Vesper Acoustic Laboratory • Zurich',
    audioFormat: 'FLAC Lossless 96kHz/24bit',
    ratingScore: 9.8,
    studiosOrImprint: 'Vesper Acoustic Laboratory • Zurich',
    isFavorite: true,
    inWatchlist: true,
    dateAdded: Date.now() - 1000 * 60 * 60 * 24 * 10,
    audioData: {
      artist: 'Vesper Acoustic Laboratory',
      album: 'Architecture of Silence (Vol. I)',
      trackNumber: 6,
      totalTracks: 6,
      sampleRate: '96.0 kHz',
      bitDepth: '24-bit True Lossless'
    }
  }
];
'''

with open(TARGET_TS, 'w', encoding='utf-8') as f:
    f.write(content.strip() + '\n')

print(f"Successfully wrote mockCuratedLibrary.ts ({len(content)} bytes)")
