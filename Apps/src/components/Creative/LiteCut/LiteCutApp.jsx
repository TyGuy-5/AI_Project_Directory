import React, { useState, useRef, useEffect } from 'react';
import {
  Film, Play, Pause, Scissors, Plus, Trash2, Volume2,
  VolumeX, Download, Upload, Sliders, Type, FastForward,
  RotateCcw, Save, Sparkles, Clock, Music, SlidersHorizontal,
  Monitor, ZoomIn, ZoomOut, Check
} from 'lucide-react';

const SAMPLE_CLIPS = [
  {
    id: 'clip-1',
    title: 'Intro Scene (Drone 4K)',
    duration: 6,
    start: 0,
    color: '#3b82f6',
    filter: 'warm'
  },
  {
    id: 'clip-2',
    title: 'Product Feature Sequence',
    duration: 10,
    start: 6,
    color: '#8b5cf6',
    filter: 'cinematic'
  },
  {
    id: 'clip-3',
    title: 'Hero Callout & Outro',
    duration: 5,
    start: 16,
    color: '#ec4899',
    filter: 'vibrant'
  }
];

export default function LiteCutApp({ activeProject, onSaveProject }) {
  const [videoTitle, setVideoTitle] = useState(activeProject?.title || 'Commercial Teaser (Premiere)');
  const [isPlaying, setIsPlaying] = useState(false);
  const [currentTime, setCurrentTime] = useState(2.4);
  const [totalDuration, setTotalDuration] = useState(21);
  const [clips, setClips] = useState(activeProject?.data?.clips || SAMPLE_CLIPS);
  const [selectedClipId, setSelectedClipId] = useState('clip-1');
  const [textOverlay, setTextOverlay] = useState('OMNISUITE CREATIVE');
  const [overlayStyle, setOverlayStyle] = useState('lower-third'); // 'lower-third', 'center', 'title'
  const [activeFilter, setActiveFilter] = useState('cinematic');
  const [playbackSpeed, setPlaybackSpeed] = useState(1);
  const [isMuted, setIsMuted] = useState(false);
  const [transitionEffect, setTransitionEffect] = useState('crossfade');
  const [timelineZoom, setTimelineZoom] = useState(100);
  const [savedNotification, setSavedNotification] = useState(false);

  const animationFrameRef = useRef(null);
  const lastTimeRef = useRef(Date.now());
  const canvasRef = useRef(null);

  // Playback timer loop
  useEffect(() => {
    if (isPlaying) {
      lastTimeRef.current = Date.now();
      const tick = () => {
        const now = Date.now();
        const delta = (now - lastTimeRef.current) / 1000;
        lastTimeRef.current = now;

        setCurrentTime(prev => {
          const next = prev + delta * playbackSpeed;
          if (next >= totalDuration) {
            setIsPlaying(false);
            return 0;
          }
          return next;
        });
        animationFrameRef.current = requestAnimationFrame(tick);
      };
      animationFrameRef.current = requestAnimationFrame(tick);
    } else {
      if (animationFrameRef.current) {
        cancelAnimationFrame(animationFrameRef.current);
      }
    }
    return () => {
      if (animationFrameRef.current) cancelAnimationFrame(animationFrameRef.current);
    };
  }, [isPlaying, totalDuration, playbackSpeed]);

  // Render animated preview canvas
  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    const width = canvas.width;
    const height = canvas.height;

    // Background gradient based on active clip and filter
    const activeClip = clips.find(c => currentTime >= c.start && currentTime <= c.start + c.duration) || clips[0];
    const progressInClip = activeClip ? (currentTime - activeClip.start) / activeClip.duration : 0;

    const grad = ctx.createLinearGradient(0, 0, width, height);
    if (activeFilter === 'warm') {
      grad.addColorStop(0, '#7c2d12');
      grad.addColorStop(1, '#1e1b4b');
    } else if (activeFilter === 'cinematic') {
      grad.addColorStop(0, '#042f2e');
      grad.addColorStop(1, '#09090b');
    } else if (activeFilter === 'noir') {
      grad.addColorStop(0, '#18181b');
      grad.addColorStop(1, '#3f3f46');
    } else if (activeFilter === 'vibrant') {
      grad.addColorStop(0, '#4c1d95');
      grad.addColorStop(1, '#0e7490');
    } else {
      grad.addColorStop(0, '#18181b');
      grad.addColorStop(1, '#27272a');
    }

    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, width, height);

    // Animated geometric elements simulating video content
    const circleX = width * 0.35 + Math.sin(currentTime * 2) * 90;
    const circleY = height * 0.5 + Math.cos(currentTime * 1.5) * 50;

    ctx.fillStyle = 'rgba(255, 255, 255, 0.12)';
    ctx.beginPath();
    ctx.arc(circleX, circleY, 130, 0, Math.PI * 2);
    ctx.fill();

    // Cinematic 2.39:1 Letterbox Bars
    ctx.fillStyle = '#000000';
    ctx.fillRect(0, 0, width, 36);
    ctx.fillRect(0, height - 36, width, 36);

    // Title / Lower Thirds Overlay
    if (textOverlay) {
      ctx.textAlign = 'center';
      if (overlayStyle === 'lower-third') {
        ctx.fillStyle = 'rgba(0, 0, 0, 0.7)';
        ctx.fillRect(width * 0.1, height - 95, width * 0.8, 44);
        ctx.fillStyle = '#ffffff';
        ctx.font = 'bold 20px Inter, sans-serif';
        ctx.fillText(textOverlay, width / 2, height - 66);
      } else {
        ctx.fillStyle = '#ffffff';
        ctx.font = 'bold 36px Inter, sans-serif';
        ctx.shadowColor = 'rgba(0,0,0,0.8)';
        ctx.shadowBlur = 12;
        ctx.fillText(textOverlay, width / 2, height / 2);
        ctx.shadowBlur = 0;
      }
    }

    // Professional Timecode HUD
    ctx.font = '12px monospace';
    ctx.fillStyle = 'rgba(255, 255, 255, 0.7)';
    ctx.textAlign = 'left';
    ctx.fillText(`TIMECODE: [${formatTimecode(currentTime)}] • 24.00 FPS`, 20, 26);
  }, [currentTime, activeFilter, textOverlay, overlayStyle, clips]);

  const formatTimecode = (sec) => {
    const m = Math.floor(sec / 60);
    const s = Math.floor(sec % 60);
    const ms = Math.floor((sec % 1) * 24);
    return `${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}:${ms.toString().padStart(2, '0')}`;
  };

  const splitClipAtPlayhead = () => {
    const clipIdx = clips.findIndex(c => currentTime > c.start && currentTime < c.start + c.duration);
    if (clipIdx === -1) return;

    const target = clips[clipIdx];
    const firstDuration = currentTime - target.start;
    const secondDuration = target.duration - firstDuration;

    if (firstDuration < 0.5 || secondDuration < 0.5) return;

    const firstHalf = { ...target, duration: firstDuration };
    const secondHalf = {
      ...target,
      id: `clip-${Date.now()}`,
      title: `${target.title} (Cut)`,
      start: currentTime,
      duration: secondDuration
    };

    const nextClips = [...clips];
    nextClips.splice(clipIdx, 1, firstHalf, secondHalf);
    setClips(nextClips);
    setSelectedClipId(secondHalf.id);
  };

  const deleteSelectedClip = () => {
    if (clips.length <= 1) return;
    const next = clips.filter(c => c.id !== selectedClipId);
    setClips(next);
    setSelectedClipId(next[0].id);
  };

  const handleSave = () => {
    const project = {
      id: activeProject?.id || `cut-${Date.now()}`,
      title: videoTitle,
      appId: 'premiere',
      data: { clips, textOverlay, activeFilter }
    };
    if (onSaveProject) onSaveProject(project);
    setSavedNotification(true);
    setTimeout(() => setSavedNotification(false), 2000);
  };

  return (
    <div className="flex flex-col h-full bg-[#1e1e1e] text-slate-200 select-none font-sans">
      {/* Top Application Bar */}
      <div className="flex items-center justify-between px-3 py-1.5 bg-[#252526] border-b border-[#333333] shadow-sm">
        <div className="flex items-center gap-3">
          <div className="w-8 h-8 rounded-lg bg-purple-600 flex items-center justify-center text-white shadow-sm font-bold text-xs">
            Pr
          </div>
          <div>
            <input
              type="text"
              value={videoTitle}
              onChange={(e) => setVideoTitle(e.target.value)}
              className="font-semibold text-xs text-white bg-transparent hover:bg-[#333333] px-2 py-0.5 rounded outline-none border border-transparent focus:border-purple-500 transition-colors"
            />
            <div className="text-[10px] text-slate-400 px-2 flex items-center gap-2">
              <span>FilmCraft Pro • Premiere Architecture</span>
              <span>•</span>
              <span>4K 24fps Timeline</span>
            </div>
          </div>
        </div>

        <div className="flex items-center gap-2">
          {savedNotification && (
            <span className="text-xs text-emerald-400 font-medium px-2 py-0.5 bg-emerald-950/60 rounded border border-emerald-800">
              Saved!
            </span>
          )}
          <button
            onClick={handleSave}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-purple-600 hover:bg-purple-500 text-white rounded text-xs font-semibold shadow-sm transition-colors"
          >
            <Save className="w-3.5 h-3.5" /> Save Project
          </button>

          <button
            onClick={() => alert('Exporting Timeline: Rendered 1080p High-Profile H.264 Composition!')}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-emerald-600 hover:bg-emerald-500 text-white rounded text-xs font-semibold shadow-sm transition-colors"
          >
            <Download className="w-3.5 h-3.5" /> Export Video (H.264)
          </button>
        </div>
      </div>

      {/* Main Studio Viewport */}
      <div className="flex-1 flex overflow-hidden">
        {/* Left Monitor Stage */}
        <div className="flex-1 flex flex-col bg-[#141414] p-5 items-center justify-center">
          <div className="relative rounded-lg overflow-hidden shadow-2xl border border-[#333333] bg-black">
            <canvas
              ref={canvasRef}
              width={768}
              height={432}
              className="block aspect-video"
            />
          </div>

          {/* Transport Controls Bar */}
          <div className="flex items-center gap-5 mt-4 bg-[#252526] px-6 py-2 rounded-full border border-[#383838] shadow-lg">
            <button
              onClick={() => setCurrentTime(0)}
              title="Return to In Point"
              className="p-1 hover:text-purple-400 text-slate-300"
            >
              <RotateCcw className="w-4 h-4" />
            </button>

            <button
              onClick={() => setIsPlaying(!isPlaying)}
              className="w-9 h-9 rounded-full bg-purple-600 hover:bg-purple-500 flex items-center justify-center text-white shadow-md transition-transform active:scale-95"
            >
              {isPlaying ? <Pause className="w-4 h-4" /> : <Play className="w-4 h-4 fill-white ml-0.5" />}
            </button>

            <button
              onClick={splitClipAtPlayhead}
              title="Razor Tool: Split clip at playhead (S)"
              className="p-1.5 bg-[#333333] hover:bg-[#3e3e3e] rounded text-purple-300 flex items-center gap-1 text-xs"
            >
              <Scissors className="w-3.5 h-3.5" /> Split (Razor)
            </button>

            <div className="h-4 w-px bg-[#3e3e3e]" />

            <div className="font-mono text-xs text-purple-400 font-bold">
              {formatTimecode(currentTime)} / {formatTimecode(totalDuration)}
            </div>

            <div className="h-4 w-px bg-[#3e3e3e]" />

            <button
              onClick={() => setIsMuted(!isMuted)}
              className="p-1 text-slate-300 hover:text-white"
            >
              {isMuted ? <VolumeX className="w-4 h-4 text-red-400" /> : <Volume2 className="w-4 h-4" />}
            </button>

            <select
              value={playbackSpeed}
              onChange={(e) => setPlaybackSpeed(Number(e.target.value))}
              className="bg-[#333333] text-xs rounded px-2 py-0.5 outline-none border border-[#444]"
            >
              <option value="0.5">0.5x</option>
              <option value="1">1.0x</option>
              <option value="1.5">1.5x</option>
              <option value="2">2.0x</option>
            </select>
          </div>
        </div>

        {/* Right Effects & Lumetri Inspector */}
        <div className="w-72 bg-[#252526] border-l border-[#333333] flex flex-col text-xs p-4 space-y-4">
          <div className="font-semibold text-white text-sm flex items-center gap-2">
            <Sliders className="w-4 h-4 text-purple-400" />
            <span>Lumetri Color & Effects</span>
          </div>

          {/* Color Grading Presets */}
          <div className="space-y-1.5">
            <label className="text-slate-400 font-medium">Color Grade LUT</label>
            <div className="grid grid-cols-2 gap-2">
              {['warm', 'cinematic', 'noir', 'vibrant'].map(f => (
                <button
                  key={f}
                  onClick={() => setActiveFilter(f)}
                  className={`p-2 rounded border uppercase font-mono text-[11px] ${
                    activeFilter === f ? 'bg-purple-600 border-purple-400 text-white font-bold' : 'border-[#383838] hover:bg-[#333333] text-slate-300'
                  }`}
                >
                  {f}
                </button>
              ))}
            </div>
          </div>

          {/* Titles & Captions Overlay */}
          <div className="space-y-2 pt-2 border-t border-[#333333]">
            <label className="text-slate-400 font-medium flex items-center gap-1">
              <Type className="w-3.5 h-3.5 text-purple-400" /> Essential Graphics
            </label>
            <input
              type="text"
              value={textOverlay}
              onChange={(e) => setTextOverlay(e.target.value)}
              placeholder="Overlay caption..."
              className="w-full bg-[#181818] border border-[#383838] rounded px-2.5 py-1.5 outline-none text-white focus:border-purple-500"
            />
            <div className="flex gap-2">
              <button
                onClick={() => setOverlayStyle('lower-third')}
                className={`flex-1 py-1 rounded border ${overlayStyle === 'lower-third' ? 'bg-purple-600/40 border-purple-500 text-purple-200' : 'border-[#383838]'}`}
              >
                Lower 3rd
              </button>
              <button
                onClick={() => setOverlayStyle('center')}
                className={`flex-1 py-1 rounded border ${overlayStyle === 'center' ? 'bg-purple-600/40 border-purple-500 text-purple-200' : 'border-[#383838]'}`}
              >
                Centered
              </button>
            </div>
          </div>

          {/* Selected Clip Properties */}
          {selectedClipId && (
            <div className="pt-2 border-t border-[#333333] space-y-2">
              <div className="flex justify-between items-center">
                <span className="text-slate-400 font-medium">Selected Clip</span>
                <button onClick={deleteSelectedClip} className="text-red-400 hover:text-red-300">
                  <Trash2 className="w-3.5 h-3.5" />
                </button>
              </div>
              <div className="p-2.5 bg-[#181818] rounded border border-[#383838] text-slate-300">
                <div className="font-semibold text-white mb-1">
                  {clips.find(c => c.id === selectedClipId)?.title || 'Selected Clip'}
                </div>
                <div className="text-[11px] text-slate-400">
                  Duration: {clips.find(c => c.id === selectedClipId)?.duration || 0}s
                </div>
              </div>
            </div>
          )}
        </div>
      </div>

      {/* Bottom Multi-Track Timeline */}
      <div className="h-44 bg-[#141414] border-t border-[#333333] flex flex-col p-2">
        {/* Timeline Header & Time Ruler */}
        <div className="h-6 flex items-center relative mb-1 border-b border-[#252526]">
          <div className="w-24 text-[10px] text-slate-500 uppercase font-mono pl-2">Tracks</div>
          <div className="flex-1 relative h-full">
            {Array.from({ length: Math.ceil(totalDuration) }).map((_, i) => (
              <div
                key={i}
                className="absolute text-[9px] font-mono text-slate-500 -translate-x-1/2"
                style={{ left: `${(i / totalDuration) * 100}%` }}
              >
                {i}s
              </div>
            ))}
          </div>
        </div>

        {/* Tracks Area */}
        <div className="flex-1 flex flex-col gap-1.5 relative overflow-hidden">
          {/* Video Track (V1) */}
          <div className="flex items-center h-12 bg-[#1e1e1e] rounded border border-[#2a2a2b] relative">
            <div className="w-24 px-2 text-[11px] font-medium text-slate-400 border-r border-[#2a2a2b] flex items-center gap-1">
              <Film className="w-3 h-3 text-purple-400" /> V1 (Video)
            </div>
            <div className="flex-1 relative h-full p-1 flex">
              {clips.map(clip => {
                const isSelected = selectedClipId === clip.id;
                const widthPercent = (clip.duration / totalDuration) * 100;
                return (
                  <div
                    key={clip.id}
                    onClick={() => setSelectedClipId(clip.id)}
                    className={`h-full rounded px-2 flex items-center justify-between text-xs font-medium cursor-pointer transition-all border ${
                      isSelected ? 'border-white shadow-lg brightness-110' : 'border-black/30 opacity-90'
                    }`}
                    style={{
                      width: `${widthPercent}%`,
                      backgroundColor: clip.color,
                      color: '#ffffff'
                    }}
                  >
                    <span className="truncate">{clip.title}</span>
                    <span className="text-[10px] opacity-80 font-mono">{clip.duration}s</span>
                  </div>
                );
              })}
            </div>
          </div>

          {/* Audio Track (A1) with Waveform Simulation */}
          <div className="flex items-center h-8 bg-[#1e1e1e] rounded border border-[#2a2a2b] relative">
            <div className="w-24 px-2 text-[11px] font-medium text-slate-400 border-r border-[#2a2a2b] flex items-center gap-1">
              <Music className="w-3 h-3 text-emerald-400" /> A1 (Audio)
            </div>
            <div className="flex-1 relative h-full p-0.5 flex items-center bg-[#064e3b]/30 rounded">
              <div className="h-full w-full flex items-center justify-around px-2 overflow-hidden opacity-60">
                {Array.from({ length: 48 }).map((_, i) => (
                  <div
                    key={i}
                    className="w-1 bg-emerald-400 rounded-full"
                    style={{ height: `${20 + Math.sin(i * 0.8) * 60}%` }}
                  />
                ))}
              </div>
            </div>
          </div>

          {/* Red Playhead Marker */}
          <div
            className="absolute top-0 bottom-0 w-0.5 bg-red-500 z-20 pointer-events-none"
            style={{ left: `calc(96px + ${((currentTime / totalDuration) * 100) * (1 - 96 / 800)}%)` }}
          >
            <div className="w-3 h-3 bg-red-500 rotate-45 -translate-x-[5px] -translate-y-1 shadow-md" />
          </div>
        </div>
      </div>
    </div>
  );
}
