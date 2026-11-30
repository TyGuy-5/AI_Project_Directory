import React, { useState, useEffect, useRef } from 'react';
import { 
  Camera, 
  Play, 
  Folder, 
  ChevronLeft, 
  Grid3X3, 
  LayoutGrid, 
  Sparkles, 
  Compass, 
  Maximize2, 
  ArrowRight,
  Layers,
  MapPin,
  Calendar,
  Sliders
} from 'lucide-react';
import { MediaItem } from '../types/media';
import { haptics } from '../utils/audioHaptics';

export interface PhotoAlbum {
  id: string;
  title: string;
  category: string;
  path: string;
  camera: string;
  lens: string;
  location: string;
  year: number;
  photoCount: number;
  sampleFile: string;
  sampleUrl: string;
}

interface ExhibitionViewProps {
  onOpenLightbox: (photo: MediaItem, gallery: MediaItem[], autoPlay?: boolean) => void;
  onSelectAlbumItem?: (item: MediaItem) => void;
}

const CATEGORIES = [
  'All Collections',
  'International Travels',
  'Wilderness & Alpine',
  'Coast & Water',
  'Portraiture & Studio',
  'Heritage & Wilderness',
  'Pacific Northwest'
];

export const ExhibitionView: React.FC<ExhibitionViewProps> = ({
  onOpenLightbox,
  onSelectAlbumItem,
}) => {
  const [albums, setAlbums] = useState<PhotoAlbum[]>([]);
  const [selectedCategory, setSelectedCategory] = useState<string>('All Collections');
  const [selectedAlbum, setSelectedAlbum] = useState<PhotoAlbum | null>(null);
  const [albumPhotos, setAlbumPhotos] = useState<MediaItem[]>([]);
  const [isLoadingAlbums, setIsLoadingAlbums] = useState(true);
  const [isLoadingPhotos, setIsLoadingPhotos] = useState(false);
  const [totalPhotosInAlbum, setTotalPhotosInAlbum] = useState(0);
  const [photoOffset, setPhotoOffset] = useState(0);
  const [hasMorePhotos, setHasMorePhotos] = useState(false);
  const [gridDensity, setGridDensity] = useState<'comfortable' | 'compact'>('comfortable');

  // Fetch albums catalog on mount
  useEffect(() => {
    let isMounted = true;
    setIsLoadingAlbums(true);
    fetch('/api/fs/photo-albums')
      .then((res) => res.json())
      .then((data: PhotoAlbum[]) => {
        if (!isMounted) return;
        if (Array.isArray(data) && data.length > 0) {
          setAlbums(data);
        }
      })
      .catch((err) => {
        console.error('Failed to load photo albums:', err);
      })
      .finally(() => {
        if (isMounted) setIsLoadingAlbums(false);
      });

    return () => {
      isMounted = false;
    };
  }, []);

  // Fetch photos whenever an album is selected
  useEffect(() => {
    if (!selectedAlbum) {
      setAlbumPhotos([]);
      setPhotoOffset(0);
      setTotalPhotosInAlbum(0);
      setHasMorePhotos(false);
      return;
    }

    let isMounted = true;
    setIsLoadingPhotos(true);
    const limit = 48;

    fetch(`/api/fs/album-photos?path=${encodeURIComponent(selectedAlbum.path)}&offset=0&limit=${limit}`)
      .then((res) => res.json())
      .then((res) => {
        if (!isMounted) return;
        if (res.photos) {
          setAlbumPhotos(res.photos);
          setTotalPhotosInAlbum(res.total || res.photos.length);
          setPhotoOffset(res.photos.length);
          setHasMorePhotos(res.hasMore || false);
        }
      })
      .catch((err) => {
        console.error('Failed to load album photos:', err);
      })
      .finally(() => {
        if (isMounted) setIsLoadingPhotos(false);
      });

    return () => {
      isMounted = false;
    };
  }, [selectedAlbum]);

  // Load more photos in active album
  const loadMorePhotos = (loadAll = false) => {
    if (!selectedAlbum || isLoadingPhotos) return;
    haptics.playClick();
    setIsLoadingPhotos(true);
    const limit = loadAll ? 2000 : 48;

    fetch(
      `/api/fs/album-photos?path=${encodeURIComponent(selectedAlbum.path)}&offset=${photoOffset}&limit=${limit}`
    )
      .then((res) => res.json())
      .then((res) => {
        if (res.photos && res.photos.length > 0) {
          setAlbumPhotos((prev) => [...prev, ...res.photos]);
          setPhotoOffset((prev) => prev + res.photos.length);
          setHasMorePhotos(res.hasMore || false);
        } else {
          setHasMorePhotos(false);
        }
      })
      .catch((err) => console.error('Failed to load more photos:', err))
      .finally(() => setIsLoadingPhotos(false));
  };

  // Reveal folder in macOS Finder
  const handleRevealFinder = (e: React.MouseEvent, folderPath: string) => {
    e.stopPropagation();
    haptics.playClick();
    fetch(`/api/fs/reveal?path=${encodeURIComponent(folderPath)}`).catch(console.error);
  };

  // Filter albums by category
  const filteredAlbums = albums.filter((alb) => {
    if (selectedCategory === 'All Collections') return true;
    return alb.category.toLowerCase().includes(selectedCategory.toLowerCase());
  });

  // Calculate total photo count across all albums
  const grandTotalPhotos = albums.reduce((acc, curr) => acc + (curr.photoCount || 0), 0);

  // Spotlight album for hero banner (e.g. Europe 2024 or first album)
  const spotlightAlbum = albums.find((a) => a.id === 'lacie-alb-europe') || albums[0];

  return (
    <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 pt-6 pb-24 space-y-10 animate-fadeIn">
      {/* 1. Header & Drive Info */}
      <div className="flex flex-col md:flex-row md:items-end justify-between border-b border-white/10 pb-6 gap-4">
        <div>
          <div className="flex items-center space-x-2 text-xs font-mono uppercase tracking-widest text-champagne-400 mb-1.5">
            <Camera className="w-4 h-4" />
            <span>Photo Albums</span>
            <span className="text-zinc-600">•</span>
            <span className="text-zinc-400">LaCie 4TB</span>
          </div>
          <h1 className="text-3xl sm:text-4xl font-extrabold text-white tracking-tight font-sans">
            Photos
          </h1>
          <p className="text-sm text-zinc-400 mt-1 max-w-2xl font-mono">
            {grandTotalPhotos.toLocaleString()} high-resolution photos across {albums.length} albums on LaCie.
          </p>
        </div>

        {/* Global Controls / Breadcrumbs */}
        {selectedAlbum ? (
          <button
            onClick={() => {
              haptics.playClick();
              setSelectedAlbum(null);
            }}
            className="flex items-center space-x-2 px-4 py-2 rounded-xl glass-button text-xs font-mono text-zinc-200 hover:text-white transition-all shadow-apple-card hover:scale-[1.02] self-start md:self-end"
          >
            <ChevronLeft className="w-4 h-4" />
            <span>Back to All Albums</span>
          </button>
        ) : (
          <div className="flex items-center space-x-3 text-xs font-mono text-zinc-400 bg-obsidian-900/60 border border-white/10 rounded-2xl px-4 py-2.5 backdrop-blur-md">
            <div className="w-2 h-2 rounded-full bg-emerald-400 animate-pulse" />
            <span>Connected: /Volumes/LaCie</span>
          </div>
        )}
      </div>

      {/* 2. Main Viewport: Album Detail vs Collection Directory */}
      {!selectedAlbum ? (
        <>
          {/* Hero Spotlight Collection Banner */}
          {spotlightAlbum && (
            <div className="relative rounded-3xl overflow-hidden border border-white/15 bg-obsidian-900 shadow-2xl group">
              <div className="absolute inset-0">
                <img
                  src={spotlightAlbum.sampleUrl}
                  alt={spotlightAlbum.title}
                  className="w-full h-full object-cover opacity-40 group-hover:scale-105 transition-transform duration-1000 ease-out"
                />
                <div className="absolute inset-0 bg-gradient-to-t from-obsidian-950 via-obsidian-950/70 to-transparent" />
                <div className="absolute inset-0 bg-gradient-to-r from-obsidian-950/90 via-obsidian-950/50 to-transparent" />
              </div>

              <div className="relative z-10 p-6 sm:p-10 md:p-12 flex flex-col justify-end min-h-[380px] max-w-3xl space-y-4">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="px-3 py-1 rounded-full text-[11px] font-mono uppercase tracking-wider bg-champagne-500/20 text-champagne-300 border border-champagne-500/30 backdrop-blur-md">
                    Featured Album
                  </span>
                  <span className="px-3 py-1 rounded-full text-[11px] font-mono text-zinc-300 bg-black/40 border border-white/10 backdrop-blur-md">
                    {spotlightAlbum.photoCount.toLocaleString()} Photos
                  </span>
                  <span className="px-3 py-1 rounded-full text-[11px] font-mono text-zinc-300 bg-black/40 border border-white/10 backdrop-blur-md">
                    {spotlightAlbum.camera}
                  </span>
                </div>

                <h2 className="text-2xl sm:text-3xl md:text-4xl font-bold text-white font-sans leading-tight">
                  {spotlightAlbum.title}
                </h2>

                <p className="text-xs sm:text-sm text-zinc-300 font-mono leading-relaxed line-clamp-2">
                  Photo collection taken on {spotlightAlbum.camera} with {spotlightAlbum.lens} in {spotlightAlbum.location}.
                </p>

                <div className="flex flex-wrap items-center gap-3 pt-2">
                  <button
                    onClick={() => {
                      haptics.playClick();
                      setSelectedAlbum(spotlightAlbum);
                    }}
                    className="flex items-center space-x-2 px-5 py-2.5 rounded-full bg-white text-black font-semibold text-xs sm:text-sm font-sans hover:bg-zinc-200 transition-all hover:scale-105 shadow-apple-card"
                  >
                    <span>Browse {spotlightAlbum.photoCount.toLocaleString()} Photos</span>
                    <ArrowRight className="w-4 h-4" />
                  </button>

                  <button
                    onClick={() => {
                      haptics.playClick();
                      fetch(`/api/fs/album-photos?path=${encodeURIComponent(spotlightAlbum.path)}&offset=0&limit=48`)
                        .then((res) => res.json())
                        .then((res) => {
                          if (res.photos && res.photos.length > 0) {
                            onOpenLightbox(res.photos[0], res.photos, true);
                          }
                        });
                    }}
                    className="flex items-center space-x-2 px-5 py-2.5 rounded-full glass-modal border border-white/20 text-white font-medium text-xs sm:text-sm font-sans hover:bg-white/10 transition-all hover:scale-105"
                  >
                    <Play className="w-4 h-4 fill-current text-champagne-400" />
                    <span>Start Slideshow</span>
                  </button>

                  <button
                    onClick={(e) => handleRevealFinder(e, spotlightAlbum.path)}
                    className="p-2.5 rounded-full glass-modal border border-white/20 text-zinc-300 hover:text-white transition-all hover:scale-105"
                    title="Reveal in macOS Finder"
                  >
                    <Folder className="w-4 h-4" />
                  </button>
                </div>
              </div>
            </div>
          )}

          {/* Category Filter Pills */}
          <div className="flex items-center space-x-2 overflow-x-auto no-scrollbar py-2 border-b border-white/10">
            {CATEGORIES.map((cat) => {
              const isSelected = selectedCategory === cat;
              return (
                <button
                  key={cat}
                  onClick={() => {
                    haptics.playClick();
                    setSelectedCategory(cat);
                  }}
                  className={`flex-shrink-0 px-4 py-2 rounded-full text-xs font-mono transition-all ${
                    isSelected
                      ? 'bg-champagne-400 text-black font-semibold shadow-apple-card scale-[1.02]'
                      : 'glass-button text-zinc-400 hover:text-white'
                  }`}
                >
                  {cat}
                </button>
              );
            })}
          </div>

          {/* Collections Grid */}
          <div className="space-y-4">
            <div className="flex items-center justify-between text-xs font-mono text-zinc-400">
              <span>Showing {filteredAlbums.length} Curated Photographic Collections</span>
              <span>Sorted by Capture Volume</span>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-6">
              {filteredAlbums.map((album) => (
                <div
                  key={album.id}
                  onClick={() => {
                    haptics.playClick();
                    setSelectedAlbum(album);
                  }}
                  className="group relative rounded-2xl overflow-hidden glass-panel border border-white/10 hover:border-champagne-400/50 transition-all duration-300 cursor-pointer shadow-apple-card hover:shadow-2xl flex flex-col"
                >
                  {/* Card Image Cover with 16:10 Aspect */}
                  <div className="relative aspect-[16/10] overflow-hidden bg-obsidian-900">
                    <img
                      src={album.sampleUrl}
                      alt={album.title}
                      loading="lazy"
                      className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-700 ease-out"
                    />
                    <div className="absolute inset-0 bg-gradient-to-t from-obsidian-950 via-transparent to-black/30" />

                    {/* Top Badges */}
                    <div className="absolute top-3 left-3 right-3 flex items-center justify-between">
                      <span className="px-2.5 py-1 rounded-full text-[10px] font-mono bg-black/60 backdrop-blur-md text-champagne-300 border border-champagne-500/20">
                        {album.photoCount.toLocaleString()} RAW/JPG
                      </span>
                      <span className="px-2.5 py-1 rounded-full text-[10px] font-mono bg-black/60 backdrop-blur-md text-zinc-300 border border-white/10">
                        {album.year}
                      </span>
                    </div>

                    {/* Quick Action Overlay on Hover */}
                    <div className="absolute inset-0 bg-black/50 opacity-0 group-hover:opacity-100 transition-opacity duration-300 flex items-center justify-center space-x-3">
                      <button
                        onClick={(e) => {
                          e.stopPropagation();
                          haptics.playClick();
                          fetch(`/api/fs/album-photos?path=${encodeURIComponent(album.path)}&offset=0&limit=48`)
                            .then((res) => res.json())
                            .then((res) => {
                              if (res.photos && res.photos.length > 0) {
                                onOpenLightbox(res.photos[0], res.photos, true);
                              }
                            });
                        }}
                        className="w-12 h-12 rounded-full glass-modal border border-white/30 flex items-center justify-center text-white hover:scale-110 transition-transform shadow-lg"
                        title="Start Slideshow"
                      >
                        <Play className="w-5 h-5 fill-current text-champagne-400" />
                      </button>
                      <button
                        onClick={(e) => handleRevealFinder(e, album.path)}
                        className="w-12 h-12 rounded-full glass-modal border border-white/30 flex items-center justify-center text-white hover:scale-110 transition-transform shadow-lg"
                        title="Reveal in Finder"
                      >
                        <Folder className="w-5 h-5 text-zinc-200" />
                      </button>
                    </div>
                  </div>

                  {/* Metadata Content */}
                  <div className="p-4 sm:p-5 flex-1 flex flex-col justify-between space-y-3 bg-obsidian-950/80">
                    <div>
                      <div className="flex items-center space-x-1.5 text-[11px] font-mono text-zinc-400 mb-1">
                        <MapPin className="w-3 h-3 text-champagne-400 flex-shrink-0" />
                        <span className="truncate">{album.location}</span>
                      </div>
                      <h3 className="text-base font-bold text-white font-sans group-hover:text-champagne-300 transition-colors line-clamp-1">
                        {album.title}
                      </h3>
                    </div>

                    <div className="pt-2 border-t border-white/10 flex items-center justify-between text-[11px] font-mono text-zinc-400">
                      <span className="truncate">{album.camera}</span>
                      <span className="text-champagne-400 flex-shrink-0 font-medium">View Album →</span>
                    </div>
                  </div>
                </div>
              ))}
            </div>
          </div>
        </>
      ) : (
        /* 3. Interactive Album Detail View with Full Photo Grid */
        <div className="space-y-8 animate-fadeIn">
          {/* Active Album Hero Card */}
          <div className="relative rounded-3xl overflow-hidden border border-white/15 bg-obsidian-900 shadow-2xl p-6 sm:p-8 md:p-10">
            <div className="absolute inset-0">
              <img
                src={selectedAlbum.sampleUrl}
                alt={selectedAlbum.title}
                className="w-full h-full object-cover opacity-25"
              />
              <div className="absolute inset-0 bg-gradient-to-t from-obsidian-950 via-obsidian-950/80 to-transparent" />
            </div>

            <div className="relative z-10 flex flex-col md:flex-row md:items-end justify-between gap-6">
              <div className="space-y-3 max-w-3xl">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="px-3 py-1 rounded-full text-[11px] font-mono uppercase tracking-wider bg-champagne-500/20 text-champagne-300 border border-champagne-500/30">
                    {selectedAlbum.category}
                  </span>
                  <span className="px-3 py-1 rounded-full text-[11px] font-mono text-zinc-300 bg-black/40 border border-white/10">
                    {totalPhotosInAlbum.toLocaleString()} Photos
                  </span>
                  <span className="px-3 py-1 rounded-full text-[11px] font-mono text-zinc-300 bg-black/40 border border-white/10">
                    {selectedAlbum.year}
                  </span>
                </div>

                <h2 className="text-2xl sm:text-3xl md:text-4xl font-extrabold text-white font-sans tracking-tight">
                  {selectedAlbum.title}
                </h2>

                <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 pt-2 text-xs font-mono text-zinc-300">
                  <div className="p-2.5 rounded-xl bg-black/40 border border-white/10">
                    <span className="block text-[10px] text-zinc-500 uppercase">Camera</span>
                    <span className="text-white font-medium truncate block">{selectedAlbum.camera}</span>
                  </div>
                  <div className="p-2.5 rounded-xl bg-black/40 border border-white/10">
                    <span className="block text-[10px] text-zinc-500 uppercase">Optics</span>
                    <span className="text-white font-medium truncate block">{selectedAlbum.lens}</span>
                  </div>
                  <div className="p-2.5 rounded-xl bg-black/40 border border-white/10">
                    <span className="block text-[10px] text-zinc-500 uppercase">Location</span>
                    <span className="text-white font-medium truncate block">{selectedAlbum.location}</span>
                  </div>
                  <div className="p-2.5 rounded-xl bg-black/40 border border-white/10">
                    <span className="block text-[10px] text-zinc-500 uppercase">Directory</span>
                    <span className="text-champagne-400 font-medium truncate block">/Volumes/LaCie</span>
                  </div>
                </div>
              </div>

              {/* Action Toolbar */}
              <div className="flex flex-wrap items-center gap-3">
                <button
                  onClick={() => {
                    if (albumPhotos.length > 0) {
                      haptics.playClick();
                      onOpenLightbox(albumPhotos[0], albumPhotos, true);
                    }
                  }}
                  disabled={albumPhotos.length === 0}
                  className="flex items-center space-x-2 px-5 py-2.5 rounded-full bg-champagne-400 text-black font-semibold text-xs sm:text-sm font-sans hover:bg-champagne-300 transition-all hover:scale-105 shadow-apple-card disabled:opacity-50"
                >
                  <Play className="w-4 h-4 fill-current" />
                  <span>Start Slideshow</span>
                </button>

                <button
                  onClick={(e) => handleRevealFinder(e, selectedAlbum.path)}
                  className="flex items-center space-x-2 px-4 py-2.5 rounded-full glass-modal border border-white/20 text-zinc-200 hover:text-white text-xs font-mono transition-all hover:scale-105"
                >
                  <Folder className="w-4 h-4" />
                  <span className="hidden sm:inline">Reveal in Finder</span>
                </button>

                {/* Grid Density Toggle */}
                <div className="flex items-center space-x-1 glass-button rounded-full p-1 border border-white/15">
                  <button
                    onClick={() => {
                      haptics.playClick();
                      setGridDensity('comfortable');
                    }}
                    className={`p-1.5 rounded-full transition-colors ${
                      gridDensity === 'comfortable' ? 'bg-white/20 text-white' : 'text-zinc-400 hover:text-white'
                    }`}
                    title="Comfortable Grid"
                  >
                    <LayoutGrid className="w-4 h-4" />
                  </button>
                  <button
                    onClick={() => {
                      haptics.playClick();
                      setGridDensity('compact');
                    }}
                    className={`p-1.5 rounded-full transition-colors ${
                      gridDensity === 'compact' ? 'bg-white/20 text-white' : 'text-zinc-400 hover:text-white'
                    }`}
                    title="Compact High-Density Grid"
                  >
                    <Grid3X3 className="w-4 h-4" />
                  </button>
                </div>
              </div>
            </div>
          </div>

          {/* Interactive Photo Grid */}
          <div className="space-y-6">
            <div className="flex items-center justify-between text-xs font-mono text-zinc-400 border-b border-white/10 pb-3">
              <span>
                Displaying {albumPhotos.length} of {totalPhotosInAlbum.toLocaleString()} Photos
              </span>
              <span>Click any photo to view full screen</span>
            </div>

            <div
              className={`grid gap-3 sm:gap-4 ${
                gridDensity === 'comfortable'
                  ? 'grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-4'
                  : 'grid-cols-3 sm:grid-cols-4 md:grid-cols-6 lg:grid-cols-6'
              }`}
            >
              {albumPhotos.map((photo, index) => (
                <div
                  key={photo.id}
                  onClick={() => {
                    haptics.playClick();
                    onOpenLightbox(photo, albumPhotos, false);
                  }}
                  className="group relative aspect-square rounded-xl overflow-hidden bg-obsidian-900 border border-white/10 hover:border-champagne-400/60 transition-all duration-300 cursor-pointer shadow-apple-card hover:shadow-xl hover:scale-[1.02]"
                >
                  <img
                    src={photo.posterUrl || photo.contentUrl}
                    alt={photo.title}
                    loading="lazy"
                    className="w-full h-full object-cover transition-transform duration-500 ease-out group-hover:scale-105"
                  />
                  
                  {/* Subtle index badge */}
                  <div className="absolute top-2 left-2 px-1.5 py-0.5 rounded text-[10px] font-mono bg-black/60 backdrop-blur-md text-zinc-300 opacity-60 group-hover:opacity-100 transition-opacity">
                    #{index + 1}
                  </div>

                  {/* Hover Overlay */}
                  <div className="absolute inset-0 bg-gradient-to-t from-black/80 via-black/20 to-transparent opacity-0 group-hover:opacity-100 transition-opacity duration-200 flex flex-col justify-end p-2.5">
                    <p className="text-xs font-bold text-white font-sans truncate">{photo.title}</p>
                    <div className="flex items-center justify-between text-[10px] font-mono text-zinc-300 mt-0.5">
                      <span>{photo.duration}</span>
                      <Maximize2 className="w-3.5 h-3.5 text-champagne-400" />
                    </div>
                  </div>
                </div>
              ))}
            </div>

            {/* Pagination / Load More Bar */}
            {hasMorePhotos && (
              <div className="pt-8 pb-4 flex flex-col items-center justify-center space-y-4">
                <div className="w-full max-w-md bg-white/10 rounded-full h-1 overflow-hidden">
                  <div
                    className="bg-champagne-400 h-full transition-all duration-500"
                    style={{
                      width: `${Math.min(100, Math.round((albumPhotos.length / totalPhotosInAlbum) * 100))}%`,
                    }}
                  />
                </div>
                <p className="text-xs font-mono text-zinc-400">
                  Loaded {albumPhotos.length} of {totalPhotosInAlbum.toLocaleString()} photos (
                  {Math.round((albumPhotos.length / totalPhotosInAlbum) * 100)}%)
                </p>

                <div className="flex items-center space-x-3">
                  <button
                    onClick={() => loadMorePhotos(false)}
                    disabled={isLoadingPhotos}
                    className="px-6 py-2.5 rounded-full glass-modal border border-white/20 text-white font-medium text-xs font-mono hover:bg-white/15 transition-all hover:scale-105 disabled:opacity-50 shadow-apple-card"
                  >
                    {isLoadingPhotos ? 'Loading Photos...' : 'Load Next 48 Photos'}
                  </button>

                  <button
                    onClick={() => loadMorePhotos(true)}
                    disabled={isLoadingPhotos}
                    className="px-6 py-2.5 rounded-full bg-white text-black font-semibold text-xs font-mono hover:bg-zinc-200 transition-all hover:scale-105 disabled:opacity-50 shadow-apple-card"
                  >
                    Load Entire Album ({totalPhotosInAlbum.toLocaleString()})
                  </button>
                </div>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
};
