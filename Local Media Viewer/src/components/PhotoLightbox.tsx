import React, { useState, useEffect } from 'react';
import { X, ChevronLeft, ChevronRight, Info, Heart, ZoomIn, ZoomOut, Play, Pause, Maximize, Minimize, Camera } from 'lucide-react';
import { MediaItem } from '../types/media';
import { haptics } from '../utils/audioHaptics';

interface PhotoLightboxProps {
  item: MediaItem;
  galleryItems: MediaItem[];
  initialKenBurns?: boolean;
  onClose: () => void;
  onSelectPhoto: (item: MediaItem) => void;
  onToggleFavorite: (item: MediaItem) => void;
}

export const PhotoLightbox: React.FC<PhotoLightboxProps> = ({
  item,
  galleryItems,
  initialKenBurns = false,
  onClose,
  onSelectPhoto,
  onToggleFavorite,
}) => {
  const [zoomLevel, setZoomLevel] = useState(1);
  const [showExif, setShowExif] = useState(true);
  const [isKenBurnsPlaying, setIsKenBurnsPlaying] = useState(initialKenBurns);
  const [isFullscreen, setIsFullscreen] = useState(false);

  const matchedIndex = galleryItems.findIndex((g) => g.id === item.id);
  const currentIndex = matchedIndex >= 0 ? matchedIndex : 0;

  // Auto advance in Ken Burns slideshow mode
  useEffect(() => {
    if (!isKenBurnsPlaying) return;
    const timer = setInterval(() => {
      const nextIdx = (currentIndex + 1) % galleryItems.length;
      onSelectPhoto(galleryItems[nextIdx]);
    }, 7000);
    return () => clearInterval(timer);
  }, [isKenBurnsPlaying, currentIndex, galleryItems, onSelectPhoto]);

  // Keyboard navigation
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'ArrowLeft') {
        goToPrevious();
      } else if (e.key === 'ArrowRight') {
        goToNext();
      } else if (e.key === 'Escape') {
        onClose();
      } else if (e.key === 'i') {
        setShowExif(!showExif);
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [currentIndex, galleryItems, showExif]);

  const goToPrevious = () => {
    if (galleryItems.length > 1) {
      haptics.playClick();
      const prevIdx = (currentIndex - 1 + galleryItems.length) % galleryItems.length;
      setZoomLevel(1);
      onSelectPhoto(galleryItems[prevIdx]);
    }
  };

  const goToNext = () => {
    if (galleryItems.length > 1) {
      haptics.playClick();
      const nextIdx = (currentIndex + 1) % galleryItems.length;
      setZoomLevel(1);
      onSelectPhoto(galleryItems[nextIdx]);
    }
  };

  const toggleKenBurns = () => {
    haptics.playClick();
    setIsKenBurnsPlaying(!isKenBurnsPlaying);
  };

  const zoomIn = () => {
    haptics.playClick();
    setZoomLevel((prev) => Math.min(3, prev + 0.5));
  };

  const zoomOut = () => {
    haptics.playClick();
    setZoomLevel((prev) => Math.max(1, prev - 0.5));
  };

  return (
    <div className="fixed inset-0 z-50 bg-black flex flex-col justify-between overflow-hidden select-none animate-fadeIn">
      {/* Top Floating Controls */}
      <div className="relative z-40 p-6 flex items-center justify-between bg-gradient-to-b from-black/80 via-black/40 to-transparent">
        <div className="flex items-center space-x-3">
          <button
            onClick={() => {
              haptics.playClick();
              onClose();
            }}
            className="w-10 h-10 rounded-full glass-modal flex items-center justify-center text-white hover:bg-white/20 transition-all hover:scale-105"
            title="Exit Gallery (Esc)"
          >
            <X className="w-5 h-5" />
          </button>
          <div>
            <h2 className="text-sm sm:text-base font-bold text-white font-sans">{item.title}</h2>
            <p className="text-xs text-zinc-400 font-mono">
              {item.directorOrAuthor} • {item.photoData?.location || item.category}
            </p>
          </div>
        </div>

        {/* Action Controls */}
        <div className="flex items-center space-x-2.5">
          {/* Ken Burns Slideshow toggle */}
          <button
            onClick={toggleKenBurns}
            className={`flex items-center space-x-1.5 px-3 py-1.5 rounded-full glass-button text-xs font-mono transition-colors ${
              isKenBurnsPlaying ? 'border-champagne-400 text-champagne-400' : 'text-zinc-300'
            }`}
            title="Automated Ken Burns Exhibition Slideshow"
          >
            {isKenBurnsPlaying ? <Pause className="w-3.5 h-3.5" /> : <Play className="w-3.5 h-3.5 fill-current" />}
            <span className="hidden sm:inline">Slideshow</span>
          </button>

          {/* Zoom controls */}
          <div className="hidden sm:flex items-center space-x-1 glass-button rounded-full px-2 py-1 text-zinc-300">
            <button onClick={zoomOut} disabled={zoomLevel <= 1} className="p-1 hover:text-white disabled:opacity-30">
              <ZoomOut className="w-4 h-4" />
            </button>
            <span className="text-[11px] font-mono px-1">{Math.round(zoomLevel * 100)}%</span>
            <button onClick={zoomIn} disabled={zoomLevel >= 3} className="p-1 hover:text-white disabled:opacity-30">
              <ZoomIn className="w-4 h-4" />
            </button>
          </div>

          {/* EXIF Info HUD Toggle */}
          <button
            onClick={() => {
              haptics.playClick();
              setShowExif(!showExif);
            }}
            className={`p-2 rounded-full glass-button transition-colors ${
              showExif ? 'text-champagne-400 border-champagne-400/50' : 'text-zinc-300'
            }`}
            title="Toggle EXIF Metadata HUD"
          >
            <Info className="w-4 h-4" />
          </button>

          {/* Favorite */}
          <button
            onClick={() => {
              haptics.playChime();
              onToggleFavorite(item);
            }}
            className={`p-2 rounded-full glass-button transition-colors ${
              item.isFavorite ? 'text-red-500 border-red-500/50' : 'text-zinc-300'
            }`}
            title="Add to Favorites"
          >
            <Heart className={`w-4 h-4 ${item.isFavorite ? 'fill-current' : ''}`} />
          </button>
        </div>
      </div>

      {/* Main Exhibition Photo Canvas */}
      <div className="relative flex-1 flex items-center justify-center overflow-hidden p-4 sm:p-8">
        {/* Navigation arrows */}
        {galleryItems.length > 1 && (
          <>
            <button
              onClick={goToPrevious}
              className="absolute left-6 top-1/2 -translate-y-1/2 z-30 w-12 h-12 rounded-full glass-modal flex items-center justify-center text-white hover:scale-110 transition-all shadow-apple-card"
            >
              <ChevronLeft className="w-6 h-6" />
            </button>
            <button
              onClick={goToNext}
              className="absolute right-6 top-1/2 -translate-y-1/2 z-30 w-12 h-12 rounded-full glass-modal flex items-center justify-center text-white hover:scale-110 transition-all shadow-apple-card"
            >
              <ChevronRight className="w-6 h-6" />
            </button>
          </>
        )}

        {/* The Image */}
        <div
          className={`relative max-w-full max-h-full flex items-center justify-center transition-all duration-700 ease-out ${
            isKenBurnsPlaying ? 'scale-105 animate-subtle-zoom' : ''
          }`}
          style={{ transform: `scale(${zoomLevel})` }}
        >
          <img
            src={item.contentUrl || item.posterUrl}
            alt={item.title}
            className="max-h-[75vh] max-w-[90vw] object-contain rounded-lg shadow-2xl"
          />
        </div>

        {/* Apple-grade EXIF Metadata HUD Drawer */}
        {showExif && (
          <div className="absolute left-6 bottom-24 z-30 max-w-sm rounded-2xl glass-modal p-4 space-y-3 border border-white/15 shadow-apple-modal text-xs font-mono">
            <div className="flex items-center space-x-2 text-champagne-400 font-semibold border-b border-white/10 pb-2">
              <Camera className="w-4 h-4" />
              <span>CAMERA & LENS SPECS</span>
            </div>

            <div className="grid grid-cols-2 gap-2 text-zinc-300 text-[11px]">
              <div>
                <span className="text-zinc-500 block">Camera:</span>
                <span className="text-white font-medium">{item.photoData?.camera || 'Medium Format'}</span>
              </div>
              <div>
                <span className="text-zinc-500 block">Lens:</span>
                <span className="text-white">{item.photoData?.lens || 'Prime Optical'}</span>
              </div>
              <div>
                <span className="text-zinc-500 block">Aperture:</span>
                <span className="text-champagne-400">{item.photoData?.aperture || 'f/2.8'}</span>
              </div>
              <div>
                <span className="text-zinc-500 block">Shutter:</span>
                <span className="text-white">{item.photoData?.shutter || '1/250s'}</span>
              </div>
              <div>
                <span className="text-zinc-500 block">ISO:</span>
                <span className="text-white">{item.photoData?.iso || '100'}</span>
              </div>
              <div>
                <span className="text-zinc-500 block">Color Space:</span>
                <span className="text-white">{item.photoData?.colorSpace || 'DCI-P3 Wide'}</span>
              </div>
            </div>

            {item.photoData?.location && (
              <p className="text-[10px] text-zinc-400 pt-1 border-t border-white/10">
                📍 {item.photoData.location}
              </p>
            )}
          </div>
        )}
      </div>

      {/* Bottom Filmstrip Drawer */}
      <div className="relative z-30 p-4 bg-gradient-to-t from-black via-black/80 to-transparent">
        <div className="max-w-4xl mx-auto flex items-center justify-center space-x-2 sm:space-x-3 overflow-x-auto no-scrollbar py-1">
          {galleryItems.map((g) => (
            <button
              key={g.id}
              onClick={() => {
                haptics.playClick();
                setZoomLevel(1);
                onSelectPhoto(g);
              }}
              className={`relative flex-shrink-0 w-14 sm:w-18 aspect-square rounded-lg overflow-hidden border-2 transition-all ${
                g.id === item.id
                  ? 'border-champagne-400 scale-110 shadow-md'
                  : 'border-white/20 opacity-60 hover:opacity-100'
              }`}
            >
              <img src={g.posterUrl} alt={g.title} className="w-full h-full object-cover" />
            </button>
          ))}
        </div>
      </div>
    </div>
  );
};
