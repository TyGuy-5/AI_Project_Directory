import React, { useRef, useState } from 'react';
import { ChevronLeft, ChevronRight, Play, Plus, Check, Info, Sparkles } from 'lucide-react';
import { MediaItem } from '../types/media';
import { haptics } from '../utils/audioHaptics';

interface MediaRailProps {
  title: string;
  subtitle?: string;
  items: MediaItem[];
  aspectRatio?: 'poster' | 'backdrop' | 'square';
  onPlay: (item: MediaItem) => void;
  onSelect: (item: MediaItem) => void;
  onToggleWatchlist: (item: MediaItem) => void;
}

export const MediaRail: React.FC<MediaRailProps> = ({
  title,
  subtitle,
  items,
  aspectRatio = 'poster',
  onPlay,
  onSelect,
  onToggleWatchlist,
}) => {
  const scrollRef = useRef<HTMLDivElement | null>(null);
  const [canScrollLeft, setCanScrollLeft] = useState(false);
  const [canScrollRight, setCanScrollRight] = useState(true);

  if (!items.length) return null;

  const checkScroll = () => {
    if (!scrollRef.current) return;
    const { scrollLeft, scrollWidth, clientWidth } = scrollRef.current;
    setCanScrollLeft(scrollLeft > 10);
    setCanScrollRight(scrollLeft < scrollWidth - clientWidth - 10);
  };

  const scroll = (direction: 'left' | 'right') => {
    if (!scrollRef.current) return;
    haptics.playClick();
    const distance = scrollRef.current.clientWidth * 0.75;
    scrollRef.current.scrollBy({
      left: direction === 'left' ? -distance : distance,
      behavior: 'smooth',
    });
  };

  return (
    <section className="py-4 relative group/rail">
      {/* Header Row */}
      <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 flex items-baseline justify-between mb-3">
        <div className="flex items-baseline space-x-3">
          <h2 className="text-lg sm:text-xl font-bold tracking-tight text-white font-sans">
            {title}
          </h2>
          {subtitle && (
            <span className="text-xs text-zinc-400 font-mono tracking-wide hidden sm:inline">
              {subtitle}
            </span>
          )}
        </div>
        <span className="text-xs text-zinc-500 font-mono">
          {items.length} {items.length === 1 ? 'item' : 'items'}
        </span>
      </div>

      {/* Rail Container */}
      <div className="relative max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
        {/* Navigation Buttons */}
        {canScrollLeft && (
          <button
            onClick={() => scroll('left')}
            className="absolute left-2 top-1/2 -translate-y-1/2 z-30 w-10 h-10 rounded-full glass-modal flex items-center justify-center text-white opacity-0 group-hover/rail:opacity-100 transition-all duration-200 hover:scale-110 shadow-apple-card"
            title="Scroll Left"
          >
            <ChevronLeft className="w-5 h-5" />
          </button>
        )}

        {canScrollRight && (
          <button
            onClick={() => scroll('right')}
            className="absolute right-2 top-1/2 -translate-y-1/2 z-30 w-10 h-10 rounded-full glass-modal flex items-center justify-center text-white opacity-0 group-hover/rail:opacity-100 transition-all duration-200 hover:scale-110 shadow-apple-card"
            title="Scroll Right"
          >
            <ChevronRight className="w-5 h-5" />
          </button>
        )}

        {/* Scrollable Track */}
        <div
          ref={scrollRef}
          onScroll={checkScroll}
          className="flex space-x-3 sm:space-x-4 overflow-x-auto no-scrollbar scroll-smooth py-3 px-1"
        >
          {items.map((item) => (
            <MediaCard
              key={item.id}
              item={item}
              aspectRatio={aspectRatio}
              onPlay={onPlay}
              onSelect={onSelect}
              onToggleWatchlist={onToggleWatchlist}
            />
          ))}
        </div>
      </div>
    </section>
  );
};

interface MediaCardProps {
  item: MediaItem;
  aspectRatio: 'poster' | 'backdrop' | 'square';
  onPlay: (item: MediaItem) => void;
  onSelect: (item: MediaItem) => void;
  onToggleWatchlist: (item: MediaItem) => void;
}

