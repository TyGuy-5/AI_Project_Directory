import React, { useState } from 'react';
import { 
  X, 
  Play, 
  Plus, 
  Check, 
  Heart, 
  Film, 
  Tv, 
  BookOpen, 
  Image as ImageIcon, 
  Music, 
  HardDrive, 
  ShieldCheck, 
  Disc,
  FolderSearch,
  BookMarked,
  ExternalLink
} from 'lucide-react';
import { MediaItem } from '../types/media';
import { haptics } from '../utils/audioHaptics';

interface DetailModalProps {
  item: MediaItem | null;
  onClose: () => void;
  onPlay: (item: MediaItem) => void;
  onToggleWatchlist: (item: MediaItem) => void;
  onToggleFavorite: (item: MediaItem) => void;
  onSelectRelated: (item: MediaItem) => void;
  allItems: MediaItem[];
}

export const DetailModal: React.FC<DetailModalProps> = ({
  item,
  onClose,
  onPlay,
  onToggleWatchlist,
  onToggleFavorite,
  onSelectRelated,
  allItems,
}) => {
  const [activeTab, setActiveTab] = useState<'overview' | 'chapters' | 'related'>('overview');
  const [nativeNotice, setNativeNotice] = useState<string>('');

  const handleOpenNative = () => {
    if (!item) return;
    haptics.playChime();
    const target = item.localPath || item.contentUrl;
    if (target) {
      fetch(`/api/fs/open?path=${encodeURIComponent(target)}`)
        .then((r) => r.json())
        .then(() => {
          setNativeNotice('Launched in macOS Native App');
          setTimeout(() => setNativeNotice(''), 3500);
        })
        .catch(() => {});
    }
  };

  const handleRevealFinder = () => {
    if (!item) return;
    haptics.playClick();
    const target = item.localPath || item.contentUrl;
    if (target) {
      fetch(`/api/fs/reveal?path=${encodeURIComponent(target)}`)
        .then((r) => r.json())
        .then(() => {
          setNativeNotice('Revealed in macOS Finder');
          setTimeout(() => setNativeNotice(''), 3500);
        })
        .catch(() => {});
    }
  };

  if (!item) return null;

  const relatedItems = allItems.filter(
    (i) => i.id !== item.id && (i.type === item.type || i.genres.some((g) => item.genres.includes(g)))
  ).slice(0, 4);

  return (
    <div className="fixed inset-0 z-50 overflow-y-auto bg-black/80 backdrop-blur-md flex items-center justify-center p-3 sm:p-6 animate-fadeIn">
      <div className="relative w-full max-w-4xl rounded-2xl glass-modal overflow-hidden shadow-apple-modal border border-white/15 my-8">
        {/* Close Button */}
        <button
          onClick={() => {
            haptics.playClick();
            onClose();
          }}
          className="absolute top-4 right-4 z-30 w-9 h-9 rounded-full bg-black/60 hover:bg-black/90 text-white flex items-center justify-center backdrop-blur-md border border-white/20 transition-all hover:scale-105"
        >
          <X className="w-4 h-4" />
        </button>

        {/* Hero Backdrop Banner */}
        <div className="relative w-full h-72 sm:h-96 overflow-hidden">
          <img
            src={item.backdropUrl}
            alt={item.title}
            className="w-full h-full object-cover object-center"
          />
          <div className="absolute inset-0 bg-gradient-to-t from-obsidian-950 via-obsidian-950/60 to-transparent" />
          <div className="absolute inset-0 bg-gradient-to-r from-obsidian-950 via-transparent to-transparent" />

          {/* Title & Metadata positioned over backdrop */}
          <div className="absolute bottom-6 left-6 right-6 z-20 space-y-3">
            <div className="flex items-center space-x-2">
              <span className="px-2.5 py-0.5 rounded-full bg-champagne-500/20 border border-champagne-500/40 text-champagne-400 font-mono text-[10px] tracking-wider uppercase font-semibold">
                {item.studiosOrImprint || item.category}
              </span>
              {item.isLocal && (
                <span className="px-2 py-0.5 rounded-full bg-blue-500/20 border border-blue-400/40 text-blue-300 font-mono text-[10px]">
                  Local Storage
                </span>
              )}
            </div>

            <h1 className="text-2xl sm:text-4xl font-bold text-white tracking-tight font-sans">
              {item.title}
            </h1>

            {item.tagline && (
              <p className="text-sm text-zinc-300 font-serif italic max-w-xl">
                "{item.tagline}"
              </p>
            )}

            {/* Quick Action Buttons */}
            <div className="flex items-center space-x-3 pt-2">
              <button
                onClick={() => {
                  haptics.playCinemaLaunch();
                  onPlay(item);
                }}
                className="flex items-center space-x-2 px-6 py-2.5 rounded-full bg-white text-obsidian-950 hover:bg-zinc-200 font-semibold text-sm shadow-apple-focus transition-all hover:scale-105"
              >
                <Play className="w-4 h-4 fill-current" />
                <span>
                  {item.type === 'book' ? 'Open Book' : item.type === 'photo' ? 'Open Gallery' : 'Play Title'}
                </span>
              </button>

              <button
                onClick={() => {
                  haptics.playChime();
                  onToggleWatchlist(item);
                }}
                className="flex items-center space-x-2 px-4 py-2.5 rounded-full glass-button text-white text-sm font-medium"
              >
                {item.inWatchlist ? (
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
                  haptics.playChime();
                  onToggleFavorite(item);
                }}
                className={`p-2.5 rounded-full glass-button transition-colors ${
                  item.isFavorite ? 'text-red-500 border-red-500/30' : 'text-white'
                }`}
                title="Favorite"
              >
                <Heart className={`w-4 h-4 ${item.isFavorite ? 'fill-current' : ''}`} />
              </button>

              {/* Mac Local Drive Controls */}
              {item.isLocal && (
                <>
                  <button
                    onClick={handleOpenNative}
                    className="flex items-center space-x-1.5 px-3.5 py-2 rounded-full glass-button text-white text-xs font-mono hover:border-champagne-400 transition-colors"
                    title="Launch directly in default Mac application (Preview, Books, QuickTime)"
                  >
                    <BookMarked className="w-3.5 h-3.5 text-champagne-400" />
                    <span className="hidden sm:inline">Open in Mac App</span>
                  </button>

                  <button
                    onClick={handleRevealFinder}
                    className="p-2.5 rounded-full glass-button text-zinc-300 hover:text-white transition-colors"
                    title="Reveal file in macOS Finder"
                  >
                    <FolderSearch className="w-4 h-4" />
                  </button>
                </>
              )}
            </div>
          </div>
        </div>

        {/* Mac Native Action Toast */}
        {nativeNotice && (
          <div className="absolute top-4 left-1/2 -translate-x-1/2 z-40 px-4 py-1.5 rounded-full bg-champagne-500 text-obsidian-950 font-mono text-xs font-bold shadow-apple-focus animate-fadeIn flex items-center space-x-2">
            <span>✓ {nativeNotice}</span>
          </div>
        )}

        {/* Tab Switcher */}
        <div className="px-6 border-b border-white/10 flex space-x-6 text-sm font-medium">
          <button
            onClick={() => {
              haptics.playClick();
              setActiveTab('overview');
            }}
            className={`py-3.5 relative transition-colors ${
              activeTab === 'overview' ? 'text-white font-semibold' : 'text-zinc-400 hover:text-white'
            }`}
          >
            Overview & Specs
            {activeTab === 'overview' && (
              <div className="absolute bottom-0 inset-x-0 h-0.5 bg-champagne-400 rounded-full" />
            )}
          </button>

          {(item.episodes?.length || item.chapters?.length || item.bookData?.chapters?.length) && (
            <button
              onClick={() => {
                haptics.playClick();
                setActiveTab('chapters');
              }}
              className={`py-3.5 relative transition-colors ${
                activeTab === 'chapters' ? 'text-white font-semibold' : 'text-zinc-400 hover:text-white'
              }`}
            >
              {item.type === 'series' ? 'Episodes' : 'Chapters'}
              {activeTab === 'chapters' && (
                <div className="absolute bottom-0 inset-x-0 h-0.5 bg-champagne-400 rounded-full" />
              )}
            </button>
          )}

          {relatedItems.length > 0 && (
            <button
              onClick={() => {
                haptics.playClick();
                setActiveTab('related');
              }}
              className={`py-3.5 relative transition-colors ${
                activeTab === 'related' ? 'text-white font-semibold' : 'text-zinc-400 hover:text-white'
              }`}
            >
              Related Media
              {activeTab === 'related' && (
                <div className="absolute bottom-0 inset-x-0 h-0.5 bg-champagne-400 rounded-full" />
              )}
            </button>
          )}
        </div>

        {/* Tab Content */}
        <div className="p-6 space-y-6 max-h-[45vh] overflow-y-auto">
          {activeTab === 'overview' && (
            <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
              {/* Left Column: Description & Metadata */}
              <div className="md:col-span-2 space-y-4">
                <p className="text-sm text-zinc-300 leading-relaxed">
                  {item.description}
                </p>

                <div className="space-y-2 pt-2 text-xs">
                  <div className="flex">
                    <span className="w-28 text-zinc-500 font-mono">Creator / Lead:</span>
                    <span className="text-zinc-200 font-medium">{item.directorOrAuthor}</span>
                  </div>
                  {item.castOrArtists && (
                    <div className="flex">
                      <span className="w-28 text-zinc-500 font-mono">Starring / Artists:</span>
                      <span className="text-zinc-200">{item.castOrArtists.join(', ')}</span>
                    </div>
                  )}
                  <div className="flex">
                    <span className="w-28 text-zinc-500 font-mono">Genres:</span>
                    <span className="text-zinc-200">{item.genres.join(' • ')}</span>
                  </div>
                  <div className="flex">
                    <span className="w-28 text-zinc-500 font-mono">Runtime / Scope:</span>
                    <span className="text-zinc-200">{item.duration}</span>
                  </div>
                </div>

                {/* Specific Photography EXIF Card */}
                {item.photoData && (
                  <div className="p-3.5 rounded-xl bg-white/5 border border-white/10 space-y-2 text-xs font-mono">
                    <p className="text-champagne-400 font-semibold tracking-wide flex items-center space-x-1.5">
                      <ImageIcon className="w-3.5 h-3.5" />
                      <span>EXIF CAMERA SPECIFICATION</span>
                    </p>
                    <div className="grid grid-cols-2 gap-2 text-zinc-300">
                      <div><span className="text-zinc-500">Camera:</span> {item.photoData.camera}</div>
                      <div><span className="text-zinc-500">Lens:</span> {item.photoData.lens}</div>
                      <div><span className="text-zinc-500">Aperture:</span> {item.photoData.aperture}</div>
                      <div><span className="text-zinc-500">Shutter:</span> {item.photoData.shutter}</div>
                      <div><span className="text-zinc-500">ISO:</span> {item.photoData.iso}</div>
                      <div><span className="text-zinc-500">Location:</span> {item.photoData.location}</div>
                    </div>
                  </div>
                )}
              </div>

              {/* Right Column: Technical Specification HUD */}
              <div className="p-4 rounded-xl bg-obsidian-900/90 border border-white/10 space-y-3 text-xs font-mono">
                <div className="flex items-center space-x-2 text-champagne-400 font-semibold tracking-wider text-[11px] pb-1 border-b border-white/10">
                  <ShieldCheck className="w-4 h-4" />
                  <span>TECHNICAL SPECIFICATIONS</span>
                </div>

                <div className="space-y-2 text-zinc-300">
                  <div className="flex justify-between">
                    <span className="text-zinc-500">Resolution:</span>
                    <span className="font-semibold text-white">{item.resolution || '1080p Standard'}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-zinc-500">Color:</span>
                    <span className="text-white">{item.hdrFormat || 'SDR BT.709'}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-zinc-500">Audio Channels:</span>
                    <span className="text-champagne-400">{item.audioFormat || 'Stereo 2.0'}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-zinc-500">Aspect Ratio:</span>
                    <span className="text-white">{item.aspectRatio || '16:9'}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-zinc-500">File Size:</span>
                    <span className="text-white">{item.fileSizeFormatted || 'Local File'}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-zinc-500">Rating:</span>
                    <span className="text-white">★ {item.ratingScore} / 10</span>
                  </div>
                </div>
              </div>
            </div>
          )}

          {activeTab === 'chapters' && (
            <div className="space-y-3">
              {item.episodes && (
                <div className="space-y-3">
                  {item.episodes.map((ep) => (
                    <div
                      key={ep.id}
                      onClick={() => {
                        haptics.playCinemaLaunch();
                        onPlay(item);
                      }}
                      className="flex items-center space-x-4 p-3 rounded-xl bg-white/5 hover:bg-white/10 border border-white/10 cursor-pointer transition-colors"
                    >
                      <div className="relative w-28 aspect-[16/9] rounded-lg overflow-hidden flex-shrink-0">
                        <img src={ep.thumbnailUrl} alt={ep.title} className="w-full h-full object-cover" />
                        <div className="absolute inset-0 bg-black/40 flex items-center justify-center">
                          <Play className="w-5 h-5 text-white fill-current" />
                        </div>
                      </div>
                      <div className="flex-1 min-w-0">
                        <p className="font-semibold text-white text-sm line-clamp-1">
                          {ep.episodeNumber}. {ep.title}
                        </p>
                        <p className="text-xs text-zinc-400 line-clamp-1">{ep.synopsis}</p>
                        <span className="text-[10px] text-zinc-500 font-mono">{ep.duration}</span>
                      </div>
                    </div>
                  ))}
                </div>
              )}

              {item.chapters && (
                <div className="divide-y divide-white/10">
                  {item.chapters.map((ch, idx) => (
                    <div
                      key={idx}
                      onClick={() => {
                        haptics.playCinemaLaunch();
                        onPlay(item);
                      }}
                      className="py-2.5 flex items-center justify-between hover:text-champagne-400 cursor-pointer transition-colors text-xs font-mono"
                    >
                      <span className="text-zinc-300">{ch.title}</span>
                      <span className="text-zinc-500">
                        {Math.floor(ch.time / 60)}:{(ch.time % 60).toString().padStart(2, '0')}
                      </span>
                    </div>
                  ))}
                </div>
              )}

              {item.bookData?.chapters && (
                <div className="divide-y divide-white/10">
                  {item.bookData.chapters.map((ch) => (
                    <div
                      key={ch.id}
                      onClick={() => {
                        haptics.playClick();
                        onPlay(item);
                      }}
                      className="py-3 flex items-center justify-between hover:text-champagne-400 cursor-pointer transition-colors"
                    >
                      <span className="text-sm text-zinc-200">{ch.title}</span>
                      <span className="text-xs text-zinc-500 font-mono">Read Chapter</span>
                    </div>
                  ))}
                </div>
              )}
            </div>
          )}

          {activeTab === 'related' && (
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
              {relatedItems.map((rel) => (
                <div
                  key={rel.id}
                  onClick={() => {
                    haptics.playClick();
                    onSelectRelated(rel);
                  }}
                  className="rounded-xl overflow-hidden bg-white/5 border border-white/10 hover:border-white/40 cursor-pointer transition-all hover:scale-105"
                >
                  <img src={rel.posterUrl} alt={rel.title} className="w-full aspect-[2/3] object-cover" />
                  <div className="p-2">
                    <p className="text-xs font-semibold text-white truncate">{rel.title}</p>
                    <p className="text-[10px] text-zinc-400 font-mono">{rel.year} • {rel.duration}</p>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
