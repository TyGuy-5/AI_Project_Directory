import React, { useState, useEffect, useRef } from 'react';
import { Search, X, Film, Tv, BookOpen, Image as ImageIcon, Music, Play, ArrowRight } from 'lucide-react';
import { MediaItem, MediaType } from '../types/media';
import { haptics } from '../utils/audioHaptics';

interface SpotlightSearchProps {
  items: MediaItem[];
  onClose: () => void;
  onPlay: (item: MediaItem) => void;
  onSelect: (item: MediaItem) => void;
}

export const SpotlightSearch: React.FC<SpotlightSearchProps> = ({
  items,
  onClose,
  onPlay,
  onSelect,
}) => {
  const [query, setQuery] = useState('');
  const [selectedType, setSelectedType] = useState<string>('all');
  const [selectedIndex, setSelectedIndex] = useState(0);
  const inputRef = useRef<HTMLInputElement | null>(null);

  useEffect(() => {
    inputRef.current?.focus();
  }, []);

  const filteredItems = items.filter((item) => {
    const matchesType = selectedType === 'all' || item.type === selectedType;
    if (!matchesType) return false;

    if (!query.trim()) return true;
    const q = query.toLowerCase();
    return (
      item.title.toLowerCase().includes(q) ||
      item.directorOrAuthor.toLowerCase().includes(q) ||
      item.category.toLowerCase().includes(q) ||
      item.genres.some((g) => g.toLowerCase().includes(q))
    );
  });

  // Keyboard navigation inside search
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'ArrowDown') {
        e.preventDefault();
        setSelectedIndex((prev) => (prev + 1) % Math.max(1, filteredItems.length));
      } else if (e.key === 'ArrowUp') {
        e.preventDefault();
        setSelectedIndex((prev) => (prev - 1 + filteredItems.length) % Math.max(1, filteredItems.length));
      } else if (e.key === 'Enter') {
        e.preventDefault();
        if (filteredItems[selectedIndex]) {
          haptics.playCinemaLaunch();
          onPlay(filteredItems[selectedIndex]);
          onClose();
        }
      } else if (e.key === 'Escape') {
        onClose();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [filteredItems, selectedIndex, onPlay, onClose]);

  const getTypeIcon = (type: MediaType) => {
    switch (type) {
      case 'movie': return Film;
      case 'series': return Tv;
      case 'book': return BookOpen;
      case 'photo': return ImageIcon;
      case 'audio': return Music;
    }
  };

  return (
    <div className="fixed inset-0 z-50 bg-black/80 backdrop-blur-xl flex items-start justify-center pt-20 px-4 select-none animate-fadeIn">
      <div className="w-full max-w-2xl rounded-2xl glass-modal border border-white/20 shadow-apple-modal overflow-hidden">
        {/* Search Input Bar */}
        <div className="p-4 flex items-center space-x-3 border-b border-white/10">
          <Search className="w-5 h-5 text-champagne-400" />
          <input
            ref={inputRef}
            type="text"
            value={query}
            onChange={(e) => {
              setQuery(e.target.value);
              setSelectedIndex(0);
            }}
            placeholder="Search movies, tv shows, books, photos, music..."
            className="flex-1 bg-transparent border-none outline-none text-white text-base font-sans placeholder-zinc-500"
          />
          <button
            onClick={() => {
              haptics.playClick();
              onClose();
            }}
            className="p-1 rounded-full text-zinc-400 hover:text-white"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* Filter Pills */}
        <div className="px-4 py-2 border-b border-white/10 flex items-center space-x-2 text-xs font-medium overflow-x-auto no-scrollbar">
          {[
            { id: 'all', label: 'All' },
            { id: 'movie', label: 'Movies' },
            { id: 'series', label: 'TV Shows' },
            { id: 'book', label: 'Books' },
            { id: 'photo', label: 'Photos' },
            { id: 'audio', label: 'Music' },
          ].map((cat) => (
            <button
              key={cat.id}
              onClick={() => {
                haptics.playClick();
                setSelectedType(cat.id);
                setSelectedIndex(0);
              }}
              className={`px-3 py-1 rounded-full transition-colors ${
                selectedType === cat.id
                  ? 'bg-champagne-500 text-obsidian-950 font-bold'
                  : 'bg-white/5 text-zinc-400 hover:text-white'
              }`}
            >
              {cat.label}
            </button>
          ))}
        </div>

        {/* Results List */}
        <div className="max-h-96 overflow-y-auto p-2 space-y-1">
          {filteredItems.length === 0 ? (
            <div className="py-12 text-center text-zinc-500 text-xs font-mono">
              No titles match "{query}". Try checking another category or add local files.
            </div>
          ) : (
            filteredItems.map((item, idx) => {
              const Icon = getTypeIcon(item.type);
              const isSelected = idx === selectedIndex;
              return (
                <div
                  key={item.id}
                  onClick={() => {
                    haptics.playCinemaLaunch();
                    onPlay(item);
                    onClose();
                  }}
                  className={`flex items-center justify-between p-3 rounded-xl cursor-pointer transition-colors ${
                    isSelected ? 'bg-white/15 border border-white/20' : 'hover:bg-white/5'
                  }`}
                >
                  <div className="flex items-center space-x-3 min-w-0">
                    <img
                      src={item.posterUrl}
                      alt={item.title}
                      className="w-10 h-14 object-cover rounded-lg flex-shrink-0"
                    />
                    <div className="min-w-0">
                      <div className="flex items-center space-x-2">
                        <Icon className="w-3.5 h-3.5 text-champagne-400 flex-shrink-0" />
                        <h4 className="text-sm font-semibold text-white truncate font-sans">
                          {item.title}
                        </h4>
                      </div>
                      <p className="text-xs text-zinc-400 font-mono truncate">
                        {item.directorOrAuthor} • {item.year} • {item.duration}
                      </p>
                    </div>
                  </div>

                  <div className="flex items-center space-x-2 flex-shrink-0">
                    {item.resolution && (
                      <span className="px-1.5 py-0.5 rounded bg-white/10 text-[10px] font-mono text-zinc-300">
                        {item.resolution}
                      </span>
                    )}
                    <button
                      onClick={(e) => {
                        e.stopPropagation();
                        haptics.playClick();
                        onSelect(item);
                        onClose();
                      }}
                      className="p-1.5 rounded-full hover:bg-white/20 text-zinc-400 hover:text-white"
                      title="Inspect Details"
                    >
                      <ArrowRight className="w-4 h-4" />
                    </button>
                  </div>
                </div>
              );
            })
          )}
        </div>

        {/* Footer shortcuts tip */}
        <div className="px-4 py-2 border-t border-white/10 flex justify-between items-center text-[10px] text-zinc-500 font-mono">
          <span>Navigate with ↑ / ↓ arrows</span>
          <span>Press Enter to Launch • Esc to Exit</span>
        </div>
      </div>
    </div>
  );
};
