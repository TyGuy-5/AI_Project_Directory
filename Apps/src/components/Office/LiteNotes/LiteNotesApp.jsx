import React, { useState } from 'react';
import {
  BookOpen, Plus, Trash2, Search, Pin, CheckSquare,
  FileText, Download, Printer, Save, Sparkles, Folder,
  Tag, Clock, Code, List, Sigma, Eye, Edit3
} from 'lucide-react';
import katex from 'katex';

const INITIAL_NOTES = [
  {
    id: 'note-1',
    section: 'Mathematics & Algorithms',
    title: 'LaTeX Formulations & Gradient Bounds',
    pinned: true,
    tags: ['Math', 'LaTeX'],
    updatedAt: '2026-10-16 22:50',
    content: `# LaTeX Formulations & Gradient Bounds

## 📐 Optimization Formulation
Stochastic gradient descent with momentum satisfies the following second-order differential approximation:

$$
\\frac{d^2 x}{dt^2} + \\gamma \\frac{dx}{dt} + \\nabla f(x) = 0
$$

Where the kinetic potential energy landscape is governed by the Hamiltonian:

$$
H(x, p) = \\frac{1}{2m} p^2 + V(x)
$$

### Key Identities:
- Normal distribution: $f(x) = \\frac{1}{\\sigma \\sqrt{2\\pi}} e^{-\\frac{1}{2}\\left(\\frac{x - \\mu}{\\sigma}\\right)^2}$
- Euler identity: $e^{i\\pi} + 1 = 0$
- Quadratic formula: $x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}$`
  },
  {
    id: 'note-2',
    section: 'Work & Strategy',
    title: 'OmniSuite Architecture Roadmap',
    pinned: false,
    tags: ['Architecture', 'High Priority'],
    updatedAt: '2026-10-16 22:45',
    content: `# OmniSuite Architecture Roadmap

## 🎯 Executive Vision
To deliver a desktop-class suite of Office and Creative applications running purely within the browser at 60fps with zero network dependencies.

### Key Milestones:
- [x] Client-side Formula Calculation Engine
- [x] Multi-layer Canvas Drawing with Blend Modes
- [x] Interactive SVG Vector Editor with Bézier Curves
- [x] Video Track Timeline with Split & Trimming
- [x] Digital Signature & PDF Verification
- [x] Native KaTeX LaTeX Math Typography Rendering
- [ ] Cross-device peer-to-peer sync via WebRTC`
  },
  {
    id: 'note-3',
    section: 'Daily Scratchpad',
    title: 'Meeting Notes: Q4 Deliverables',
    pinned: false,
    tags: ['Meetings'],
    updatedAt: '2026-10-16 18:30',
    content: `## Meeting Notes with Engineering
**Attendees:** Tyler C., Lead Architect, Core Team

### Action Items:
- [x] Finalize zero-latency canvas rendering pipeline
- [x] Verify offline local storage persistence
- [x] Add LaTeX mathematical rendering across docs & notes

### Notes:
- Cold boot startup latency remains under 300ms.
- 100% offline-ready with local storage serialization.`
  }
];

