import React, { useState, useEffect, useRef } from 'react';
import { Play, Plus, Check, Info, Volume2, VolumeX, Sparkles } from 'lucide-react';
import { MediaItem } from '../types/media';
import { haptics } from '../utils/audioHaptics';

interface HeroBillboardProps {
  items: MediaItem[];
  onPlay: (item: MediaItem) => void;
  onSelect: (item: MediaItem) => void;
  onToggleWatchlist: (item: MediaItem) => void;
  isPlayerActive?: boolean;
}

export const HeroBillboard: React.FC<HeroBillboardProps> = ({
  items,
  onPlay,
  onSelect,
  onToggleWatchlist,
  isPlayerActive = false,
}) => {
  const [currentIndex, setCurrentIndex] = useState(0);
  const [isPlayingPreview, setIsPlayingPreview] = useState(false);
  const [isPreviewMuted, setIsPreviewMuted] = useState(true);
  const videoRef = useRef<HTMLVideoElement | null>(null);

  const activeItem = items[currentIndex] || items[0];

  // Pause preview immediately if full-screen player or reader is active or tab is hidden
  useEffect(() => {
    const handleVisibility = () => {
      if (document.hidden) {
        setIsPlayingPreview(false);
        if (videoRef.current) {
          videoRef.current.pause();
        }
      }
    };

    if (isPlayerActive) {
      setIsPlayingPreview(false);
      if (videoRef.current) {
        videoRef.current.pause();
      }
    }

    document.addEventListener('visibilitychange', handleVisibility);
    return () => document.removeEventListener('visibilitychange', handleVisibility);
  }, [isPlayerActive]);

  // Auto advance slides every 15 seconds (only when page is visible and player inactive)
  useEffect(() => {
    if (!items.length || isPlayerActive) return;
    const interval = setInterval(() => {
      if (document.hidden) return;
      setCurrentIndex((prev) => (prev + 1) % items.length);
      setIsPlayingPreview(false);
    }, 15000);
    return () => clearInterval(interval);
  }, [items.length, isPlayerActive]);

  // Handle trailer preview autoplay after slide lands (only if tab is visible)
  useEffect(() => {
    if (isPlayerActive || !activeItem?.previewVideoUrl || document.hidden) {
      setIsPlayingPreview(false);
      return;
    }
    const timer = setTimeout(() => {
      if (!isPlayerActive && !document.hidden) {
        setIsPlayingPreview(true);
      }
    }, 3000);
    return () => clearTimeout(timer);
  }, [currentIndex, activeItem, isPlayerActive]);

  if (!activeItem) return null;

  return (
    <div className="relative w-full h-[70vh] min-h-[480px] max-h-[720px] overflow-hidden select-none">
      {/* Background Media (Video trailer preview or high-res backdrop) */}
      <div className="absolute inset-0">
        {!isPlayerActive && isPlayingPreview && activeItem.previewVideoUrl ? (
          <video
            ref={videoRef}
            src={activeItem.previewVideoUrl}
            autoPlay
            loop
            muted={isPreviewMuted}
            playsInline
            preload="metadata"
            onError={() => setIsPlayingPreview(false)}
            className="w-full h-full object-cover transition-opacity duration-1000 opacity-90 scale-105"
          />
        ) : (
          <img
            src={activeItem.backdropUrl}
            alt={activeItem.title}
            className="w-full h-full object-cover object-center transform transition-transform duration-700 ease-out opacity-85"
          />
        )}

        {/* Cinematic Vignette & Bottom Blending Gradients */}
        <div className="absolute inset-0 bg-gradient-to-t from-obsidian-950 via-obsidian-950/40 to-transparent" />
        <div className="absolute inset-0 bg-gradient-to-r from-obsidian-950 via-obsidian-950/70 to-transparent w-full md:w-3/4" />
        <div className="absolute inset-x-0 bottom-0 h-40 bg-gradient-to-t from-obsidian-950 to-transparent" />
      </div>

      {/* Hero Content (Disney+ / Apple TV style layout) */}
      <div className="relative max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 h-full flex flex-col justify-end pb-16 z-20">
        <div className="max-w-2xl space-y-4">
          {/* Studio / Category Pill */}
          <div className="flex items-center space-x-2.5">
            <span className="px-2.5 py-0.5 rounded-full bg-champagne-500/15 border border-champagne-500/30 text-champagne-400 font-mono text-[10px] uppercase tracking-wider font-semibold">
              {activeItem.studiosOrImprint || activeItem.category}
            </span>
            {activeItem.isLocal && (
              <span className="px-2 py-0.5 rounded-full bg-blue-500/20 border border-blue-400/30 text-blue-300 font-mono text-[10px] tracking-wide">
                Local Drive
              </span>
            )}
            <span className="text-zinc-400 text-xs font-mono">{activeItem.year}</span>
          </div>

          {/* Main Title */}
          <h1 className="text-3xl sm:text-4xl md:text-5xl font-bold tracking-tight text-white font-sans drop-shadow-lg leading-tight">
            {activeItem.title}
          </h1>

          {/* Tagline / Subtitle */}
          {activeItem.tagline && (
            <p className="text-sm sm:text-base text-zinc-300 font-serif italic drop-shadow line-clamp-1">
              "{activeItem.tagline}"
            </p>
          )}

          {/* Technical Badges Row */}
          <div className="flex flex-wrap items-center gap-2 pt-1">
            <span className="px-2 py-0.5 rounded bg-white/10 border border-white/20 text-[11px] font-semibold text-white tracking-wide">
              {activeItem.ageRating}
            </span>
            {activeItem.resolution && (
              <span className="px-2 py-0.5 rounded bg-white/10 border border-white/20 text-[11px] font-semibold text-white tracking-wide">
                {activeItem.resolution}
              </span>
            )}
            {activeItem.audioFormat && (
              <span className="px-2 py-0.5 rounded bg-white/10 border border-white/20 text-[11px] font-semibold text-champagne-400 tracking-wide">
                {activeItem.audioFormat}
              </span>
            )}
            {activeItem.hdrFormat && (
              <span className="px-2 py-0.5 rounded bg-white/10 border border-white/20 text-[11px] font-semibold text-white tracking-wide">
                {activeItem.hdrFormat}
              </span>
            )}
            <span className="text-xs text-zinc-400 font-medium ml-1">
              {activeItem.duration}
            </span>
          </div>

          {/* Synopsis */}
          <p className="text-xs sm:text-sm text-zinc-300 line-clamp-2 md:line-clamp-3 leading-relaxed max-w-xl drop-shadow">
            {activeItem.description}
          </p>

          {/* Primary Action Buttons */}
          <div className="flex items-center space-x-3 pt-2">
            <button
              onClick={() => {
                haptics.playCinemaLaunch();
                onPlay(activeItem);
              }}
              className="flex items-center space-x-2.5 px-6 py-2.5 rounded-full bg-white text-obsidian-950 hover:bg-zinc-200 font-semibold text-sm shadow-apple-focus transition-all duration-200 transform hover:scale-105 active:scale-95"
            >
              <Play className="w-4 h-4 fill-current" />
              <span>{activeItem.type === 'book' ? 'Read' : activeItem.type === 'photo' ? 'View Gallery' : 'Play'}</span>
            </button>

            <button
              onClick={() => {
                haptics.playChime();
                onToggleWatchlist(activeItem);
              }}
              className="flex items-center space-x-2 px-4 py-2.5 rounded-full glass-button text-white text-sm font-medium"
            >
              {activeItem.inWatchlist ? (
                <>
                  <Check className="w-4 h-4 text-champagne-400" />
                  <span>In Watchlist</span>
                </>
              ) : (
                <>
                  <Plus className="w-4 h-4" />
                  <span>Watchlist</span>
                </>
              )}
            </button>

            <button
              onClick={() => {
                haptics.playClick();
                onSelect(activeItem);
              }}
              className="p-2.5 rounded-full glass-button text-white hover:text-white"
              title="View Title Details & Specs"
            >
              <Info className="w-4 h-4" />
            </button>

            {/* Trailer preview audio toggle */}
            {isPlayingPreview && activeItem.previewVideoUrl && (
              <button
                onClick={() => {
                  haptics.playClick();
                  setIsPreviewMuted(!isPreviewMuted);
                }}
                className="p-2.5 rounded-full glass-button text-zinc-300 hover:text-white"
                title={isPreviewMuted ? 'Unmute Trailer Audio' : 'Mute Trailer Audio'}
              >
                {isPreviewMuted ? <VolumeX className="w-4 h-4" /> : <Volume2 className="w-4 h-4 text-champagne-400" />}
              </button>
            )}
          </div>
        </div>
      </div>

      {/* Disney+ Style Slide Pagination Capsules */}
      <div className="absolute bottom-5 right-6 sm:right-12 z-30 flex items-center space-x-2">
        {items.map((item, idx) => (
          <button
            key={item.id}
            onClick={() => {
              haptics.playClick();
              setCurrentIndex(idx);
            }}
            className={`h-1.5 rounded-full transition-all duration-300 ${
              idx === currentIndex
                ? 'w-8 bg-white shadow-sm'
                : 'w-2 bg-white/30 hover:bg-white/60'
            }`}
            title={item.title}
          />
        ))}
      </div>
    </div>
  );
};
