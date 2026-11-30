import React, { useState } from 'react';
import { 
  Film, 
  Tv, 
  BookOpen, 
  Image as ImageIcon, 
  Music, 
  Search, 
  Bookmark, 
  HardDrive, 
  Volume2, 
  VolumeX, 
  SlidersHorizontal,
  FolderPlus
} from 'lucide-react';
import { haptics } from '../utils/audioHaptics';

interface NavbarProps {
  activeTab: string;
  setActiveTab: (tab: string) => void;
  watchlistCount: number;
  localMediaCount: number;
  onOpenSearch: () => void;
  onOpenImporter: () => void;
}

export const Navbar: React.FC<NavbarProps> = ({
  activeTab,
  setActiveTab,
  watchlistCount,
  localMediaCount,
  onOpenSearch,
  onOpenImporter,
}) => {
  const [isMuted, setIsMuted] = useState(haptics.getMuted());
  const [showProfileMenu, setShowProfileMenu] = useState(false);

  const toggleSound = () => {
    const muted = haptics.toggleMute();
    setIsMuted(muted);
  };

  const navItems = [
    { id: 'all', label: 'Home', icon: SlidersHorizontal },
    { id: 'cinema', label: 'Movies', icon: Film },
    { id: 'television', label: 'TV Shows', icon: Tv },
    { id: 'library', label: 'Books', icon: BookOpen },
    { id: 'exhibition', label: 'Photos', icon: ImageIcon },
    { id: 'acoustics', label: 'Music', icon: Music },
  ];

  return (
    <header className="sticky top-0 z-40 w-full glass-header transition-all duration-300">
      <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 h-18 flex items-center justify-between">
        {/* Brand Identity */}
        <div className="flex items-center space-x-8">
          <button
            onClick={() => {
              haptics.playClick();
              setActiveTab('all');
            }}
            className="group flex items-center space-x-2.5 focus:outline-none text-left"
          >
            <div className="w-8 h-8 rounded-lg bg-gradient-to-br from-zinc-700 to-zinc-900 border border-white/15 flex items-center justify-center shadow-md group-hover:border-champagne-500/50 transition-colors">
              <div className="w-2.5 h-2.5 rounded-full bg-champagne-400 group-hover:scale-110 transition-transform" />
            </div>
            <div className="flex flex-col">
              <span className="text-sm font-bold tracking-wider text-white uppercase font-sans">
                MEDIA VIEWER
              </span>
              <span className="text-[10px] text-zinc-400 font-mono tracking-wider -mt-0.5">
                LOCAL ARCHIVE
              </span>
            </div>
          </button>

          {/* Navigation Items (Disney+ style pill tabs) */}
          <nav className="hidden md:flex items-center space-x-1">
            {navItems.map((item) => {
              const Icon = item.icon;
              const isActive = activeTab === item.id;
              return (
                <button
                  key={item.id}
                  onClick={() => {
                    haptics.playClick();
                    setActiveTab(item.id);
                  }}
                  className={`flex items-center space-x-2 px-3.5 py-1.5 rounded-full text-xs font-medium tracking-wide transition-all ${
                    isActive
                      ? 'bg-white/12 text-white shadow-specular border border-white/15'
                      : 'text-zinc-400 hover:text-white hover:bg-white/5'
                  }`}
                >
                  <Icon className={`w-3.5 h-3.5 ${isActive ? 'text-champagne-400' : 'text-zinc-400'}`} />
                  <span>{item.label}</span>
                </button>
              );
            })}
          </nav>
        </div>

        {/* Right Action Tools */}
        <div className="flex items-center space-x-3">
          {/* Spotlight Search Button */}
          <button
            onClick={() => {
              haptics.playClick();
              onOpenSearch();
            }}
            className="flex items-center space-x-2 px-3 py-1.5 rounded-full bg-white/5 border border-white/10 text-zinc-300 hover:text-white hover:bg-white/10 text-xs transition-colors"
            title="Spotlight Search (Cmd+K)"
          >
            <Search className="w-3.5 h-3.5 text-zinc-400" />
            <span className="hidden sm:inline">Search</span>
            <kbd className="hidden lg:inline text-[9px] font-mono px-1.5 py-0.5 rounded bg-white/10 text-zinc-400">
              ⌘K
            </kbd>
          </button>

          {/* Watchlist */}
          <button
            onClick={() => {
              haptics.playClick();
              setActiveTab('watchlist');
            }}
            className={`relative p-2 rounded-full transition-colors ${
              activeTab === 'watchlist'
                ? 'bg-white/15 text-white'
                : 'text-zinc-400 hover:text-white hover:bg-white/5'
            }`}
            title="My Watchlist"
          >
            <Bookmark className="w-4 h-4" />
            {watchlistCount > 0 && (
              <span className="absolute -top-0.5 -right-0.5 w-4 h-4 rounded-full bg-champagne-500 text-obsidian-950 font-bold text-[9px] flex items-center justify-center">
                {watchlistCount}
              </span>
            )}
          </button>

          {/* Connect Local Media / Import */}
          <button
            onClick={() => {
              haptics.playClick();
              onOpenImporter();
            }}
            className="flex items-center space-x-2 px-3.5 py-1.5 rounded-full bg-gradient-to-r from-zinc-800 to-zinc-900 border border-champagne-500/30 text-smoke-100 hover:border-champagne-400 text-xs font-medium shadow-sm transition-all"
            title="Add Local Media Folder"
          >
            <FolderPlus className="w-3.5 h-3.5 text-champagne-400" />
            <span className="hidden sm:inline">Connect Storage</span>
            {localMediaCount > 0 && (
              <span className="px-1.5 py-0.2 rounded-full bg-champagne-500/20 text-champagne-400 text-[10px] font-mono font-semibold">
                {localMediaCount}
              </span>
            )}
          </button>

          {/* Sound Physics Toggle */}
          <button
            onClick={toggleSound}
            className="p-2 rounded-full text-zinc-400 hover:text-white hover:bg-white/5 transition-colors"
            title={isMuted ? 'Enable Audio Haptics' : 'Mute Audio Haptics'}
          >
            {isMuted ? <VolumeX className="w-4 h-4" /> : <Volume2 className="w-4 h-4 text-champagne-400/80" />}
          </button>

          {/* Profile Switcher */}
          <div className="relative">
            <button
              onClick={() => {
                haptics.playClick();
                setShowProfileMenu(!showProfileMenu);
              }}
              className="flex items-center space-x-2 p-1 rounded-full border border-white/15 hover:border-champagne-500/50 transition-colors"
            >
              <div className="w-7 h-7 rounded-full bg-gradient-to-br from-champagne-600 to-amber-800 text-white font-semibold text-xs flex items-center justify-center shadow-inner">
                TC
              </div>
            </button>

            {showProfileMenu && (
              <div className="absolute right-0 mt-2 w-56 rounded-2xl glass-modal p-2 shadow-apple-modal z-50 text-xs">
                <div className="px-3 py-2 border-b border-white/10">
                  <p className="font-semibold text-white">Tyler Celotta</p>
                  <p className="text-[10px] text-zinc-400 font-mono">Local Media</p>
                </div>
                <div className="py-1">
                  <button
                    onClick={() => {
                      haptics.playClick();
                      setShowProfileMenu(false);
                      onOpenImporter();
                    }}
                    className="w-full text-left px-3 py-2 rounded-lg text-zinc-300 hover:text-white hover:bg-white/10 flex items-center space-x-2"
                  >
                    <HardDrive className="w-3.5 h-3.5 text-champagne-400" />
                    <span>Manage Local Drives</span>
                  </button>
                  <button
                    onClick={() => {
                      haptics.playClick();
                      setShowProfileMenu(false);
                      setActiveTab('watchlist');
                    }}
                    className="w-full text-left px-3 py-2 rounded-lg text-zinc-300 hover:text-white hover:bg-white/10 flex items-center space-x-2"
                  >
                    <Bookmark className="w-3.5 h-3.5 text-champagne-400" />
                    <span>Saved Queue</span>
                  </button>
                </div>
                <div className="pt-1 border-t border-white/10 px-3 py-1.5 text-[10px] text-zinc-500 font-mono">
                  Local Media Viewer • macOS
                </div>
              </div>
            )}
          </div>
        </div>
      </div>
    </header>
  );
};
