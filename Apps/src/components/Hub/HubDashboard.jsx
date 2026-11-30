import React from 'react';
import {
  FileText, FileSpreadsheet, Presentation, BookOpen, Image, PenTool,
  Film, FileCheck, Mic, Sparkles, ArrowRight, Clock, Trash2,
  Download, Plus, ShieldCheck, Zap, HardDrive, Cpu
} from 'lucide-react';
import { APP_METADATA } from '../../utils/storage';

export default function HubDashboard({ onOpenApp, savedProjects, onDeleteProject }) {
  const officeApps = [
    {
      id: 'word',
      meta: APP_METADATA.word,
      template: 'Executive Project Brief',
      subtitle: 'Documents, formatting, tables, export'
    },
    {
      id: 'excel',
      meta: APP_METADATA.excel,
      template: 'Quarterly Financial Model',
      subtitle: 'Formulas, multi-sheets, charts, CSV'
    },
    {
      id: 'powerpoint',
      meta: APP_METADATA.powerpoint,
      template: 'Modern Startup Pitch',
      subtitle: 'Slides, shapes, presenter mode, timer'
    },
    {
      id: 'notes',
      meta: APP_METADATA.notes,
      template: 'Personal Workspace Notebook',
      subtitle: 'Sections, markdown notes, code blocks, checklists'
    }
  ];

  const creativeApps = [
    {
      id: 'photoshop',
      meta: APP_METADATA.photoshop,
      template: 'Artwork Canvas (1200x800)',
      subtitle: 'Layers, brushes, filters, blend modes'
    },
    {
      id: 'illustrator',
      meta: APP_METADATA.illustrator,
      template: 'Vector Icon / Logo Kit',
      subtitle: 'SVG paths, Bézier shapes, typography'
    },
    {
      id: 'premiere',
      meta: APP_METADATA.premiere,
      template: 'Launch Commercial Teaser',
      subtitle: 'Timeline, split clips, color LUTs, text'
    },
    {
      id: 'acrobat',
      meta: APP_METADATA.acrobat,
      template: 'Mutual NDA Agreement',
      subtitle: 'PDF viewing, highlight, digital signature'
    },
    {
      id: 'audio',
      meta: APP_METADATA.audio,
      template: 'Studio Session 1',
      subtitle: 'Waveform visualizer, mic recording, gain'
    }
  ];

  const getAppIcon = (id) => {
    switch (id) {
      case 'word': return FileText;
      case 'excel': return FileSpreadsheet;
      case 'powerpoint': return Presentation;
      case 'notes': return BookOpen;
      case 'photoshop': return Image;
      case 'illustrator': return PenTool;
      case 'premiere': return Film;
      case 'acrobat': return FileCheck;
      case 'audio': return Mic;
      default: return FileText;
    }
  };

  return (
    <div className="flex-1 overflow-y-auto bg-slate-50 dark:bg-slate-950 p-6 md:p-10 select-none">
      <div className="max-w-6xl mx-auto space-y-10">
        {/* Hero Banner */}
        <div className="relative rounded-2xl bg-gradient-to-r from-blue-700 via-indigo-700 to-purple-800 p-8 md:p-10 text-white shadow-xl overflow-hidden">
          <div className="absolute right-0 top-0 bottom-0 w-1/3 opacity-10 bg-[radial-gradient(ellipse_at_top_right,_var(--tw-gradient-stops))] from-white via-indigo-200 to-transparent pointer-events-none" />
          <div className="relative z-10 max-w-2xl space-y-3">
            <div className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-white/10 backdrop-blur-md text-xs font-medium border border-white/20">
              <Sparkles className="w-3.5 h-3.5 text-amber-300" />
              <span>Next-Generation Lightweight Productivity Ecosystem</span>
            </div>
            <h1 className="text-3xl md:text-5xl font-extrabold tracking-tight">
              OmniSuite Lite
            </h1>
            <p className="text-blue-100 text-sm md:text-base leading-relaxed">
              High-speed, zero-bloat browser alternatives to Microsoft Office and Adobe Creative Cloud. Powered 100% client-side with instant launch, local privacy, and professional workflows.
            </p>

            <div className="flex flex-wrap gap-4 pt-3 text-xs text-blue-200">
              <div className="flex items-center gap-1.5">
                <Zap className="w-4 h-4 text-amber-400" /> &lt; 300ms Startup
              </div>
              <div className="flex items-center gap-1.5">
                <ShieldCheck className="w-4 h-4 text-emerald-400" /> 100% Client-Side Privacy
              </div>
              <div className="flex items-center gap-1.5">
                <HardDrive className="w-4 h-4 text-sky-400" /> Offline Capable
              </div>
            </div>
          </div>
        </div>

        {/* SECTION 1: MICROSOFT OFFICE ALTERNATIVES */}
        <div className="space-y-4">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-2">
              <div className="w-2.5 h-6 bg-blue-600 rounded-full" />
              <h2 className="text-xl font-bold text-slate-900 dark:text-slate-100">
                LiteOffice Suite
              </h2>
              <span className="text-xs text-slate-500 font-medium">Microsoft 365 Alternatives</span>
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-5">
            {officeApps.map(({ id, meta, template, subtitle }) => {
              const Icon = getAppIcon(id);
              return (
                <div
                  key={id}
                  onClick={() => onOpenApp(id)}
                  className="group relative bg-white dark:bg-slate-900 rounded-xl p-5 border border-slate-200 dark:border-slate-800 shadow-sm hover:shadow-md hover:border-blue-500/50 transition-all cursor-pointer flex flex-col justify-between"
                >
                  <div>
                    <div className="flex items-center justify-between mb-3">
                      <div
                        className="w-10 h-10 rounded-lg flex items-center justify-center text-white shadow-sm"
                        style={{ backgroundColor: meta.color }}
                      >
                        <Icon className="w-5 h-5" />
                      </div>
                      <span className="text-[11px] font-medium text-slate-400 uppercase tracking-wider">
                        {meta.label}
                      </span>
                    </div>

                    <h3 className="text-base font-bold text-slate-900 dark:text-slate-100 group-hover:text-blue-600 transition-colors">
                      {meta.name}
                    </h3>
                    <p className="text-xs text-slate-500 mt-1 line-clamp-2">
                      {subtitle}
                    </p>
                  </div>

                  <div className="mt-5 pt-3 border-t border-slate-100 dark:border-slate-800 flex items-center justify-between text-xs font-semibold text-blue-600 dark:text-blue-400">
                    <span className="truncate">{template}</span>
                    <ArrowRight className="w-3.5 h-3.5 group-hover:translate-x-1 transition-transform ml-1 flex-shrink-0" />
                  </div>
                </div>
              );
            })}
          </div>
        </div>

        {/* SECTION 2: ADOBE CREATIVE ALTERNATIVES */}
        <div className="space-y-4">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-2">
              <div className="w-2.5 h-6 bg-purple-600 rounded-full" />
              <h2 className="text-xl font-bold text-slate-900 dark:text-slate-100">
                LiteCreative Studio
              </h2>
              <span className="text-xs text-slate-500 font-medium">Adobe Creative Cloud Alternatives</span>
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-4">
            {creativeApps.map(({ id, meta, template, subtitle }) => {
              const Icon = getAppIcon(id);
              return (
                <div
                  key={id}
                  onClick={() => onOpenApp(id)}
                  className="group relative bg-white dark:bg-slate-900 rounded-xl p-4 border border-slate-200 dark:border-slate-800 shadow-sm hover:shadow-md hover:border-purple-500/50 transition-all cursor-pointer flex flex-col justify-between"
                >
                  <div>
                    <div className="flex items-center justify-between mb-3">
                      <div
                        className="w-9 h-9 rounded-lg flex items-center justify-center text-white shadow-sm"
                        style={{ backgroundColor: meta.color }}
                      >
                        <Icon className="w-4 h-4" />
                      </div>
                      <span className="text-[10px] font-medium text-slate-400 uppercase tracking-wider">
                        {meta.label}
                      </span>
                    </div>

                    <h3 className="text-sm font-bold text-slate-900 dark:text-slate-100 group-hover:text-purple-600 transition-colors">
                      {meta.name}
                    </h3>
                    <p className="text-[11px] text-slate-500 mt-1 line-clamp-2">
                      {subtitle}
                    </p>
                  </div>

                  <div className="mt-4 pt-2.5 border-t border-slate-100 dark:border-slate-800 flex items-center justify-between text-[11px] font-semibold text-purple-600 dark:text-purple-400">
                    <span className="truncate">{template}</span>
                    <ArrowRight className="w-3 h-3 group-hover:translate-x-1 transition-transform flex-shrink-0 ml-1" />
                  </div>
                </div>
              );
            })}
          </div>
        </div>

        {/* SECTION 3: RECENT DOCUMENTS & SAVED WORK */}
        {savedProjects.length > 0 && (
          <div className="space-y-4">
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-2">
                <Clock className="w-5 h-5 text-slate-400" />
                <h2 className="text-lg font-bold text-slate-900 dark:text-slate-100">
                  Recent Saved Work
                </h2>
              </div>
            </div>

            <div className="bg-white dark:bg-slate-900 rounded-xl border border-slate-200 dark:border-slate-800 divide-y divide-slate-100 dark:divide-slate-800 overflow-hidden shadow-sm">
              {savedProjects.map((p) => {
                const meta = APP_METADATA[p.appId] || APP_METADATA.word;
                const Icon = getAppIcon(p.appId);
                return (
                  <div
                    key={p.id}
                    onClick={() => onOpenApp(p.appId, p)}
                    className="flex items-center justify-between p-4 hover:bg-slate-50 dark:hover:bg-slate-800/60 cursor-pointer text-xs transition-colors"
                  >
                    <div className="flex items-center gap-3">
                      <div className="w-7 h-7 rounded flex items-center justify-center text-white" style={{ backgroundColor: meta.color }}>
                        <Icon className="w-4 h-4" />
                      </div>
                      <div>
                        <div className="font-semibold text-slate-800 dark:text-slate-200 text-sm">{p.title}</div>
                        <div className="text-[10px] text-slate-400">{meta.name} • Saved {new Date(p.updatedAt || Date.now()).toLocaleTimeString()}</div>
                      </div>
                    </div>

                    <div className="flex items-center gap-2">
                      <button
                        onClick={(e) => {
                          e.stopPropagation();
                          onDeleteProject(p.id);
                        }}
                        className="p-1.5 text-slate-400 hover:text-red-500 rounded"
                        title="Delete saved project"
                      >
                        <Trash2 className="w-4 h-4" />
                      </button>
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
