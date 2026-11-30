import React, { useState, useEffect } from 'react';
import SuiteHeader from './components/Hub/SuiteHeader';
import HubDashboard from './components/Hub/HubDashboard';
import CommandPalette from './components/Hub/CommandPalette';
import LiteDocApp from './components/Office/LiteDoc/LiteDocApp';
import LiteSheetApp from './components/Office/LiteSheet/LiteSheetApp';
import LiteSlidesApp from './components/Office/LiteSlides/LiteSlidesApp';
import LiteNotesApp from './components/Office/LiteNotes/LiteNotesApp';
import LitePhotoApp from './components/Creative/LitePhoto/LitePhotoApp';
import LiteVectorApp from './components/Creative/LiteVector/LiteVectorApp';
import LiteCutApp from './components/Creative/LiteCut/LiteCutApp';
import LitePDFApp from './components/Creative/LitePDF/LitePDFApp';
import LiteAudioApp from './components/Creative/LiteAudio/LiteAudioApp';
import { getSavedProjects, saveProject, deleteProject, APP_METADATA } from './utils/storage';

export default function App() {
  const [isDark, setIsDark] = useState(false);
  const [isCommandPaletteOpen, setIsCommandPaletteOpen] = useState(false);
  const [savedProjects, setSavedProjects] = useState([]);

  // Tab management: { id, appId, title, projectData }
  const [tabs, setTabs] = useState([
    { id: 'tab-hub', appId: 'hub', title: 'Home' }
  ]);
  const [activeTabId, setActiveTabId] = useState('tab-hub');

  // Load saved projects on mount
  useEffect(() => {
    setSavedProjects(getSavedProjects());
  }, []);

  // Sync dark class on body
  useEffect(() => {
    if (isDark) {
      document.documentElement.classList.add('dark');
    } else {
      document.documentElement.classList.remove('dark');
    }
  }, [isDark]);

  const toggleTheme = () => setIsDark(prev => !prev);

  // Open an app tab
  const handleOpenApp = (appId, project = null) => {
    if (appId === 'hub') {
      setActiveTabId('tab-hub');
      return;
    }

    const meta = APP_METADATA[appId];
    const existingTab = tabs.find(t => t.appId === appId && (!project || t.project?.id === project.id));

    if (existingTab) {
      setActiveTabId(existingTab.id);
      return;
    }

    const newTab = {
      id: `tab-${Date.now()}`,
      appId,
      title: project ? project.title : `${meta.name}`,
      project
    };

    setTabs([...tabs, newTab]);
    setActiveTabId(newTab.id);
  };

  const handleCloseTab = (tabId) => {
    if (tabs.length <= 1) return;
    const nextTabs = tabs.filter(t => t.id !== tabId);
    setTabs(nextTabs);
    if (activeTabId === tabId) {
      setActiveTabId(nextTabs[nextTabs.length - 1].id);
    }
  };

  const handleSaveProject = (project) => {
    const saved = saveProject(project);
    setSavedProjects(getSavedProjects());
    // update current tab title if changed
    setTabs(prev => prev.map(t => {
      if (t.id === activeTabId) {
        return { ...t, title: project.title, project: saved };
      }
      return t;
    }));
  };

  const handleDeleteProject = (id) => {
    deleteProject(id);
    setSavedProjects(getSavedProjects());
  };

  const activeTab = tabs.find(t => t.id === activeTabId) || tabs[0];

  return (
    <div className="flex flex-col h-screen w-screen overflow-hidden bg-slate-100 dark:bg-slate-900 font-sans">
      {/* Global Top Suite Navigation */}
      <SuiteHeader
        activeTabId={activeTabId}
        openTabs={tabs}
        onSelectTab={setActiveTabId}
        onCloseTab={handleCloseTab}
        onOpenApp={handleOpenApp}
        isDark={isDark}
        toggleTheme={toggleTheme}
        onOpenCommandPalette={setIsCommandPaletteOpen}
      />

      {/* Main Workspace Display based on active tab */}
      <main className="flex-1 overflow-hidden relative">
        {activeTab.appId === 'hub' && (
          <HubDashboard
            onOpenApp={handleOpenApp}
            savedProjects={savedProjects}
            onDeleteProject={handleDeleteProject}
          />
        )}

        {activeTab.appId === 'word' && (
          <LiteDocApp
            activeProject={activeTab.project}
            onSaveProject={handleSaveProject}
          />
        )}

        {activeTab.appId === 'excel' && (
          <LiteSheetApp
            activeProject={activeTab.project}
            onSaveProject={handleSaveProject}
          />
        )}

        {activeTab.appId === 'powerpoint' && (
          <LiteSlidesApp
            activeProject={activeTab.project}
            onSaveProject={handleSaveProject}
          />
        )}

        {activeTab.appId === 'notes' && (
          <LiteNotesApp
            activeProject={activeTab.project}
            onSaveProject={handleSaveProject}
          />
        )}

        {activeTab.appId === 'photoshop' && (
          <LitePhotoApp
            activeProject={activeTab.project}
            onSaveProject={handleSaveProject}
          />
        )}

        {activeTab.appId === 'illustrator' && (
          <LiteVectorApp
            activeProject={activeTab.project}
            onSaveProject={handleSaveProject}
          />
        )}

        {activeTab.appId === 'premiere' && (
          <LiteCutApp
            activeProject={activeTab.project}
            onSaveProject={handleSaveProject}
          />
        )}

        {activeTab.appId === 'acrobat' && (
          <LitePDFApp
            activeProject={activeTab.project}
            onSaveProject={handleSaveProject}
          />
        )}

        {activeTab.appId === 'audio' && (
          <LiteAudioApp
            activeProject={activeTab.project}
            onSaveProject={handleSaveProject}
          />
        )}
      </main>

      {/* Cmd+K Global Quick Launcher */}
      <CommandPalette
        isOpen={isCommandPaletteOpen}
        onClose={setIsCommandPaletteOpen}
        onSelectApp={handleOpenApp}
        toggleTheme={toggleTheme}
        isDark={isDark}
      />
    </div>
  );
}
