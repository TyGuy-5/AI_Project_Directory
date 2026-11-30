import React, { useState, useEffect } from 'react';
import { Navbar } from './components/Navbar';
import { HeroBillboard } from './components/HeroBillboard';
import { BrandHubs } from './components/BrandHubs';
import { MediaRail } from './components/MediaRail';
import { DetailModal } from './components/DetailModal';
import { CinemaPlayer } from './components/CinemaPlayer';
import { BookReader } from './components/BookReader';
import { PhotoLightbox } from './components/PhotoLightbox';
import { AcousticPlayer } from './components/AcousticPlayer';
import { SpotlightSearch } from './components/SpotlightSearch';
import { LocalMediaImporter } from './components/LocalMediaImporter';
import { ExhibitionView } from './components/ExhibitionView';

import { CURATED_MEDIA } from './data/mockCuratedLibrary';
import { MediaItem, HubDefinition } from './types/media';
import { LocalMediaVault } from './services/localMediaService';
import { haptics } from './utils/audioHaptics';

export function App() {
  const [mediaList, setMediaList] = useState<MediaItem[]>(CURATED_MEDIA);
  const [localList, setLocalList] = useState<MediaItem[]>([]);
  const [activeTab, setActiveTab] = useState<string>('all');

  // Modals & Active Players
  const [activePlayerItem, setActivePlayerItem] = useState<MediaItem | null>(null);
  const [lightboxGallery, setLightboxGallery] = useState<MediaItem[]>([]);
  const [isSlideshowAutoPlay, setIsSlideshowAutoPlay] = useState(false);
  const [detailItem, setDetailItem] = useState<MediaItem | null>(null);
  const [isSearchOpen, setIsSearchOpen] = useState(false);
  const [isImporterOpen, setIsImporterOpen] = useState(false);

  // Load indexed local files from IndexedDB and auto-scan workspace Library on startup
  useEffect(() => {
    LocalMediaVault.getAllItems().then((items) => {
      if (items && items.length > 0) {
        setLocalList(items);
        setMediaList((prev) => {
          const ids = new Set(prev.map((p) => p.id));
          const fresh = items.filter((i) => !ids.has(i.id));
          return [...fresh, ...prev];
        });
      }
    });

    // Auto-scan workspace Library folder
    LocalMediaVault.scanServerDirectory('Library').then((items) => {
      if (items && items.length > 0) {
        setLocalList((prev) => {
          const ids = new Set(prev.map((p) => p.id));
          const fresh = items.filter((i) => !ids.has(i.id));
          return [...fresh, ...prev];
        });
        setMediaList((prev) => {
          const ids = new Set(prev.map((p) => p.id));
          const fresh = items.filter((i) => !ids.has(i.id));
          return [...fresh, ...prev];
        });
      }
    }).catch(() => {});
  }, []);

  // Spotlight search keyboard shortcut (Cmd+K / Ctrl+K)
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key === 'k') {
        e.preventDefault();
        haptics.playClick();
        setIsSearchOpen((prev) => !prev);
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, []);

  // Update playback or reading progress
  const handleUpdateProgress = (id: string, progress: number, positionSeconds: number) => {
    setMediaList((prev) =>
      prev.map((item) => (item.id === id ? { ...item, progress, playbackPositionSeconds: positionSeconds } : item))
    );
    LocalMediaVault.updateProgress(id, progress, positionSeconds);
  };

  // Toggle watchlist
  const handleToggleWatchlist = (item: MediaItem) => {
    setMediaList((prev) =>
      prev.map((i) => (i.id === item.id ? { ...i, inWatchlist: !i.inWatchlist } : i))
    );
    if (detailItem?.id === item.id) {
      setDetailItem((prev) => (prev ? { ...prev, inWatchlist: !prev.inWatchlist } : null));
    }
  };

  // Toggle favorite
  const handleToggleFavorite = (item: MediaItem) => {
    setMediaList((prev) =>
      prev.map((i) => (i.id === item.id ? { ...i, isFavorite: !i.isFavorite } : i))
    );
    if (detailItem?.id === item.id) {
      setDetailItem((prev) => (prev ? { ...prev, isFavorite: !prev.isFavorite } : null));
    }
  };

  // Handle local media import complete
  const handleImportComplete = (newItems: MediaItem[]) => {
    setLocalList((prev) => [...newItems, ...prev]);
    setMediaList((prev) => [...newItems, ...prev]);
  };

  // Delete local item
  const handleDeleteLocalItem = async (id: string) => {
    await LocalMediaVault.removeItem(id);
    setLocalList((prev) => prev.filter((i) => i.id !== id));
    setMediaList((prev) => prev.filter((i) => i.id !== id));
  };

  // Launch media player according to type
  const handlePlayMedia = (item: MediaItem) => {
    setDetailItem(null);
    const resolvedItem = {
      ...item,
      contentUrl: LocalMediaVault.getPlayableUrl(item),
    };
    if (item.type === 'photo') {
      setLightboxGallery(photoItems);
      setIsSlideshowAutoPlay(false);
    }
    setActivePlayerItem(resolvedItem);
  };

  // Handle clicking a brand hub tile
  const handleSelectHub = (hub: HubDefinition) => {
    setActiveTab(hub.id);
    window.scrollTo({ top: 380, behavior: 'smooth' });
  };

  // Filtered views
  const watchlistItems = mediaList.filter((i) => i.inWatchlist);
  const inProgressItems = mediaList.filter((i) => typeof i.progress === 'number' && i.progress > 0 && i.progress < 0.98);
  const cinemaItems = mediaList.filter((i) => i.type === 'movie');
  const seriesItems = mediaList.filter((i) => i.type === 'series');
  const bookItems = mediaList.filter((i) => i.type === 'book');
  const photoItems = mediaList.filter((i) => i.type === 'photo');
  const acousticItems = mediaList.filter((i) => i.type === 'audio');

  // Hero billboard spotlight items
  const billboardItems = mediaList.filter((i) => i.type === 'movie' || i.type === 'series').slice(0, 5);

  return (
    <div className="min-h-screen bg-obsidian-950 text-smoke-100 flex flex-col selection:bg-champagne-500/30 selection:text-white">
      {/* Top Glass Navigation Bar */}
      <Navbar
        activeTab={activeTab}
        setActiveTab={setActiveTab}
        watchlistCount={watchlistItems.length}
        localMediaCount={localList.length}
        onOpenSearch={() => setIsSearchOpen(true)}
        onOpenImporter={() => setIsImporterOpen(true)}
      />

      {/* Main Content Area */}
      <main className="flex-1 pb-20">
        {activeTab === 'all' && (
          <>
            {/* Cinematic Hero Billboard Carousel */}
            <HeroBillboard
              items={billboardItems}
              onPlay={handlePlayMedia}
              onSelect={(item) => setDetailItem(item)}
              onToggleWatchlist={handleToggleWatchlist}
              isPlayerActive={Boolean(activePlayerItem || detailItem)}
            />

            {/* Signature Disney+ 3D Brand Hubs */}
            <BrandHubs onSelectHub={handleSelectHub} />

            {/* Curated Rails */}
            <div className="space-y-6 mt-4">
              {/* Continue Watching / Reading Rail */}
              {inProgressItems.length > 0 && (
                <MediaRail
                  title="Continue Experiencing"
                  subtitle="Pick up where you left off"
                  items={inProgressItems}
                  aspectRatio="backdrop"
                  onPlay={handlePlayMedia}
                  onSelect={(item) => setDetailItem(item)}
                  onToggleWatchlist={handleToggleWatchlist}
                />
              )}

              {/* Local Storage Rail (if files indexed) */}
              {localList.length > 0 && (
                <MediaRail
                  title="Imported Local Files"
                  subtitle="Directly accessible from connected drives"
                  items={localList}
                  aspectRatio="poster"
                  onPlay={handlePlayMedia}
                  onSelect={(item) => setDetailItem(item)}
                  onToggleWatchlist={handleToggleWatchlist}
                />
              )}

              {/* Movies Showcase */}
              <MediaRail
                title="Movies"
                subtitle="Feature films, documentaries & local video files"
                items={cinemaItems}
                aspectRatio="poster"
                onPlay={handlePlayMedia}
                onSelect={(item) => setDetailItem(item)}
                onToggleWatchlist={handleToggleWatchlist}
              />

              {/* TV Shows */}
              <MediaRail
                title="TV Shows & Series"
                subtitle="Episodic shows and documentaries"
                items={seriesItems}
                aspectRatio="backdrop"
                onPlay={handlePlayMedia}
                onSelect={(item) => setDetailItem(item)}
                onToggleWatchlist={handleToggleWatchlist}
              />

              {/* Books */}
              <MediaRail
                title="Books & Reading"
                subtitle="Novels, textbooks, manuals & documents"
                items={bookItems}
                aspectRatio="poster"
                onPlay={handlePlayMedia}
                onSelect={(item) => setDetailItem(item)}
                onToggleWatchlist={handleToggleWatchlist}
              />

              {/* Photos */}
              <MediaRail
                title="Photo Albums"
                subtitle="Travels, alpine expeditions, and portraiture"
                items={photoItems}
                aspectRatio="backdrop"
                onPlay={handlePlayMedia}
                onSelect={(item) => setDetailItem(item)}
                onToggleWatchlist={handleToggleWatchlist}
              />

              {/* Music */}
              <MediaRail
                title="Music & Audio"
                subtitle="Albums, acoustic sessions & live recordings"
                items={acousticItems}
                aspectRatio="square"
                onPlay={handlePlayMedia}
                onSelect={(item) => setDetailItem(item)}
                onToggleWatchlist={handleToggleWatchlist}
              />
            </div>
          </>
        )}

        {/* Category Views when a Tab or Hub is selected */}
        {activeTab === 'cinema' && (
          <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 pt-8 space-y-6">
            <div className="border-b border-white/10 pb-4">
              <h1 className="text-2xl sm:text-3xl font-bold text-white font-sans">
                Movies
              </h1>
              <p className="text-xs sm:text-sm text-zinc-400 font-mono mt-1">
                Feature films, documentaries, and local movie files.
              </p>
            </div>
            <MediaRail
              title="All Movies"
              items={cinemaItems}
              aspectRatio="poster"
              onPlay={handlePlayMedia}
              onSelect={(item) => setDetailItem(item)}
              onToggleWatchlist={handleToggleWatchlist}
            />
          </div>
        )}

        {activeTab === 'television' && (
          <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 pt-8 space-y-6">
            <div className="border-b border-white/10 pb-4">
              <h1 className="text-2xl sm:text-3xl font-bold text-white font-sans">
                TV Shows
              </h1>
              <p className="text-xs sm:text-sm text-zinc-400 font-mono mt-1">
                Series, multi-part documentaries, and episodic shows.
              </p>
            </div>
            <MediaRail
              title="All TV Shows"
              items={seriesItems}
              aspectRatio="backdrop"
              onPlay={handlePlayMedia}
              onSelect={(item) => setDetailItem(item)}
              onToggleWatchlist={handleToggleWatchlist}
            />
          </div>
        )}

        {activeTab === 'library' && (
          <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 pt-8 space-y-8">
            {/* Library Header Banner */}
            <div className="relative rounded-3xl overflow-hidden glass-modal border border-white/15 p-8 sm:p-12 text-center md:text-left flex flex-col md:flex-row items-center justify-between gap-6 shadow-apple-card">
              <div className="space-y-3 max-w-2xl">
                <span className="px-3 py-1 rounded-full bg-champagne-500/15 border border-champagne-500/30 text-champagne-400 font-mono text-[10px] tracking-widest uppercase font-semibold">
                  BOOKS & DOCUMENTS
                </span>
                <h1 className="text-3xl sm:text-4xl font-bold text-white font-sans tracking-tight">
                  Books & Reading
                </h1>
                <p className="text-sm sm:text-base text-zinc-300 font-serif italic">
                  Novels, literature classics, laboratory manuals, and textbooks.
                </p>
              </div>
              <div className="flex-shrink-0 text-center md:text-right font-mono">
                <p className="text-4xl font-bold text-champagne-400 font-sans">{bookItems.length}</p>
                <p className="text-[11px] text-zinc-400 uppercase tracking-wider">Books Indexed</p>
                <button
                  onClick={() => setIsImporterOpen(true)}
                  className="mt-3 px-4 py-2 rounded-full glass-button text-xs text-white hover:border-champagne-400 transition-colors"
                >
                  + Add Books & PDFs
                </button>
              </div>
            </div>

            {/* Shelf 0: Your Local Library Folder (Real books from ./Library) */}
            {bookItems.some((b) => b.isLocal || b.id.includes('investments') || b.id.includes('p231') || b.id.includes('paca')) && (
              <MediaRail
                title="Your Local Library Volumes • Academic Folios & Modern Art"
                subtitle="Directly indexed from ./Library — Bodie & Kane Investments, Physics Lab Manual & Contemporary Art"
                items={bookItems.filter(
                  (b) => b.isLocal || b.id.includes('investments') || b.id.includes('p231') || b.id.includes('paca')
                )}
                aspectRatio="poster"
                onPlay={handlePlayMedia}
                onSelect={(item) => setDetailItem(item)}
                onToggleWatchlist={handleToggleWatchlist}
              />
            )}

            {/* Shelf 1: Philosophy & Strategy */}
            <MediaRail
              title="Philosophy, Statecraft & Ancient Strategy"
              subtitle="Marcus Aurelius, Seneca, Sun Tzu & Machiavelli"
              items={bookItems.filter(b => b.category.includes('Philosophy') || b.category.includes('Strategy') || b.category.includes('Realism') || b.category.includes('Stoic'))}
              aspectRatio="poster"
              onPlay={handlePlayMedia}
              onSelect={(item) => setDetailItem(item)}
              onToggleWatchlist={handleToggleWatchlist}
            />

            {/* Shelf 2: Gothic, Speculative & Modernist Literature */}
            <MediaRail
              title="Modernist Literature, Gothic Fiction & Speculative Vision"
              subtitle="Mary Shelley, F. Scott Fitzgerald, Franz Kafka, Oscar Wilde & H.G. Wells"
              items={bookItems.filter(b => b.category.includes('Fiction') || b.category.includes('Modernist') || b.category.includes('Gothic') || b.category.includes('Aestheticism'))}
              aspectRatio="poster"
              onPlay={handlePlayMedia}
              onSelect={(item) => setDetailItem(item)}
              onToggleWatchlist={handleToggleWatchlist}
            />

            {/* Shelf 3: All Library Volumes */}
            <MediaRail
              title="Complete Library Collection"
              subtitle="All indexed manuscripts, folios and treatises"
              items={bookItems}
              aspectRatio="poster"
              onPlay={handlePlayMedia}
              onSelect={(item) => setDetailItem(item)}
              onToggleWatchlist={handleToggleWatchlist}
            />
          </div>
        )}

        {activeTab === 'exhibition' && (
          <ExhibitionView
            onOpenLightbox={(photo, gallery, autoPlay = false) => {
              setActivePlayerItem(photo);
              setLightboxGallery(gallery);
              setIsSlideshowAutoPlay(autoPlay);
            }}
            onSelectAlbumItem={(item) => setDetailItem(item)}
          />
        )}

        {activeTab === 'acoustics' && (
          <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 pt-8 space-y-6">
            <div className="border-b border-white/10 pb-4">
              <h1 className="text-2xl sm:text-3xl font-bold text-white font-sans">
                Music
              </h1>
              <p className="text-xs sm:text-sm text-zinc-400 font-mono mt-1">
                Albums, acoustic sessions, live recordings, and audio tracks.
              </p>
            </div>
            <MediaRail
              title="All Music"
              items={acousticItems}
              aspectRatio="square"
              onPlay={handlePlayMedia}
              onSelect={(item) => setDetailItem(item)}
              onToggleWatchlist={handleToggleWatchlist}
            />
          </div>
        )}

        {activeTab === 'watchlist' && (
          <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 pt-8 space-y-6">
            <div className="border-b border-white/10 pb-4">
              <h1 className="text-2xl sm:text-3xl font-bold text-white font-sans">
                My Watchlist & Queue
              </h1>
              <p className="text-xs sm:text-sm text-zinc-400 font-mono mt-1">
                {watchlistItems.length} {watchlistItems.length === 1 ? 'item' : 'items'} saved for later
              </p>
            </div>
            {watchlistItems.length === 0 ? (
              <div className="py-20 text-center text-zinc-500 font-mono text-xs">
                Your queue is empty. Click "+ Watchlist" on any title to pin it here.
              </div>
            ) : (
              <MediaRail
                title="Saved Titles"
                items={watchlistItems}
                aspectRatio="poster"
                onPlay={handlePlayMedia}
                onSelect={(item) => setDetailItem(item)}
                onToggleWatchlist={handleToggleWatchlist}
              />
            )}
          </div>
        )}
      </main>

      {/* Footer */}
      <footer className="border-t border-white/10 bg-obsidian-900/60 py-8 px-6 sm:px-12 text-xs font-mono text-zinc-500 select-none">
        <div className="max-w-7xl mx-auto flex flex-col md:flex-row items-center justify-between gap-4">
          <div className="flex items-center space-x-2">
            <div className="w-2 h-2 rounded-full bg-champagne-400" />
            <span className="font-semibold text-white tracking-wider uppercase font-sans">
              Local Media Viewer
            </span>
            <span className="text-zinc-600">•</span>
            <span className="text-zinc-400">Offline Personal Media</span>
          </div>

          <div className="flex items-center space-x-6 text-zinc-400 text-[11px]">
            <span>LaCie Drive Connected</span>
          </div>
        </div>
      </footer>

      {/* Detail Modal */}
      {detailItem && (
        <DetailModal
          item={detailItem}
          onClose={() => setDetailItem(null)}
          onPlay={handlePlayMedia}
          onToggleWatchlist={handleToggleWatchlist}
          onToggleFavorite={handleToggleFavorite}
          onSelectRelated={(related) => setDetailItem(related)}
          allItems={mediaList}
        />
      )}

      {/* Video / Cinema Player */}
      {activePlayerItem && (activePlayerItem.type === 'movie' || activePlayerItem.type === 'series') && (
        <CinemaPlayer
          key={activePlayerItem.id}
          item={activePlayerItem}
          onClose={() => setActivePlayerItem(null)}
          onUpdateProgress={handleUpdateProgress}
        />
      )}

      {/* Book / Literature Reader */}
      {activePlayerItem && activePlayerItem.type === 'book' && (
        <BookReader
          key={activePlayerItem.id}
          item={activePlayerItem}
          onClose={() => setActivePlayerItem(null)}
          onUpdateProgress={handleUpdateProgress}
        />
      )}

      {/* Photography Lightbox */}
      {activePlayerItem && activePlayerItem.type === 'photo' && (
        <PhotoLightbox
          item={activePlayerItem}
          galleryItems={lightboxGallery.length > 0 ? lightboxGallery : photoItems}
          initialKenBurns={isSlideshowAutoPlay}
          onClose={() => {
            setActivePlayerItem(null);
            setIsSlideshowAutoPlay(false);
          }}
          onSelectPhoto={(photo) => setActivePlayerItem(photo)}
          onToggleFavorite={handleToggleFavorite}
        />
      )}

      {/* Acoustic Audio Player */}
      {activePlayerItem && activePlayerItem.type === 'audio' && (
        <AcousticPlayer
          item={activePlayerItem}
          playlist={acousticItems}
          onClose={() => setActivePlayerItem(null)}
          onSelectTrack={(track) => setActivePlayerItem(track)}
        />
      )}

      {/* Spotlight Search Modal (Cmd+K) */}
      {isSearchOpen && (
        <SpotlightSearch
          items={mediaList}
          onClose={() => setIsSearchOpen(false)}
          onPlay={handlePlayMedia}
          onSelect={(item) => setDetailItem(item)}
        />
      )}

      {/* Local Media Storage Importer */}
      {isImporterOpen && (
        <LocalMediaImporter
          onClose={() => setIsImporterOpen(false)}
          onImportComplete={handleImportComplete}
          localItems={localList}
          onDeleteItem={handleDeleteLocalItem}
        />
      )}
    </div>
  );
}
export default App;
