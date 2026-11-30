import React, { useState } from 'react';
import {
  LayoutGrid, ChevronDown, Moon, Sun, Command,
  X, Plus, FileText, FileSpreadsheet, Presentation,
  BookOpen, Image, PenTool, Film, FileCheck, Mic
} from 'lucide-react';
import { APP_METADATA } from '../../utils/storage';

const APP_ICONS = {
  FileText,
  Sheet: FileSpreadsheet,
  Presentation,
  BookOpen,
  Image,
  PenTool,
  Film,
  FileCheck,
  Mic
};

export default function SuiteHeader({
  activeTabId,
  openTabs,
  onSelectTab,
  onCloseTab,
  onOpenApp,
  isDark,
  toggleTheme,
  onOpenCommandPalette
}) {
  const [showAppMenu, setShowAppMenu] = useState(false);

  const officeApps = Object.values(APP_METADATA).filter(a => a.suite === 'office');
  const creativeApps = Object.values(APP_METADATA).filter(a => a.suite === 'creative');

  return (
    <header className="h-12 bg-white dark:bg-slate-900 border-b border-slate-200 dark:border-slate-800 flex items-center justify-between px-3 select-none z-30 relative shadow-sm">
      {/* Left: App Switcher & Tabs */}
      <div className="flex items-center gap-2 overflow-hidden flex-1">
        {/* Hub / App Switcher Dropdown */}
        <div className="relative">
          <button
            onClick={() => setShowAppMenu(!showAppMenu)}
            className="flex items-center gap-2 px-2.5 py-1.5 rounded-lg hover:bg-slate-100 dark:hover:bg-slate-800 transition-colors text-slate-800 dark:text-slate-100"
          >
            <div className="w-6 h-6 rounded bg-gradient-to-tr from-blue-600 via-indigo-600 to-purple-600 flex items-center justify-center text-white shadow-sm font-black text-xs">
              ⚡
            </div>
            <span className="font-bold text-sm tracking-tight hidden sm:inline">OmniSuite</span>
            <ChevronDown className="w-3.5 h-3.5 text-slate-400" />
          </button>

          {/* App Switcher Menu Popup */}
          {showAppMenu && (
            <div
              className="absolute left-0 mt-2 w-80 bg-white dark:bg-slate-800 rounded-xl shadow-2xl border border-slate-200 dark:border-slate-700 p-3 z-50 animate-fade-in"
              onClick={() => setShowAppMenu(false)}
            >
              <div
                onClick={() => onOpenApp('hub')}
                className="flex items-center gap-3 p-2 rounded-lg hover:bg-slate-100 dark:hover:bg-slate-700 cursor-pointer mb-2 border-b border-slate-100 dark:border-slate-700/50"
              >
                <div className="w-8 h-8 rounded-lg bg-indigo-50 dark:bg-indigo-950/60 flex items-center justify-center text-indigo-600">
                  <LayoutGrid className="w-4 h-4" />
                </div>
                <div>
                  <div className="text-xs font-bold text-slate-800 dark:text-slate-100">Suite Home / Launcher</div>
                  <div className="text-[10px] text-slate-400">View all tools & recent files</div>
                </div>
              </div>

              {/* Microsoft Office Section */}
              <div className="text-[10px] font-bold uppercase text-slate-400 px-2 py-1 tracking-wider">
                LiteOffice (Microsoft Office)
              </div>
              <div className="space-y-1 mb-3">
                {officeApps.map(app => {
                  const Icon = APP_ICONS[app.icon] || FileText;
                  return (
                    <div
                      key={app.id}
                      onClick={() => onOpenApp(app.id)}
                      className="flex items-center gap-2.5 px-2 py-1.5 rounded-lg hover:bg-slate-100 dark:hover:bg-slate-700 cursor-pointer text-xs"
                    >
                      <div className="w-6 h-6 rounded flex items-center justify-center text-white" style={{ backgroundColor: app.color }}>
                        <Icon className="w-3.5 h-3.5" />
                      </div>
                      <div className="flex-1">
                        <div className="font-semibold text-slate-800 dark:text-slate-100">{app.name}</div>
                        <div className="text-[10px] text-slate-400">{app.label}</div>
                      </div>
                    </div>
                  );
                })}
              </div>

              {/* Adobe Creative Section */}
              <div className="text-[10px] font-bold uppercase text-slate-400 px-2 py-1 tracking-wider">
                LiteCreative (Adobe Suite)
              </div>
              <div className="space-y-1">
                {creativeApps.map(app => {
                  const Icon = APP_ICONS[app.icon] || PenTool;
                  return (
                    <div
                      key={app.id}
                      onClick={() => onOpenApp(app.id)}
                      className="flex items-center gap-2.5 px-2 py-1.5 rounded-lg hover:bg-slate-100 dark:hover:bg-slate-700 cursor-pointer text-xs"
                    >
                      <div className="w-6 h-6 rounded flex items-center justify-center text-white" style={{ backgroundColor: app.color }}>
                        <Icon className="w-3.5 h-3.5" />
                      </div>
                      <div className="flex-1">
                        <div className="font-semibold text-slate-800 dark:text-slate-100">{app.name}</div>
                        <div className="text-[10px] text-slate-400">{app.label}</div>
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          )}
        </div>

        <div className="h-5 w-px bg-slate-200 dark:bg-slate-800 mx-1 hidden sm:block" />

        {/* Multi-Tasking Tab Bar */}
        <div className="flex items-center gap-1 overflow-x-auto flex-1 no-scrollbar py-1">
          {openTabs.map(tab => {
            const meta = APP_METADATA[tab.appId] || APP_METADATA.hub;
            const Icon = APP_ICONS[meta.icon] || LayoutGrid;
            const isActive = activeTabId === tab.id;

            return (
              <div
                key={tab.id}
                onClick={() => onSelectTab(tab.id)}
                className={`flex items-center gap-2 px-3 py-1 rounded-md text-xs cursor-pointer border transition-all max-w-[170px] truncate group ${
                  isActive
                    ? 'bg-slate-100 dark:bg-slate-800 border-slate-300 dark:border-slate-700 font-semibold text-slate-900 dark:text-slate-100 shadow-xs'
                    : 'bg-transparent border-transparent text-slate-500 hover:bg-slate-50 dark:hover:bg-slate-800/40'
                }`}
              >
                <div
                  className="w-3.5 h-3.5 rounded-xs flex items-center justify-center flex-shrink-0"
                  style={{ color: meta.color }}
                >
                  <Icon className="w-3.5 h-3.5" />
                </div>
                <span className="truncate flex-1">{tab.title || meta.name}</span>
                {openTabs.length > 1 && (
                  <button
                    onClick={(e) => {
                      e.stopPropagation();
                      onCloseTab(tab.id);
                    }}
                    className="opacity-0 group-hover:opacity-100 hover:text-red-500 rounded p-0.5"
                  >
                    <X className="w-3 h-3" />
                  </button>
                )}
              </div>
            );
          })}
        </div>
      </div>

      {/* Right: Quick Command & Mode Toggle */}
      <div className="flex items-center gap-2">
        <button
          onClick={() => onOpenCommandPalette(true)}
          className="flex items-center gap-1.5 px-2.5 py-1 text-xs bg-slate-100 dark:bg-slate-800 hover:bg-slate-200 dark:hover:bg-slate-700 text-slate-600 dark:text-slate-300 rounded-md transition-colors"
        >
          <Command className="w-3 h-3" />
          <span className="hidden md:inline font-mono">Cmd+K</span>
        </button>

        <button
          onClick={toggleTheme}
          title="Toggle Light/Dark Theme"
          className="p-1.5 rounded-md hover:bg-slate-100 dark:hover:bg-slate-800 text-slate-600 dark:text-slate-300 transition-colors"
        >
          {isDark ? <Sun className="w-4 h-4 text-amber-400" /> : <Moon className="w-4 h-4 text-slate-600" />}
        </button>
      </div>
    </header>
  );
}
