export type MediaType = 'movie' | 'series' | 'book' | 'photo' | 'audio';

export type Resolution = '4K Ultra HD' | '1080p Full HD' | '720p HD' | 'Lossless Master' | 'Retina Pro';

export type AudioFormat = 
  | 'Dolby Atmos' 
  | 'Dolby Digital Plus' 
  | 'Dolby Digital 5.1'
  | 'Surround 5.1'
  | 'Spatial Audio' 
  | 'FLAC Lossless 96kHz/24bit' 
  | 'Stereo Master'
  | '320kbps Studio Master'
  | '320kbps High-Bitrate Master';

export type HDRFormat = 'Dolby Vision' | 'HDR10+' | 'HDR10' | 'SDR' | 'SDR BT.709';

export type AspectRatio = '2.39:1 CinemaScope' | '1.90:1 IMAX' | '16:9 Widescreen' | '4:3 Academy' | '16:9 & CinemaScope';

export interface Chapter {
  title: string;
  time: number; // in seconds
}

export interface SubtitleTrack {
  id: string;
  label: string;
  language: string;
  url?: string;
}

export interface Episode {
  id: string;
  seasonNumber: number;
  episodeNumber: number;
  title: string;
  duration: string;
  durationSeconds: number;
  synopsis: string;
  thumbnailUrl: string;
  videoUrl: string;
}

export interface BookChapter {
  id: string;
  title: string;
  content: string; // Markdown or plain text paragraphs
}

export interface MediaItem {
  id: string;
  title: string;
  tagline?: string;
  type: MediaType;
  category: string; // e.g. "Sci-Fi", "Philosophy", "Architecture", "Soundtrack", "Documentary"
  genres: string[];
  backdropUrl: string;
  posterUrl: string;
  previewVideoUrl?: string; // Short teaser or trailer loop
  contentUrl?: string; // Direct file or stream URL
  year: number;
  ageRating: string; // "PG-13", "R", "TV-MA", "All Ages", "Classic"
  duration: string; // "2h 14m" or "412 pages" or "32 tracks"
  durationSeconds?: number;
  description: string;
  directorOrAuthor: string;
  castOrArtists?: string[];
  resolution?: Resolution;
  audioFormat?: AudioFormat;
  hdrFormat?: HDRFormat;
  aspectRatio?: AspectRatio;
  ratingScore: number; // e.g. 9.4
  studiosOrImprint?: string; // e.g. "Paramount Pictures", "Penguin Classics", "Leica Gallery"
  
  // Specific media payloads
  chapters?: Chapter[];
  subtitles?: SubtitleTrack[];
  episodes?: Episode[];
  
  bookData?: {
    author: string;
    totalPages: number;
    currentChapter: number;
    publishedYear: number;
    chapters: BookChapter[];
  };
  
  photoData?: {
    camera: string;
    lens: string;
    aperture: string;
    shutter: string;
    iso: number;
    focalLength: string;
    location: string;
    dimensions: string;
    colorSpace: string;
  };
  
  audioData?: {
    artist: string;
    album: string;
    trackNumber: number;
    totalTracks: number;
    sampleRate: string;
    bitDepth: string;
    lyrics?: string;
    waveformPeaks?: number[];
  };

  // Local storage & playback status
  isLocal?: boolean;
  localPath?: string;
  fileSizeFormatted?: string;
  fileSizeBytes?: number;
  mimeType?: string;
  dateAdded: number;
  progress?: number; // 0.0 to 1.0
  playbackPositionSeconds?: number;
  isFavorite?: boolean;
  inWatchlist?: boolean;
}

export type HubCategory = 'cinema' | 'television' | 'library' | 'exhibition' | 'acoustics';

export interface HubDefinition {
  id: HubCategory;
  title: string;
  subtitle: string;
  description: string;
  brandLogoText: string;
  ambientColor: string;
  accentBorder: string;
  videoPreviewUrl: string;
  mediaTypeFilter: MediaType;
}

export interface UserProfile {
  id: string;
  name: string;
  avatarBg: string;
  role: string;
}
