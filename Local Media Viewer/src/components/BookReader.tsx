import React, { useState, useEffect } from 'react';
import { 
  X, 
  Bookmark, 
  BookmarkCheck, 
  BookOpen, 
  ChevronLeft, 
  ChevronRight, 
  Type, 
  Columns, 
  AlignJustify,
  ExternalLink,
  FolderSearch,
  BookMarked,
  Loader2
} from 'lucide-react';
import { MediaItem } from '../types/media';
import { haptics } from '../utils/audioHaptics';

interface BookReaderProps {
  item: MediaItem;
  onClose: () => void;
  onUpdateProgress: (id: string, progress: number, positionSeconds: number) => void;
}

type ThemeMode = 'midnight' | 'obsidian' | 'sepia' | 'alabaster';
type FontFamily = 'serif' | 'sans' | 'mono';

export const BookReader: React.FC<BookReaderProps> = ({
  item,
  onClose,
  onUpdateProgress,
}) => {
  const isPdf = Boolean(
    item.contentUrl?.toLowerCase().endsWith('.pdf') ||
    item.contentUrl?.toLowerCase().includes('/library-files/investments') ||
    item.contentUrl?.toLowerCase().includes('/library-files/p231') ||
    item.contentUrl?.toLowerCase().includes('/library-files/paca') ||
    item.contentUrl?.toLowerCase().includes('/library-files/swamp') ||
    item.contentUrl?.toLowerCase().includes('/library-files/tcm') ||
    item.contentUrl?.toLowerCase().includes('/library-files/maze') ||
    item.localPath?.toLowerCase().endsWith('.pdf') ||
    item.mimeType === 'application/pdf' ||
    item.ageRating === 'PDF'
  );

  const [nativeNotice, setNativeNotice] = useState<string>('');
  const [loadedChapters, setLoadedChapters] = useState<Array<{ id: string; title: string; content: string }>>(
    item.bookData?.chapters || []
  );
  const [isLoadingChapters, setIsLoadingChapters] = useState<boolean>(
    !isPdf && (!item.bookData?.chapters || item.bookData.chapters.length === 0)
  );

  const handleOpenNative = () => {
    haptics.playChime();
    const target = item.localPath || item.contentUrl;
    if (target) {
      fetch(`/api/fs/open?path=${encodeURIComponent(target)}`)
        .then((r) => r.json())
        .then(() => {
          setNativeNotice('Launched in macOS Preview / Apple Books');
          setTimeout(() => setNativeNotice(''), 4000);
        })
        .catch(() => {});
    }
  };

  const handleRevealFinder = () => {
    haptics.playClick();
    const target = item.localPath || item.contentUrl;
    if (target) {
      fetch(`/api/fs/reveal?path=${encodeURIComponent(target)}`)
        .then((r) => r.json())
        .then(() => {
          setNativeNotice('Revealed in macOS Finder');
          setTimeout(() => setNativeNotice(''), 4000);
        })
        .catch(() => {});
    }
  };

  // Fetch and parse full EPUB chapters dynamically
  useEffect(() => {
    if (isPdf) return;

    if (item.bookData?.chapters && item.bookData.chapters.length > 0) {
      setLoadedChapters(item.bookData.chapters);
      setIsLoadingChapters(false);
      return;
    }

    setIsLoadingChapters(true);
    const target = item.localPath || item.contentUrl || '';
    fetch(`/api/fs/epub-chapters?path=${encodeURIComponent(target)}`)
      .then((r) => r.json())
      .then((data) => {
        if (data.chapters && data.chapters.length > 0) {
          setLoadedChapters(data.chapters);
        } else if (item.description) {
          setLoadedChapters([
            {
              id: 'ch-01',
              title: item.title,
              content: item.description
            }
          ]);
        }
        setIsLoadingChapters(false);
      })
      .catch((err) => {
        console.warn('Could not parse EPUB chapters:', err);
        setIsLoadingChapters(false);
      });
  }, [item.id, item.localPath, item.contentUrl, isPdf]);

  const defaultContent = item.description || 'This book is stored on your local drive.';

  const chapters = loadedChapters.length > 0
    ? loadedChapters
    : (item.bookData?.chapters && item.bookData.chapters.length > 0)
    ? item.bookData.chapters
    : [
        {
          id: 'ch-01',
          title: item.title,
          content: defaultContent
        }
      ];

  const [currentChapterIdx, setCurrentChapterIdx] = useState(item.bookData?.currentChapter || 0);
  const [theme, setTheme] = useState<ThemeMode>('obsidian');
  const [fontFamily, setFontFamily] = useState<FontFamily>('serif');
  const [fontSize, setFontSize] = useState<number>(18);
  const [isDualSpread, setIsDualSpread] = useState<boolean>(true);
  const [showTypographyMenu, setShowTypographyMenu] = useState(false);
  const [showChapterList, setShowChapterList] = useState(false);
  const [isBookmarked, setIsBookmarked] = useState(false);

  const activeChapter = chapters[currentChapterIdx] || chapters[0];

  const getThemeClasses = () => {
    switch (theme) {
      case 'midnight':
        return 'bg-black text-zinc-200 selection:bg-zinc-800';
      case 'sepia':
        return 'bg-[#FBF0D9] text-[#382C1E] selection:bg-[#E8D6B5]';
      case 'alabaster':
        return 'bg-[#F9FAFB] text-[#111827] selection:bg-zinc-200';
      case 'obsidian':
      default:
        return 'bg-obsidian-950 text-zinc-300 selection:bg-white/10';
    }
  };

  const getFontFamilyClass = () => {
    switch (fontFamily) {
      case 'serif':
        return 'font-serif';
      case 'mono':
        return 'font-mono';
      case 'sans':
      default:
        return 'font-sans';
    }
  };

  const nextChapter = () => {
    if (currentChapterIdx < chapters.length - 1) {
      haptics.playClick();
      const nextIdx = currentChapterIdx + 1;
      setCurrentChapterIdx(nextIdx);
      const prog = (nextIdx + 1) / chapters.length;
      onUpdateProgress(item.id, prog, nextIdx);
    }
  };

  const prevChapter = () => {
    if (currentChapterIdx > 0) {
      haptics.playClick();
      const prevIdx = currentChapterIdx - 1;
      setCurrentChapterIdx(prevIdx);
      const prog = (prevIdx + 1) / chapters.length;
      onUpdateProgress(item.id, prog, prevIdx);
    }
  };

  const toggleBookmark = () => {
    haptics.playChime();
    setIsBookmarked(!isBookmarked);
  };

  // Split chapter content into paragraphs
  const paragraphs = (activeChapter.content || defaultContent).split('\n\n').filter(Boolean);
  const half = Math.ceil(paragraphs.length / 2);
  const leftCol = isDualSpread ? paragraphs.slice(0, half) : paragraphs;
  const rightCol = isDualSpread ? paragraphs.slice(half) : [];

  return (
    <div className={`fixed inset-0 z-50 flex flex-col transition-colors duration-300 ${getThemeClasses()} select-text`}>
      {/* Top Header Bar */}
      <header className="h-16 px-6 border-b border-black/10 dark:border-white/10 flex items-center justify-between flex-shrink-0 select-none">
        <div className="flex items-center space-x-3">
          <button
            onClick={() => {
              haptics.playClick();
              onClose();
            }}
            className="p-2 rounded-full hover:bg-black/5 dark:hover:bg-white/10 transition-colors"
            title="Close Book"
          >
            <X className="w-5 h-5" />
          </button>
          <div>
            <h2 className="text-sm font-bold font-sans tracking-wide truncate max-w-xs sm:max-w-md">
              {item.title}
            </h2>
            <p className="text-[11px] opacity-60 font-mono">
              {item.directorOrAuthor} • {isPdf ? 'PDF Document' : activeChapter.title}
            </p>
          </div>
        </div>

        {/* Center: Chapter Drawer Button */}
        {!isPdf && chapters.length > 1 && (
          <button
            onClick={() => {
              haptics.playClick();
              setShowChapterList(!showChapterList);
            }}
            className="hidden sm:flex items-center space-x-1.5 px-3 py-1.5 rounded-full border border-black/15 dark:border-white/15 text-xs font-mono hover:bg-black/5 dark:hover:bg-white/10 transition-colors"
          >
            <BookOpen className="w-3.5 h-3.5" />
            <span>Chapter {currentChapterIdx + 1} of {chapters.length}</span>
          </button>
        )}

        {/* Right Tools: Typography & Layout */}
        <div className="flex items-center space-x-2">
          {isPdf ? (
            <>
              <button
                onClick={handleOpenNative}
                className="flex items-center space-x-1.5 px-3 py-1.5 rounded-full bg-white/10 hover:bg-white/20 text-xs font-mono transition-colors text-white border border-white/10"
                title="Open in macOS Preview or Apple Books"
              >
                <BookMarked className="w-3.5 h-3.5 text-champagne-400" />
                <span className="hidden sm:inline">Mac Preview / Books</span>
              </button>

              <button
                onClick={handleRevealFinder}
                className="p-2 rounded-full hover:bg-black/5 dark:hover:bg-white/10 transition-colors text-zinc-300"
                title="Reveal in macOS Finder"
              >
                <FolderSearch className="w-4 h-4" />
              </button>

              <button
                onClick={() => window.open(item.contentUrl, '_blank')}
                className="p-2 rounded-full hover:bg-black/5 dark:hover:bg-white/10 transition-colors text-zinc-300"
                title="Open in Independent Tab"
              >
                <ExternalLink className="w-4 h-4" />
              </button>
            </>
          ) : (
            <>
              <button
                onClick={handleOpenNative}
                className="hidden sm:flex items-center space-x-1.5 px-2.5 py-1 rounded-full bg-white/10 hover:bg-white/20 text-xs font-mono transition-colors text-white border border-white/10"
                title="Open original file in Apple Books"
              >
                <BookMarked className="w-3.5 h-3.5 text-champagne-400" />
                <span>Apple Books</span>
              </button>

              <button
                onClick={toggleBookmark}
                className="p-2 rounded-full hover:bg-black/5 dark:hover:bg-white/10 transition-colors"
                title={isBookmarked ? 'Bookmarked' : 'Add Bookmark'}
              >
                {isBookmarked ? (
                  <BookmarkCheck className="w-5 h-5 text-champagne-500 fill-current" />
                ) : (
                  <Bookmark className="w-5 h-5" />
                )}
              </button>

              <button
                onClick={() => {
                  haptics.playClick();
                  setIsDualSpread(!isDualSpread);
                }}
                className="hidden lg:block p-2 rounded-full hover:bg-black/5 dark:hover:bg-white/10 transition-colors"
                title={isDualSpread ? 'Switch to Single Column' : 'Switch to Dual Spread'}
              >
                {isDualSpread ? <Columns className="w-5 h-5" /> : <AlignJustify className="w-5 h-5" />}
              </button>

              <button
                onClick={() => {
                  haptics.playClick();
                  setShowTypographyMenu(!showTypographyMenu);
                }}
                className="p-2 rounded-full hover:bg-black/5 dark:hover:bg-white/10 transition-colors"
                title="Typography & Appearance"
              >
                <Type className="w-5 h-5" />
              </button>
            </>
          )}
        </div>
      </header>

      {/* Mac Native Action Toast */}
      {nativeNotice && (
        <div className="absolute top-20 left-1/2 -translate-x-1/2 z-50 px-4 py-2 rounded-full bg-champagne-500 text-obsidian-950 font-mono text-xs font-bold shadow-apple-focus animate-fadeIn flex items-center space-x-2">
          <span>✓ {nativeNotice}</span>
        </div>
      )}

      {/* Chapter Drawer */}
      {showChapterList && (
        <div className="absolute top-16 left-6 z-50 w-72 rounded-2xl glass-modal p-4 border border-white/20 shadow-apple-modal">
          <div className="flex items-center justify-between pb-2 border-b border-white/10 text-xs font-bold font-mono">
            <span>CONTENTS</span>
            <button onClick={() => setShowChapterList(false)}><X className="w-3.5 h-3.5" /></button>
          </div>
          <div className="max-h-80 overflow-y-auto divide-y divide-white/5 space-y-1 pt-2">
            {chapters.map((ch, idx) => (
              <button
                key={ch.id}
                onClick={() => {
                  haptics.playClick();
                  setCurrentChapterIdx(idx);
                  setShowChapterList(false);
                }}
                className={`w-full text-left py-2 px-1 text-xs font-serif rounded transition-colors ${
                  idx === currentChapterIdx
                    ? 'text-champagne-400 font-bold bg-white/10'
                    : 'text-zinc-300 hover:text-white hover:bg-white/5'
                }`}
              >
                {ch.title}
              </button>
            ))}
          </div>
        </div>
      )}

      {/* Typography & Lighting Menu */}
      {showTypographyMenu && (
        <div className="absolute top-16 right-6 z-50 w-80 rounded-2xl glass-modal p-4 border border-white/20 shadow-apple-modal text-xs space-y-4">
          <div className="flex items-center justify-between pb-2 border-b border-white/10 font-bold font-mono">
            <span>APPEARANCE & TYPE</span>
            <button onClick={() => setShowTypographyMenu(false)}><X className="w-3.5 h-3.5" /></button>
          </div>

          {/* Theme Palette */}
          <div className="space-y-1.5">
            <span className="text-zinc-400 font-mono">Paper Tone</span>
            <div className="grid grid-cols-4 gap-2">
              <button
                onClick={() => { haptics.playClick(); setTheme('obsidian'); }}
                className={`py-2 px-1 rounded-lg border text-center font-mono text-[10px] bg-obsidian-900 text-white ${
                  theme === 'obsidian' ? 'border-champagne-400' : 'border-white/10'
                }`}
              >
                Obsidian
              </button>
              <button
                onClick={() => { haptics.playClick(); setTheme('midnight'); }}
                className={`py-2 px-1 rounded-lg border text-center font-mono text-[10px] bg-black text-zinc-300 ${
                  theme === 'midnight' ? 'border-champagne-400' : 'border-white/10'
                }`}
              >
                Midnight
              </button>
              <button
                onClick={() => { haptics.playClick(); setTheme('sepia'); }}
                className={`py-2 px-1 rounded-lg border text-center font-mono text-[10px] bg-[#FBF0D9] text-[#382C1E] ${
                  theme === 'sepia' ? 'border-amber-700' : 'border-black/10'
                }`}
              >
                Sepia
              </button>
              <button
                onClick={() => { haptics.playClick(); setTheme('alabaster'); }}
                className={`py-2 px-1 rounded-lg border text-center font-mono text-[10px] bg-white text-black ${
                  theme === 'alabaster' ? 'border-zinc-800' : 'border-black/10'
                }`}
              >
                Day
              </button>
            </div>
          </div>

          {/* Font Family Selector */}
          <div className="space-y-1.5">
            <span className="text-zinc-400 font-mono">Typeface</span>
            <div className="grid grid-cols-3 gap-2">
              <button
                onClick={() => { haptics.playClick(); setFontFamily('serif'); }}
                className={`py-1.5 rounded-lg border font-serif text-sm text-center ${
                  fontFamily === 'serif' ? 'border-champagne-400 bg-white/10' : 'border-white/10'
                }`}
              >
                New York
              </button>
              <button
                onClick={() => { haptics.playClick(); setFontFamily('sans'); }}
                className={`py-1.5 rounded-lg border font-sans text-xs text-center ${
                  fontFamily === 'sans' ? 'border-champagne-400 bg-white/10' : 'border-white/10'
                }`}
              >
                SF Pro
              </button>
              <button
                onClick={() => { haptics.playClick(); setFontFamily('mono'); }}
                className={`py-1.5 rounded-lg border font-mono text-xs text-center ${
                  fontFamily === 'mono' ? 'border-champagne-400 bg-white/10' : 'border-white/10'
                }`}
              >
                Menlo
              </button>
            </div>
          </div>

          {/* Font Size Stepper */}
          <div className="space-y-1.5">
            <div className="flex justify-between text-zinc-400 font-mono">
              <span>Text Scale</span>
              <span>{fontSize}px</span>
            </div>
            <div className="flex items-center space-x-3">
              <button
                onClick={() => setFontSize(Math.max(14, fontSize - 1))}
                className="px-3 py-1 rounded bg-white/10 hover:bg-white/20 font-bold"
              >
                A-
              </button>
              <input
                type="range"
                min={14}
                max={26}
                value={fontSize}
                onChange={(e) => setFontSize(parseInt(e.target.value))}
                className="w-full accent-champagne-400"
              />
              <button
                onClick={() => setFontSize(Math.min(26, fontSize + 1))}
                className="px-3 py-1 rounded bg-white/10 hover:bg-white/20 font-bold"
              >
                A+
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Main Reading Canvas */}
      <main className={`flex-1 flex justify-center ${isPdf ? 'overflow-hidden p-2 sm:p-4' : 'overflow-y-auto px-6 sm:px-12 py-8'}`}>
        {isLoadingChapters ? (
          <div className="flex flex-col items-center justify-center my-auto space-y-4">
            <Loader2 className="w-10 h-10 text-champagne-400 animate-spin" />
            <p className="text-xs font-mono text-zinc-400 tracking-wider">
              Rendering Book Typography & Chapters...
            </p>
          </div>
        ) : isPdf ? (
          <div className="w-full h-full flex flex-col rounded-2xl overflow-hidden shadow-2xl border border-white/15 bg-[#1C1C1E]">
            {/* Embedded Apple-style PDF Titlebar */}
            <div className="h-10 px-4 bg-obsidian-900 border-b border-white/10 flex items-center justify-between text-xs font-mono text-zinc-400 select-none">
              <div className="flex items-center space-x-2">
                <span className="w-2.5 h-2.5 rounded-full bg-emerald-500/80 inline-block" />
                <span className="text-zinc-200 font-sans font-medium text-xs truncate max-w-sm">
                  {item.title}
                </span>
                {item.fileSizeFormatted && (
                  <span className="text-[10px] px-2 py-0.5 rounded bg-white/5 border border-white/10 text-zinc-400">
                    {item.fileSizeFormatted}
                  </span>
                )}
                {item.bookData?.totalPages && (
                  <span className="text-[10px] px-2 py-0.5 rounded bg-champagne-500/10 border border-champagne-500/20 text-champagne-400">
                    {item.bookData.totalPages} Pages
                  </span>
                )}
              </div>
              <div className="flex items-center space-x-2">
                <button
                  onClick={handleOpenNative}
                  className="hover:text-white transition-colors flex items-center space-x-1"
                  title="Open directly in Preview / Apple Books"
                >
                  <BookMarked className="w-3 h-3 text-champagne-400" />
                  <span className="text-[10px]">Open in Mac App</span>
                </button>
              </div>
            </div>

            {/* Native Browser PDF Canvas (interactive scroll, zoom, thumbnails, text selection) */}
            <iframe
              src={item.contentUrl}
              title={item.title}
              className="w-full h-full flex-1 border-none bg-zinc-900"
            />
          </div>
        ) : (
          <div className={`w-full max-w-5xl ${getFontFamilyClass()}`}>
            <div className="text-center mb-10 pb-6 border-b border-current opacity-20">
              <p className="text-xs font-mono uppercase tracking-widest opacity-70 mb-1">
                {item.directorOrAuthor}
              </p>
              <h1 className="text-2xl sm:text-3xl font-bold tracking-tight">
                {activeChapter.title}
              </h1>
            </div>

            {isDualSpread ? (
              <div className="grid grid-cols-1 lg:grid-cols-2 gap-12 sm:gap-16 leading-relaxed">
                <div className="space-y-6 text-justify" style={{ fontSize: `${fontSize}px`, lineHeight: 1.75 }}>
                  {leftCol.map((para, i) => (
                    <p key={i} className="indent-6 first:indent-0">
                      {para}
                    </p>
                  ))}
                </div>
                <div className="space-y-6 text-justify" style={{ fontSize: `${fontSize}px`, lineHeight: 1.75 }}>
                  {rightCol.map((para, i) => (
                    <p key={i} className="indent-6">
                      {para}
                    </p>
                  ))}
                </div>
              </div>
            ) : (
              <div className="max-w-2xl mx-auto space-y-6 text-justify leading-relaxed" style={{ fontSize: `${fontSize}px`, lineHeight: 1.8 }}>
                {paragraphs.map((para, i) => (
                  <p key={i} className="indent-8 first:indent-0">
                    {para}
                  </p>
                ))}
              </div>
            )}
          </div>
        )}
      </main>

      {/* Bottom Reading Status & Navigation */}
      {!isPdf && (
        <footer className="h-14 px-6 border-t border-black/10 dark:border-white/10 flex items-center justify-between flex-shrink-0 select-none text-xs font-mono">
          <button
            onClick={prevChapter}
            disabled={currentChapterIdx === 0}
            className={`flex items-center space-x-1.5 px-3 py-1 rounded-full transition-colors ${
              currentChapterIdx === 0 ? 'opacity-30 cursor-not-allowed' : 'hover:bg-black/5 dark:hover:bg-white/10'
            }`}
          >
            <ChevronLeft className="w-4 h-4" />
            <span>Previous Chapter</span>
          </button>

          <span className="opacity-60 hidden sm:inline">
            {Math.round(((currentChapterIdx + 1) / chapters.length) * 100)}% Completed
          </span>

          <button
            onClick={nextChapter}
            disabled={currentChapterIdx === chapters.length - 1}
            className={`flex items-center space-x-1.5 px-3 py-1 rounded-full transition-colors ${
              currentChapterIdx === chapters.length - 1 ? 'opacity-30 cursor-not-allowed' : 'hover:bg-black/5 dark:hover:bg-white/10'
            }`}
          >
            <span>Next Chapter</span>
            <ChevronRight className="w-4 h-4" />
          </button>
        </footer>
      )}
    </div>
  );
};
