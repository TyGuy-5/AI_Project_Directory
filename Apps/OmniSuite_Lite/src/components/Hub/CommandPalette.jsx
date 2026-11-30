import React, { useState, useEffect } from 'react';
import {
  Search, FileText, FileSpreadsheet, Presentation,
  BookOpen, Image, PenTool, Film, FileCheck, Mic,
  Moon, Sun, Plus, X
} from 'lucide-react';

export default function CommandPalette({ isOpen, onClose, onSelectApp, toggleTheme, isDark }) {
  const [query, setQuery] = useState('');

  const commands = [
    { id: 'word', name: 'Open LiteDoc (Word Alternative)', icon: FileText, category: 'Office' },
    { id: 'excel', name: 'Open LiteSheet (Excel Alternative)', icon: FileSpreadsheet, category: 'Office' },
    { id: 'powerpoint', name: 'Open LiteSlides (PowerPoint Alternative)', icon: Presentation, category: 'Office' },
    { id: 'notes', name: 'Open LiteNotes (OneNote Alternative)', icon: BookOpen, category: 'Office' },
    { id: 'photoshop', name: 'Open LitePhoto (Photoshop Alternative)', icon: Image, category: 'Creative' },
    { id: 'illustrator', name: 'Open LiteVector (Illustrator Alternative)', icon: PenTool, category: 'Creative' },
    { id: 'premiere', name: 'Open LiteCut (Premiere Alternative)', icon: Film, category: 'Creative' },
    { id: 'acrobat', name: 'Open LitePDF (Acrobat Alternative)', icon: FileCheck, category: 'Creative' },
    { id: 'audio', name: 'Open LiteAudio (Audition Alternative)', icon: Mic, category: 'Creative' },
    { id: 'toggle-theme', name: `Toggle ${isDark ? 'Light' : 'Dark'} Mode`, icon: isDark ? Sun : Moon, category: 'System', action: toggleTheme }
  ];

  const filtered = commands.filter(c =>
    c.name.toLowerCase().includes(query.toLowerCase()) ||
    c.category.toLowerCase().includes(query.toLowerCase())
  );

  useEffect(() => {
    const handleKeyDown = (e) => {
      if ((e.metaKey || e.ctrlKey) && e.key === 'k') {
        e.preventDefault();
        onClose(!isOpen);
      }
      if (e.key === 'Escape' && isOpen) {
        onClose(false);
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [isOpen, onClose]);

  if (!isOpen) return null;

  return (
    <div className="fixed inset-0 z-50 flex items-start justify-center pt-20 bg-black/60 backdrop-blur-sm p-4 animate-fade-in">
      <div className="bg-white dark:bg-slate-800 rounded-xl max-w-lg w-full shadow-2xl border border-slate-200 dark:border-slate-700 overflow-hidden flex flex-col">
        <div className="flex items-center px-4 py-3 border-b border-slate-200 dark:border-slate-700">
          <Search className="w-5 h-5 text-slate-400 mr-3" />
          <input
            type="text"
            autoFocus
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Search apps, actions, or press Esc to exit..."
            className="w-full bg-transparent outline-none text-slate-800 dark:text-slate-100 text-sm placeholder:text-slate-400"
          />
          <button onClick={() => onClose(false)} className="text-slate-400 hover:text-slate-600">
            <X className="w-4 h-4" />
          </button>
        </div>

        <div className="max-h-80 overflow-y-auto p-2 space-y-1">
          {filtered.length === 0 ? (
            <div className="p-4 text-center text-xs text-slate-400">No matching commands found.</div>
          ) : (
            filtered.map((cmd) => {
              const Icon = cmd.icon;
              return (
                <div
                  key={cmd.id}
                  onClick={() => {
                    if (cmd.action) cmd.action();
                    else onSelectApp(cmd.id);
                    onClose(false);
                  }}
                  className="flex items-center justify-between p-2.5 rounded-lg hover:bg-slate-100 dark:hover:bg-slate-700/60 cursor-pointer text-xs transition-colors"
                >
                  <div className="flex items-center gap-3">
                    <div className="p-1.5 rounded-md bg-slate-100 dark:bg-slate-700 text-slate-700 dark:text-slate-300">
                      <Icon className="w-4 h-4" />
                    </div>
                    <span className="font-medium text-slate-800 dark:text-slate-200">{cmd.name}</span>
                  </div>
                  <span className="text-[10px] uppercase font-mono px-2 py-0.5 rounded bg-slate-200 dark:bg-slate-700 text-slate-600 dark:text-slate-400">
                    {cmd.category}
                  </span>
                </div>
              );
            })
          )}
        </div>

        <div className="px-4 py-2 bg-slate-50 dark:bg-slate-800/80 border-t border-slate-200 dark:border-slate-700 text-[11px] text-slate-400 flex items-center justify-between">
          <span>Tip: Press <strong>Cmd+K</strong> or <strong>Ctrl+K</strong> anytime to summon</span>
          <span>OmniSuite v1.0</span>
        </div>
      </div>
    </div>
  );
}