const MediaCard: React.FC<MediaCardProps> = ({
  item,
  aspectRatio,
  onPlay,
  onSelect,
  onToggleWatchlist,
}) => {
  const [isHovered, setIsHovered] = useState(false);

  const getCardDimensions = () => {
    switch (aspectRatio) {
      case 'backdrop':
        return 'w-60 sm:w-72 aspect-[16/9]';
      case 'square':
        return 'w-44 sm:w-52 aspect-square';
      case 'poster':
      default:
        return 'w-36 sm:w-44 md:w-48 aspect-[2/3]';
    }
  };

  const displayImage = aspectRatio === 'backdrop' ? item.backdropUrl : item.posterUrl;

  return (
    <div
      onMouseEnter={() => {
        setIsHovered(true);
        haptics.playCardHover();
      }}
      onMouseLeave={() => setIsHovered(false)}
      className={`media-card flex-shrink-0 relative rounded-xl overflow-hidden cursor-pointer select-none border border-white/10 ${getCardDimensions()}`}
    >
      {/* Media Image */}
      <img
        src={displayImage}
        alt={item.title}
        loading="lazy"
        className="w-full h-full object-cover transition-transform duration-500 rounded-xl"
      />

      {/* Progress Bar for Continue Watching */}
      {typeof item.progress === 'number' && item.progress > 0 && (
        <div className="absolute bottom-0 inset-x-0 h-1 bg-white/20 z-10">
          <div
            className="h-full bg-champagne-400"
            style={{ width: `${Math.min(100, item.progress * 100)}%` }}
          />
        </div>
      )}

      {/* Badges Overlay (Top) */}
      <div className="absolute top-2 left-2 right-2 flex items-center justify-between pointer-events-none z-10">
        <div className="flex items-center space-x-1">
          {item.isLocal && (
            <span className="px-1.5 py-0.5 rounded bg-blue-600/80 backdrop-blur-md text-[9px] font-mono text-white tracking-wider">
              LOCAL
            </span>
          )}
          {item.resolution && item.resolution.includes('4K') && (
            <span className="px-1.5 py-0.5 rounded bg-black/60 backdrop-blur-md text-[9px] font-mono text-champagne-400 font-bold border border-champagne-400/30">
              4K
            </span>
          )}
        </div>
        <span className="px-1.5 py-0.5 rounded bg-black/60 backdrop-blur-md text-[9px] font-mono text-white/90">
          {item.year}
        </span>
      </div>

      {/* Hover Overlay with Quick Action Buttons */}
      <div
        className={`absolute inset-0 bg-gradient-to-t from-obsidian-950 via-obsidian-950/70 to-transparent flex flex-col justify-end p-3 transition-opacity duration-200 z-10 ${
          isHovered ? 'opacity-100' : 'opacity-0 pointer-events-none'
        }`}
      >
        <p className="font-bold text-xs sm:text-sm text-white line-clamp-1 leading-snug drop-shadow font-sans">
          {item.title}
        </p>
        <p className="text-[10px] text-zinc-300 line-clamp-1 font-mono">
          {item.duration} • {item.genres[0] || item.category}
        </p>

        {/* Quick Action Icons */}
        <div className="flex items-center justify-between pt-2">
          <button
            onClick={(e) => {
              e.stopPropagation();
              haptics.playCinemaLaunch();
              onPlay(item);
            }}
            className="w-8 h-8 rounded-full bg-white text-obsidian-950 flex items-center justify-center hover:bg-zinc-200 transition-all hover:scale-105 shadow-sm"
            title="Quick Play"
          >
            <Play className="w-3.5 h-3.5 fill-current ml-0.5" />
          </button>

          <div className="flex items-center space-x-1.5">
            <button
              onClick={(e) => {
                e.stopPropagation();
                haptics.playChime();
                onToggleWatchlist(item);
              }}
              className="w-7 h-7 rounded-full bg-white/15 hover:bg-white/30 text-white flex items-center justify-center transition-colors"
              title={item.inWatchlist ? 'Remove from Watchlist' : 'Add to Watchlist'}
            >
              {item.inWatchlist ? (
                <Check className="w-3.5 h-3.5 text-champagne-400" />
              ) : (
                <Plus className="w-3.5 h-3.5" />
              )}
            </button>

            <button
              onClick={(e) => {
                e.stopPropagation();
                haptics.playClick();
                onSelect(item);
              }}
              className="w-7 h-7 rounded-full bg-white/15 hover:bg-white/30 text-white flex items-center justify-center transition-colors"
              title="Details & Specs"
            >
              <Info className="w-3.5 h-3.5" />
            </button>
          </div>
        </div>
      </div>
    </div>
  );
};
