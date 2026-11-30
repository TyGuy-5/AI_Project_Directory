import React, { useState, useEffect, useRef } from 'react';
import { 
  X, 
  UploadCloud, 
  HardDrive, 
  FileVideo, 
  FileAudio, 
  FileText, 
  Image as ImageIcon, 
  Trash2, 
  FolderCheck, 
  FolderSearch, 
  ArrowRight,
  Loader2,
  Check
} from 'lucide-react';
import { LocalMediaVault } from '../services/localMediaService';
import { MediaItem } from '../types/media';
import { haptics } from '../utils/audioHaptics';

interface LocalMediaImporterProps {
  onClose: () => void;
  onImportComplete: (newItems: MediaItem[]) => void;
  localItems: MediaItem[];
  onDeleteItem: (id: string) => void;
}

export const LocalMediaImporter: React.FC<LocalMediaImporterProps> = ({
  onClose,
  onImportComplete,
  localItems,
  onDeleteItem,
}) => {
  const [activeTab, setActiveTab] = useState<'quick' | 'path' | 'drop'>('quick');
  const [isProcessing, setIsProcessing] = useState(false);
  const [progressInfo, setProgressInfo] = useState<{ current: number; total: number; filename: string } | null>(null);
  const [statusMessage, setStatusMessage] = useState<string>('');
  const [isDragging, setIsDragging] = useState(false);
  const [customPath, setCustomPath] = useState('');
  const [quickFolders, setQuickFolders] = useState<{ name: string; path: string; exists: boolean; isFeatured?: boolean }[]>([]);

  const fileInputRef = useRef<HTMLInputElement | null>(null);

  // Load quick access folders on Mac from local server
  useEffect(() => {
    LocalMediaVault.getQuickFolders().then((folders) => {
      if (folders && folders.length > 0) {
        setQuickFolders(folders);
      }
    });
  }, []);

  // Scan a Mac directory via local server
  const handleScanDirectory = async (dirPath: string) => {
    haptics.playClick();
    setIsProcessing(true);
    setStatusMessage(`Scanning ${dirPath}...`);
    try {
      const items = await LocalMediaVault.scanServerDirectory(dirPath);
      setIsProcessing(false);
      setStatusMessage('');
      if (items.length > 0) {
        haptics.playChime();
        onImportComplete(items);
      } else {
        alert(`No supported video, audio, book, or photo files found in ${dirPath}.`);
      }
    } catch (err) {
      setIsProcessing(false);
      setStatusMessage('');
      console.warn('Failed to scan', err);
    }
  };

  // Browser File Input or Folder Picker
  const handleFileInputChange = async (e: React.ChangeEvent<HTMLInputElement>) => {
    if (!e.target.files?.length) return;
    setIsProcessing(true);
    const files = Array.from(e.target.files);

    const imported = await LocalMediaVault.processFiles(files, (current, total, filename) => {
      setProgressInfo({ current, total, filename });
    });

    setIsProcessing(false);
    setProgressInfo(null);
    haptics.playChime();
    onImportComplete(imported);
  };

  // Drag and Drop
  const handleDragOver = (e: React.DragEvent) => {
    e.preventDefault();
    setIsDragging(true);
  };

  const handleDragLeave = () => {
    setIsDragging(false);
  };

  const handleDrop = async (e: React.DragEvent) => {
    e.preventDefault();
    setIsDragging(false);
    if (!e.dataTransfer.files?.length) return;

    setIsProcessing(true);
    const files = Array.from(e.dataTransfer.files);

    const imported = await LocalMediaVault.processFiles(files, (current, total, filename) => {
      setProgressInfo({ current, total, filename });
    });

    setIsProcessing(false);
    setProgressInfo(null);
    haptics.playChime();
    onImportComplete(imported);
  };

  return (
    <div className="fixed inset-0 z-50 bg-black/85 backdrop-blur-md flex items-center justify-center p-4 sm:p-6 select-none animate-fadeIn">
      <div className="relative w-full max-w-2xl rounded-2xl glass-modal border border-white/20 shadow-apple-modal overflow-hidden p-6 sm:p-8 space-y-6">
        {/* Hidden Fallback Input */}
        <input
          ref={fileInputRef}
          type="file"
          // @ts-ignore
          webkitdirectory="true"
          directory="true"
          multiple
          className="hidden"
          onChange={handleFileInputChange}
        />

        {/* Modal Header */}
        <div className="flex items-center justify-between pb-4 border-b border-white/10">
          <div className="flex items-center space-x-3">
            <div className="w-10 h-10 rounded-xl bg-champagne-500/15 border border-champagne-500/30 flex items-center justify-center">
              <HardDrive className="w-5 h-5 text-champagne-400" />
            </div>
            <div>
              <h2 className="text-lg font-bold text-white font-sans">Connect Local Media & Drives</h2>
              <p className="text-xs text-zinc-400 font-mono">
                Index movies, music, books, and photos with native HTTP range streaming
              </p>
            </div>
          </div>

          <button
            onClick={() => {
              haptics.playClick();
              onClose();
            }}
            className="p-2 rounded-full glass-button text-white hover:bg-white/20"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* Mode Selector Tabs */}
        <div className="flex items-center space-x-2 border-b border-white/10 pb-2 text-xs font-mono">
          <button
            onClick={() => { haptics.playClick(); setActiveTab('quick'); }}
            className={`px-3 py-1.5 rounded-lg transition-colors ${
              activeTab === 'quick' ? 'bg-champagne-500 text-obsidian-950 font-bold' : 'text-zinc-400 hover:text-white'
            }`}
          >
            Quick Mac Folders
          </button>
          <button
            onClick={() => { haptics.playClick(); setActiveTab('path'); }}
            className={`px-3 py-1.5 rounded-lg transition-colors ${
              activeTab === 'path' ? 'bg-champagne-500 text-obsidian-950 font-bold' : 'text-zinc-400 hover:text-white'
            }`}
          >
            Custom Folder Path
          </button>
          <button
            onClick={() => { haptics.playClick(); setActiveTab('drop'); }}
            className={`px-3 py-1.5 rounded-lg transition-colors ${
              activeTab === 'drop' ? 'bg-champagne-500 text-obsidian-950 font-bold' : 'text-zinc-400 hover:text-white'
            }`}
          >
            Drag & Drop Files
          </button>
        </div>

        {/* TAB 1: Quick Mac Folders */}
        {activeTab === 'quick' && (
          <div className="space-y-3">
            <p className="text-xs text-zinc-300 font-sans">
              Select any system directory on your Mac to automatically index and enable seamless local streaming:
            </p>
            <div className="grid grid-cols-2 sm:grid-cols-3 gap-2.5">
              {(quickFolders.length > 0 ? quickFolders : [
                { name: 'Movies', path: '~/Movies', exists: true },
                { name: 'Downloads', path: '~/Downloads', exists: true },
                { name: 'Pictures', path: '~/Pictures', exists: true },
                { name: 'Music', path: '~/Music', exists: true },
                { name: 'Desktop', path: '~/Desktop', exists: true },
              ]).map((folder) => {
                const isFeatured = (folder as any).isFeatured;
                return (
                  <button
                    key={folder.name}
                    disabled={isProcessing}
                    onClick={() => handleScanDirectory(folder.path)}
                    className={`flex items-center justify-between p-3.5 rounded-xl transition-all text-left group ${
                      isFeatured
                        ? 'col-span-2 sm:col-span-3 bg-champagne-500/10 hover:bg-champagne-500/15 border border-champagne-500/35 hover:border-champagne-400 shadow-apple-card'
                        : 'bg-white/5 hover:bg-white/10 border border-white/10 hover:border-champagne-400/50'
                    }`}
                  >
                    <div className="min-w-0 pr-2">
                      <div className="flex items-center space-x-2">
                        <p className={`text-xs font-semibold font-sans truncate ${isFeatured ? 'text-champagne-300' : 'text-white group-hover:text-champagne-400'}`}>
                          {folder.name}
                        </p>
                        {isFeatured && (
                          <span className="px-2 py-0.5 rounded-full bg-champagne-500/20 text-champagne-400 font-mono text-[9px] uppercase tracking-wider">
                            3 Books Available
                          </span>
                        )}
                      </div>
                      <p className="text-[10px] text-zinc-500 font-mono truncate mt-0.5">
                        {folder.path}
                      </p>
                    </div>
                    <FolderCheck className={`w-4 h-4 flex-shrink-0 ${isFeatured ? 'text-champagne-400' : 'text-zinc-500 group-hover:text-champagne-400'}`} />
                  </button>
                );
              })}
            </div>
          </div>
        )}

        {/* TAB 2: Custom Directory Path */}
        {activeTab === 'path' && (
          <div className="space-y-3">
            <p className="text-xs text-zinc-300 font-sans">
              Enter the full path of any directory or external drive on your Mac (e.g. <code className="text-champagne-400">/Volumes/ExternalDrive/Movies</code>):
            </p>
            <div className="flex items-center space-x-2">
              <input
                type="text"
                value={customPath}
                onChange={(e) => setCustomPath(e.target.value)}
                placeholder="/Users/tylercelotta/Movies"
                className="flex-1 bg-black/40 border border-white/15 rounded-xl px-4 py-2.5 text-xs text-white placeholder-zinc-500 font-mono focus:outline-none focus:border-champagne-400"
              />
              <button
                disabled={!customPath.trim() || isProcessing}
                onClick={() => handleScanDirectory(customPath.trim())}
                className="px-5 py-2.5 rounded-xl bg-champagne-500 hover:bg-champagne-400 text-obsidian-950 font-bold text-xs flex items-center space-x-1.5 transition-transform hover:scale-105 disabled:opacity-40"
              >
                <span>Index</span>
                <ArrowRight className="w-3.5 h-3.5" />
              </button>
            </div>
          </div>
        )}

        {/* TAB 3: Drag & Drop Files */}
        {activeTab === 'drop' && (
          <div
            onDragOver={handleDragOver}
            onDragLeave={handleDragLeave}
            onDrop={handleDrop}
            onClick={() => fileInputRef.current?.click()}
            className={`border-2 border-dashed rounded-2xl p-8 text-center transition-all flex flex-col items-center justify-center space-y-3 cursor-pointer ${
              isDragging ? 'border-champagne-400 bg-champagne-500/10 scale-[1.01]' : 'border-white/15 hover:border-white/30 bg-white/5'
            }`}
          >
            <div className="w-12 h-12 rounded-full bg-white/10 flex items-center justify-center text-champagne-400">
              <UploadCloud className="w-6 h-6" />
            </div>
            <div>
              <p className="text-sm font-semibold text-white">
                Drag Files or Click to Browse Local Files
              </p>
              <p className="text-xs text-zinc-400 mt-1">
                MP4, MOV, WebM, FLAC, MP3, PDF, TXT, EPUB, JPG, PNG
              </p>
            </div>
          </div>
        )}

        {/* Status or Progress */}
        {isProcessing && (
          <div className="p-4 rounded-xl bg-white/5 border border-white/10 space-y-2 font-mono text-xs">
            <div className="flex items-center space-x-2 text-champagne-400 font-semibold">
              <Loader2 className="w-4 h-4 animate-spin" />
              <span>{statusMessage || 'Processing Local Files...'}</span>
            </div>
            {progressInfo && (
              <>
                <div className="flex justify-between text-zinc-400 text-[11px]">
                  <span className="truncate pr-4">{progressInfo.filename}</span>
                  <span>{progressInfo.current} / {progressInfo.total}</span>
                </div>
                <div className="w-full h-1.5 rounded-full bg-white/10 overflow-hidden">
                  <div
                    className="h-full bg-champagne-400 transition-all duration-150"
                    style={{ width: `${(progressInfo.current / progressInfo.total) * 100}%` }}
                  />
                </div>
              </>
            )}
          </div>
        )}

        {/* Indexed Media List */}
        <div className="space-y-2">
          <div className="flex items-center justify-between text-xs font-mono text-zinc-400">
            <span>INDEXED STORAGE VOLUMES ({localItems.length})</span>
            {localItems.length > 0 && <span className="text-champagne-400">Streaming Active</span>}
          </div>

          <div className="max-h-40 overflow-y-auto space-y-1.5 divide-y divide-white/5 pr-1">
            {localItems.length === 0 ? (
              <p className="text-xs text-zinc-500 font-mono text-center py-4">
                No local media connected yet. Click any Mac folder above to index files.
              </p>
            ) : (
              localItems.map((item) => (
                <div
                  key={item.id}
                  className="pt-2 flex items-center justify-between text-xs text-zinc-300"
                >
                  <div className="flex items-center space-x-2.5 truncate">
                    {item.type === 'movie' && <FileVideo className="w-4 h-4 text-champagne-400 flex-shrink-0" />}
                    {item.type === 'audio' && <FileAudio className="w-4 h-4 text-emerald-400 flex-shrink-0" />}
                    {item.type === 'book' && <FileText className="w-4 h-4 text-amber-400 flex-shrink-0" />}
                    {item.type === 'photo' && <ImageIcon className="w-4 h-4 text-blue-400 flex-shrink-0" />}
                    <span className="truncate font-sans font-medium">{item.title}</span>
                  </div>
                  <div className="flex items-center space-x-3 flex-shrink-0 font-mono text-[11px]">
                    <span className="text-zinc-500">{item.duration}</span>
                    <button
                      onClick={() => onDeleteItem(item.id)}
                      className="text-zinc-500 hover:text-red-400 p-1"
                      title="Remove from vault"
                    >
                      <Trash2 className="w-3.5 h-3.5" />
                    </button>
                  </div>
                </div>
              ))
            )}
          </div>
        </div>
      </div>
    </div>
  );
};