export default function LiteNotesApp({ activeProject, onSaveProject }) {
  const [notes, setNotes] = useState(activeProject?.data?.notes || INITIAL_NOTES);
  const [selectedNoteId, setSelectedNoteId] = useState(notes[0]?.id || 'note-1');
  const [searchQuery, setSearchQuery] = useState('');
  const [selectedSection, setSelectedSection] = useState('All');
  const [isPreviewMode, setIsPreviewMode] = useState(false);
  const [savedNotification, setSavedNotification] = useState(false);

  const sections = ['All', ...new Set(notes.map(n => n.section))];
  const activeNote = notes.find(n => n.id === selectedNoteId) || notes[0];

  const updateActiveNote = (patch) => {
    setNotes(notes.map(n => n.id === selectedNoteId ? { ...n, ...patch, updatedAt: new Date().toLocaleTimeString() } : n));
  };

  const addNote = () => {
    const newNote = {
      id: `note-${Date.now()}`,
      section: selectedSection === 'All' ? 'General' : selectedSection,
      title: 'Untitled Note',
      pinned: false,
      tags: ['Draft'],
      updatedAt: new Date().toLocaleTimeString(),
      content: '# New Note\n\nType in markdown or insert LaTeX equations using $$\\int f(x) dx$$...'
    };
    setNotes([newNote, ...notes]);
    setSelectedNoteId(newNote.id);
  };

  const deleteNote = (id) => {
    if (notes.length <= 1) return;
    const next = notes.filter(n => n.id !== id);
    setNotes(next);
    setSelectedNoteId(next[0].id);
  };

  const togglePin = (id) => {
    setNotes(notes.map(n => n.id === id ? { ...n, pinned: !n.pinned } : n));
  };

  const insertLatexSnippet = () => {
    if (!activeNote) return;
    const snippet = '\n$$\n\\int_{-\\infty}^{\\infty} e^{-x^2} dx = \\sqrt{\\pi}\n$$\n';
    updateActiveNote({ content: activeNote.content + snippet });
  };

  const handleSave = () => {
    const project = {
      id: activeProject?.id || `notes-${Date.now()}`,
      title: 'Personal Workspace Notebook',
      appId: 'notes',
      data: { notes }
    };
    if (onSaveProject) onSaveProject(project);
    setSavedNotification(true);
    setTimeout(() => setSavedNotification(false), 2000);
  };

  const filteredNotes = notes.filter(n => {
    const matchesSection = selectedSection === 'All' || n.section === selectedSection;
    const matchesSearch = n.title.toLowerCase().includes(searchQuery.toLowerCase()) ||
                          n.content.toLowerCase().includes(searchQuery.toLowerCase());
    return matchesSection && matchesSearch;
  });

  // Render markdown and LaTeX into HTML for Preview mode
  const renderNotePreview = (markdown) => {
    let rendered = markdown;
    // Replace block math $$...$$
    rendered = rendered.replace(/\$\$([\s\S]*?)\$\$/g, (_, expr) => {
      try {
        return `<div class="my-4 text-center">${katex.renderToString(expr.trim(), { displayMode: true, throwOnError: false })}</div>`;
      } catch (e) {
        return `<pre>${expr}</pre>`;
      }
    });

    // Replace inline math $...$
    rendered = rendered.replace(/\$([^\$\n]+?)\$/g, (_, expr) => {
      try {
        return katex.renderToString(expr.trim(), { displayMode: false, throwOnError: false });
      } catch (e) {
        return `<code>${expr}</code>`;
      }
    });

    // Simple markdown headings & lists
    rendered = rendered
      .replace(/^# (.*$)/gim, '<h1 class="text-2xl font-bold mt-4 mb-2 text-slate-900 dark:text-slate-100">$1</h1>')
      .replace(/^## (.*$)/gim, '<h2 class="text-xl font-bold mt-3 mb-2 text-slate-800 dark:text-slate-200">$1</h2>')
      .replace(/^### (.*$)/gim, '<h3 class="text-lg font-bold mt-2 mb-1 text-slate-800 dark:text-slate-200">$1</h3>')
      .replace(/^- \[(x| )\] (.*$)/gim, (_, check, text) => `<div class="flex items-center gap-2 my-1"><input type="checkbox" ${check === 'x' ? 'checked' : ''} disabled class="rounded" /><span>${text}</span></div>`)
      .replace(/^- (.*$)/gim, '<li class="ml-4 list-disc">$1</li>')
      .replace(/\n\n/g, '<br/><br/>');

    return rendered;
  };

  return (
    <div className="flex flex-col h-full bg-slate-100 dark:bg-slate-900 text-slate-800 dark:text-slate-100 select-none">
      {/* Top Application Bar */}
      <div className="flex items-center justify-between px-4 py-2 bg-white dark:bg-slate-800 border-b border-slate-200 dark:border-slate-700 shadow-sm">
        <div className="flex items-center gap-3">
          <div className="w-9 h-9 rounded-lg bg-violet-600 flex items-center justify-center text-white shadow-sm shadow-violet-500/30">
            <BookOpen className="w-5 h-5" />
          </div>
          <div>
            <div className="font-semibold text-slate-800 dark:text-slate-100 text-sm">LiteNotes</div>
            <div className="text-xs text-slate-500 flex items-center gap-1">
              <span>OneNote Equivalent</span>
              <span>•</span>
              <span className="text-violet-600 dark:text-violet-400 font-medium">LaTeX Math Supported</span>
            </div>
          </div>
        </div>

        <div className="flex items-center gap-2">
          {savedNotification && (
            <span className="text-xs text-emerald-600 dark:text-emerald-400 font-medium px-2 py-1 bg-emerald-50 dark:bg-emerald-950/40 rounded border border-emerald-200 dark:border-emerald-800">
              Saved!
            </span>
          )}
          <button
            onClick={handleSave}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-violet-600 hover:bg-violet-700 text-white rounded-md text-sm font-medium shadow-sm transition-colors"
          >
            <Save className="w-4 h-4" /> Save Notebook
          </button>
        </div>
      </div>

      {/* Main Studio Viewport */}
      <div className="flex-1 flex overflow-hidden">
        {/* Left Sections Sidebar */}
        <div className="w-48 bg-slate-50 dark:bg-slate-800/60 border-r border-slate-200 dark:border-slate-700 flex flex-col p-3 text-xs">
          <div className="font-semibold text-slate-400 uppercase tracking-wider mb-2 text-[10px]">
            Sections
          </div>
          <div className="space-y-1">
            {sections.map(sec => (
              <button
                key={sec}
                onClick={() => setSelectedSection(sec)}
                className={`w-full text-left px-2.5 py-1.5 rounded flex items-center gap-2 transition-colors ${
                  selectedSection === sec
                    ? 'bg-violet-100 dark:bg-violet-900/50 text-violet-800 dark:text-violet-200 font-bold'
                    : 'text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-700'
                }`}
              >
                <Folder className="w-3.5 h-3.5 text-violet-500" />
                <span className="truncate">{sec}</span>
              </button>
            ))}
          </div>
        </div>

        {/* Middle Notes List */}
        <div className="w-72 bg-white dark:bg-slate-800/40 border-r border-slate-200 dark:border-slate-700 flex flex-col">
          <div className="p-3 border-b border-slate-200 dark:border-slate-700 flex items-center gap-2">
            <div className="flex-1 relative">
              <Search className="w-3.5 h-3.5 text-slate-400 absolute left-2.5 top-2.5" />
              <input
                type="text"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Search notes & formulas..."
                className="w-full pl-8 pr-2 py-1.5 bg-slate-100 dark:bg-slate-700/60 rounded text-xs outline-none"
              />
            </div>
            <button
              onClick={addNote}
              title="Add Note"
              className="p-1.5 rounded bg-violet-600 text-white hover:bg-violet-700 shadow-sm"
            >
              <Plus className="w-4 h-4" />
            </button>
          </div>

          <div className="flex-1 overflow-y-auto divide-y divide-slate-100 dark:divide-slate-700/50">
            {filteredNotes.map(n => {
              const isSelected = selectedNoteId === n.id;
              return (
                <div
                  key={n.id}
                  onClick={() => setSelectedNoteId(n.id)}
                  className={`p-3 cursor-pointer text-xs transition-colors relative group ${
                    isSelected ? 'bg-violet-50 dark:bg-violet-950/30 border-l-4 border-violet-600' : 'hover:bg-slate-50 dark:hover:bg-slate-800/50'
                  }`}
                >
                  <div className="flex items-center justify-between mb-1">
                    <span className="font-semibold text-slate-900 dark:text-slate-100 truncate pr-2">
                      {n.title || 'Untitled'}
                    </span>
                    <button
                      onClick={(e) => {
                        e.stopPropagation();
                        togglePin(n.id);
                      }}
                      className={n.pinned ? 'text-amber-500' : 'text-slate-300 opacity-0 group-hover:opacity-100 hover:text-slate-500'}
                    >
                      <Pin className="w-3 h-3" />
                    </button>
                  </div>
                  <div className="text-[11px] text-slate-400 line-clamp-2 leading-relaxed">
                    {n.content.replace(/^[#\s\-*`>$]+/, '')}
                  </div>
                  <div className="flex items-center justify-between mt-2 text-[10px] text-slate-400 font-mono">
                    <span>{n.section}</span>
                    <span>{n.updatedAt}</span>
                  </div>
                </div>
              );
            })}
          </div>
        </div>

        {/* Right Note Editor Viewport */}
        <div className="flex-1 flex flex-col bg-white dark:bg-slate-900 overflow-hidden">
          {activeNote ? (
            <>
              {/* Note Header & Action Tools */}
              <div className="px-6 py-3 border-b border-slate-200 dark:border-slate-800 flex items-center justify-between gap-4">
                <input
                  type="text"
                  value={activeNote.title}
                  onChange={(e) => updateActiveNote({ title: e.target.value })}
                  className="font-bold text-lg md:text-xl text-slate-900 dark:text-slate-100 bg-transparent outline-none flex-1"
                />

                <div className="flex items-center gap-2">
                  <button
                    onClick={insertLatexSnippet}
                    title="Insert LaTeX formula"
                    className="flex items-center gap-1 px-2.5 py-1 text-xs font-semibold bg-violet-50 dark:bg-violet-950/50 text-violet-700 dark:text-violet-300 border border-violet-200 dark:border-violet-800 rounded hover:bg-violet-100 transition-colors"
                  >
                    <Sigma className="w-3.5 h-3.5 text-violet-600" />
                    <span>Insert LaTeX</span>
                  </button>

                  <button
                    onClick={() => setIsPreviewMode(!isPreviewMode)}
                    className={`flex items-center gap-1 px-2.5 py-1 text-xs font-medium rounded border transition-colors ${
                      isPreviewMode
                        ? 'bg-blue-100 text-blue-700 dark:bg-blue-900/60 dark:text-blue-300 border-blue-300'
                        : 'bg-slate-100 text-slate-700 dark:bg-slate-800 dark:text-slate-300 border-slate-300 dark:border-slate-600'
                    }`}
                  >
                    {isPreviewMode ? <Edit3 className="w-3.5 h-3.5" /> : <Eye className="w-3.5 h-3.5" />}
                    <span>{isPreviewMode ? 'Edit Source' : 'KaTeX Preview'}</span>
                  </button>

                  <button
                    onClick={() => deleteNote(activeNote.id)}
                    title="Delete Note"
                    className="p-1.5 text-slate-400 hover:text-red-500 rounded"
                  >
                    <Trash2 className="w-4 h-4" />
                  </button>
                </div>
              </div>

              {/* Note Content Editor or Live KaTeX Preview */}
              <div className="flex-1 p-6 overflow-y-auto">
                {isPreviewMode ? (
                  <div
                    className="prose prose-slate dark:prose-invert max-w-none text-sm leading-relaxed"
                    dangerouslySetInnerHTML={{ __html: renderNotePreview(activeNote.content) }}
                  />
                ) : (
                  <textarea
                    value={activeNote.content}
                    onChange={(e) => updateActiveNote({ content: e.target.value })}
                    placeholder="Type in markdown, notes, or checklists. Use $$formula$$ for LaTeX display math..."
                    className="w-full h-full bg-transparent outline-none resize-none font-mono text-sm leading-relaxed text-slate-800 dark:text-slate-200"
                  />
                )}
              </div>
            </>
          ) : (
            <div className="flex-1 flex items-center justify-center text-slate-400 text-xs">
              Select or create a note to view.
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
