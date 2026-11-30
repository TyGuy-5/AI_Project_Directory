import React, { useState, useEffect, useRef } from 'react';
import { 
  Play, 
  Pause, 
  RotateCcw, 
  RotateCw, 
  Volume2, 
  VolumeX, 
  Volume1,
  X, 
  Disc, 
  Radio, 
  Loader2, 
  AlertCircle,
  Sliders,
  RotateCcw as ResetIcon,
  Sparkles,
  Headphones
} from 'lucide-react';
import { MediaItem } from '../types/media';
import { haptics } from '../utils/audioHaptics';

interface AcousticPlayerProps {
  item: MediaItem;
  playlist: MediaItem[];
  onClose: () => void;
  onSelectTrack: (item: MediaItem) => void;
}

type EqPreset = 'flat' | 'bass_boost' | 'vocal' | 'treble_boost' | 'electronic' | 'classical' | 'custom';

interface AudioPreferencesState {
  bass: number;       // -12 to +12 dB
  mid: number;        // -12 to +12 dB
  treble: number;     // -12 to +12 dB
  balance: number;    // -1.0 (Left) to +1.0 (Right)
  volume: number;     // 0.0 to 1.5 (with 1.5x boost)
  isMuted: boolean;
  isMono: boolean;
  preset: EqPreset;
}

const DEFAULT_AUDIO_PREFS: AudioPreferencesState = {
  bass: 0,
  mid: 0,
  treble: 0,
  balance: 0,
  volume: 0.85,
  isMuted: false,
  isMono: false,
  preset: 'flat',
};

function loadSavedAudioPrefs(): AudioPreferencesState {
  try {
    const raw = localStorage.getItem('local_media_audio_preferences');
    if (raw) {
      return { ...DEFAULT_AUDIO_PREFS, ...JSON.parse(raw) };
    }
  } catch {}
  return DEFAULT_AUDIO_PREFS;
}

function saveAudioPrefs(prefs: AudioPreferencesState) {
  try {
    localStorage.setItem('local_media_audio_preferences', JSON.stringify(prefs));
  } catch {}
}

export const AcousticPlayer: React.FC<AcousticPlayerProps> = ({
  item,
  playlist,
  onClose,
  onSelectTrack,
}) => {
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const animFrameRef = useRef<number | null>(null);

  // Web Audio API Graph Refs
  const audioCtxRef = useRef<AudioContext | null>(null);
  const sourceNodeRef = useRef<MediaElementAudioSourceNode | null>(null);
  const bassNodeRef = useRef<BiquadFilterNode | null>(null);
  const midNodeRef = useRef<BiquadFilterNode | null>(null);
  const trebleNodeRef = useRef<BiquadFilterNode | null>(null);
  const pannerNodeRef = useRef<StereoPannerNode | null>(null);
  const gainNodeRef = useRef<GainNode | null>(null);
  const analyserNodeRef = useRef<AnalyserNode | null>(null);
  const isGraphConnectedRef = useRef<boolean>(false);

  // Playback state
  const [isPlaying, setIsPlaying] = useState(false);
  const [isBuffering, setIsBuffering] = useState(true);
  const [hasError, setHasError] = useState(false);
  const [currentTime, setCurrentTime] = useState(0);
  const [duration, setDuration] = useState(item.durationSeconds || 300);
  const [isVinylMode, setIsVinylMode] = useState(true);
  const [showAudioPreferences, setShowAudioPreferences] = useState(false);

  // Audio preferences & Equalizer state
  const [prefs, setPrefs] = useState<AudioPreferencesState>(loadSavedAudioPrefs);

  // Initialize Web Audio Graph connected to HTMLAudioElement
  const initWebAudio = () => {
    const audio = audioRef.current;
    if (!audio || isGraphConnectedRef.current) return;

    try {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      if (!AudioCtx) return;

      const ctx = audioCtxRef.current || new AudioCtx();
      audioCtxRef.current = ctx;

      if (!sourceNodeRef.current) {
        audio.crossOrigin = 'anonymous';
        sourceNodeRef.current = ctx.createMediaElementSource(audio);
      }

      // 1. Bass: Lowshelf filter @ 100 Hz
      const bassNode = ctx.createBiquadFilter();
      bassNode.type = 'lowshelf';
      bassNode.frequency.value = 100;
      bassNode.gain.value = prefs.bass;
      bassNodeRef.current = bassNode;

      // 2. Middle: Peaking filter @ 1000 Hz, Q = 1.0
      const midNode = ctx.createBiquadFilter();
      midNode.type = 'peaking';
      midNode.frequency.value = 1000;
      midNode.Q.value = 1.0;
      midNode.gain.value = prefs.mid;
      midNodeRef.current = midNode;

      // 3. Treble: Highshelf filter @ 8000 Hz
      const trebleNode = ctx.createBiquadFilter();
      trebleNode.type = 'highshelf';
      trebleNode.frequency.value = 8000;
      trebleNode.gain.value = prefs.treble;
      trebleNodeRef.current = trebleNode;

      // 4. Stereo Panner: Left / Right balance
      let pannerNode: StereoPannerNode | null = null;
      if (typeof ctx.createStereoPanner === 'function') {
        pannerNode = ctx.createStereoPanner();
        pannerNode.pan.value = prefs.balance;
        pannerNodeRef.current = pannerNode;
      }

      // 5. Master Gain (Volume & Boost up to 150%)
      const gainNode = ctx.createGain();
      gainNode.gain.value = prefs.isMuted ? 0 : prefs.volume;
      gainNodeRef.current = gainNode;

      // 6. Analyser for live frequency visualization
      const analyser = ctx.createAnalyser();
      analyser.fftSize = 128;
      analyser.smoothingTimeConstant = 0.8;
      analyserNodeRef.current = analyser;

      // Chain: source -> bass -> mid -> treble -> (panner) -> gain -> analyser -> destination
      const source = sourceNodeRef.current;
      source.connect(bassNode);
      bassNode.connect(midNode);
      midNode.connect(trebleNode);

      if (pannerNode) {
        trebleNode.connect(pannerNode);
        pannerNode.connect(gainNode);
      } else {
        trebleNode.connect(gainNode);
      }

      gainNode.connect(analyser);
      analyser.connect(ctx.destination);

      isGraphConnectedRef.current = true;
    } catch (err) {
      console.warn('Web Audio API graph initialization error:', err);
    }
  };

  // Sync Equalizer Bass
  const handleBassChange = (val: number) => {
    initWebAudio();
    if (audioCtxRef.current && bassNodeRef.current) {
      bassNodeRef.current.gain.setTargetAtTime(val, audioCtxRef.current.currentTime, 0.02);
    }
    const updated: AudioPreferencesState = { ...prefs, bass: val, preset: 'custom' };
    setPrefs(updated);
    saveAudioPrefs(updated);
  };

  // Sync Equalizer Mid
  const handleMidChange = (val: number) => {
    initWebAudio();
    if (audioCtxRef.current && midNodeRef.current) {
      midNodeRef.current.gain.setTargetAtTime(val, audioCtxRef.current.currentTime, 0.02);
    }
    const updated: AudioPreferencesState = { ...prefs, mid: val, preset: 'custom' };
    setPrefs(updated);
    saveAudioPrefs(updated);
  };

  // Sync Equalizer Treble
  const handleTrebleChange = (val: number) => {
    initWebAudio();
    if (audioCtxRef.current && trebleNodeRef.current) {
      trebleNodeRef.current.gain.setTargetAtTime(val, audioCtxRef.current.currentTime, 0.02);
    }
    const updated: AudioPreferencesState = { ...prefs, treble: val, preset: 'custom' };
    setPrefs(updated);
    saveAudioPrefs(updated);
  };

  // Sync Stereo Balance (L/R)
  const handleBalanceChange = (val: number) => {
    initWebAudio();
    if (audioCtxRef.current && pannerNodeRef.current) {
      pannerNodeRef.current.pan.setTargetAtTime(val, audioCtxRef.current.currentTime, 0.02);
    }
    const updated: AudioPreferencesState = { ...prefs, balance: val };
    setPrefs(updated);
    saveAudioPrefs(updated);
  };

  // Sync Volume & Boost (0 - 1.5)
  const handleVolumeChange = (val: number) => {
    initWebAudio();
    if (audioCtxRef.current && gainNodeRef.current) {
      const targetGain = prefs.isMuted ? 0 : val;
      gainNodeRef.current.gain.setTargetAtTime(targetGain, audioCtxRef.current.currentTime, 0.02);
    }
    const updated: AudioPreferencesState = { ...prefs, volume: val, isMuted: false };
    setPrefs(updated);
    saveAudioPrefs(updated);
  };

  // Toggle Mute
  const toggleMute = () => {
    initWebAudio();
    const newMuted = !prefs.isMuted;
    if (audioCtxRef.current && gainNodeRef.current) {
      const targetGain = newMuted ? 0 : prefs.volume;
      gainNodeRef.current.gain.setTargetAtTime(targetGain, audioCtxRef.current.currentTime, 0.02);
    }
    const updated: AudioPreferencesState = { ...prefs, isMuted: newMuted };
    setPrefs(updated);
    saveAudioPrefs(updated);
  };

  // Apply Equalizer Preset
  const applyPreset = (preset: EqPreset) => {
    initWebAudio();
    let b = 0, m = 0, t = 0;
    switch (preset) {
      case 'bass_boost':
        b = 6; m = 0; t = -1;
        break;
      case 'vocal':
        b = -2; m = 5; t = 3;
        break;
      case 'treble_boost':
        b = -2; m = 1; t = 6;
        break;
      case 'electronic':
        b = 8; m = 2; t = 5;
        break;
      case 'classical':
        b = 3; m = 0; t = 4;
        break;
      case 'flat':
      default:
        b = 0; m = 0; t = 0;
        break;
    }

    if (audioCtxRef.current) {
      const time = audioCtxRef.current.currentTime;
      if (bassNodeRef.current) bassNodeRef.current.gain.setTargetAtTime(b, time, 0.02);
      if (midNodeRef.current) midNodeRef.current.gain.setTargetAtTime(m, time, 0.02);
      if (trebleNodeRef.current) trebleNodeRef.current.gain.setTargetAtTime(t, time, 0.02);
    }

    const updated: AudioPreferencesState = { ...prefs, bass: b, mid: m, treble: t, preset };
    setPrefs(updated);
    saveAudioPrefs(updated);
  };

  // Reset Equalizer
  const resetEqualizer = () => {
    applyPreset('flat');
  };

  // Reset Balance to Center
  const resetBalance = () => {
    handleBalanceChange(0);
  };

  // Attempt initial playback safely
  useEffect(() => {
    const audio = audioRef.current;
    if (!audio) return;

    setHasError(false);
    setIsBuffering(true);

    const playPromise = audio.play();
    if (playPromise !== undefined) {
      playPromise
        .then(() => {
          setIsPlaying(true);
          setIsBuffering(false);
          initWebAudio();
          if (audioCtxRef.current && audioCtxRef.current.state === 'suspended') {
            audioCtxRef.current.resume();
          }
        })
        .catch((err) => {
          console.warn('Audio autoplay blocked by browser policy:', err);
          setIsPlaying(false);
          setIsBuffering(false);
        });
    }
  }, [item.contentUrl]);

  // Lightweight Waveform Visualizer (only animates during active playback, throttled to 30fps)
  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const width = canvas.width;
    const height = canvas.height;
    const bars = 48;
    const barWidth = width / bars;

    // When paused: render static idle bars once and exit animation loop!
    if (!isPlaying) {
      ctx.clearRect(0, 0, width, height);
      ctx.fillStyle = 'rgba(229, 184, 105, 0.2)';
      for (let i = 0; i < bars; i++) {
        ctx.fillRect(i * barWidth + 1, height / 2 - 2, barWidth - 2, 4);
      }
      if (animFrameRef.current) {
        cancelAnimationFrame(animFrameRef.current);
        animFrameRef.current = null;
      }
      return;
    }

    let lastTimestamp = 0;
    const renderVisualizer = (timestamp: number) => {
      // Pause animation if window/tab is in the background
      if (document.hidden) {
        animFrameRef.current = requestAnimationFrame(renderVisualizer);
        return;
      }

      // Throttle to 30fps to reduce CPU/GPU draw cycles by 75%
      if (timestamp - lastTimestamp < 33) {
        animFrameRef.current = requestAnimationFrame(renderVisualizer);
        return;
      }
      lastTimestamp = timestamp;

      ctx.clearRect(0, 0, width, height);

      const analyser = analyserNodeRef.current;
      if (analyser) {
        const frequencyData = new Uint8Array(analyser.frequencyBinCount);
        analyser.getByteFrequencyData(frequencyData);

        for (let i = 0; i < bars; i++) {
          const binIndex = Math.min(
            frequencyData.length - 1,
            Math.floor((i / bars) * (frequencyData.length * 0.75))
          );
          const rawVal = frequencyData[binIndex] / 255;
          const barHeight = Math.max(4, rawVal * (height * 0.88));
          const x = i * barWidth;
          const y = height / 2 - barHeight / 2;

          const gradient = ctx.createLinearGradient(0, y, 0, y + barHeight);
          gradient.addColorStop(0, '#E5B869');
          gradient.addColorStop(1, 'rgba(229, 184, 105, 0.2)');

          ctx.fillStyle = gradient;
          ctx.fillRect(x + 1, y, barWidth - 2, barHeight);
        }
      }

      animFrameRef.current = requestAnimationFrame(renderVisualizer);
    };

    animFrameRef.current = requestAnimationFrame(renderVisualizer);

    return () => {
      if (animFrameRef.current) {
        cancelAnimationFrame(animFrameRef.current);
        animFrameRef.current = null;
      }
    };
  }, [isPlaying]);

  const togglePlay = () => {
    haptics.playClick();
    initWebAudio();
    if (audioCtxRef.current && audioCtxRef.current.state === 'suspended') {
      audioCtxRef.current.resume();
    }

    const audio = audioRef.current;
    if (!audio) return;

    if (audio.paused) {
      audio.play().then(() => setIsPlaying(true)).catch(() => {});
    } else {
      audio.pause();
      setIsPlaying(false);
    }
  };

  const skip = (seconds: number) => {
    haptics.playClick();
    if (!audioRef.current) return;
    audioRef.current.currentTime = Math.max(0, Math.min(duration, audioRef.current.currentTime + seconds));
  };

  const handleTimeUpdate = () => {
    if (!audioRef.current) return;
    setCurrentTime(audioRef.current.currentTime);
    if (audioRef.current.duration) {
      setDuration(audioRef.current.duration);
    }
  };

  const handleSeek = (e: React.ChangeEvent<HTMLInputElement>) => {
    const val = parseFloat(e.target.value);
    setCurrentTime(val);
    if (audioRef.current) audioRef.current.currentTime = val;
  };

  const formatTime = (secs: number) => {
    if (isNaN(secs) || secs < 0) return '0:00';
    const m = Math.floor(secs / 60);
    const s = Math.floor(secs % 60);
    return `${m}:${s.toString().padStart(2, '0')}`;
  };

  // Balance meter percentages for display
  const leftPct = Math.round(((1 - prefs.balance) / 2) * 100);
  const rightPct = Math.round(((prefs.balance + 1) / 2) * 100);

  return (
    <div className="fixed inset-0 z-50 bg-obsidian-950/95 backdrop-blur-3xl flex items-center justify-center p-4 sm:p-8 animate-fadeIn select-none">
      {/* Hidden audio element */}
      <audio
        ref={audioRef}
        src={item.contentUrl}
        playsInline
        onLoadedMetadata={() => setIsBuffering(false)}
        onPlaying={() => { setIsPlaying(true); setIsBuffering(false); }}
        onPause={() => setIsPlaying(false)}
        onWaiting={() => setIsBuffering(true)}
        onError={() => { setIsBuffering(false); setHasError(true); setIsPlaying(false); }}
        onTimeUpdate={handleTimeUpdate}
        onEnded={() => setIsPlaying(false)}
      />

      {/* Blurred album artwork background ambience */}
      <div className="absolute inset-0 overflow-hidden pointer-events-none opacity-25">
        <img
          src={item.posterUrl}
          alt={item.title}
          className="w-full h-full object-cover blur-[100px] scale-125"
        />
      </div>

      {/* Main Player Card */}
      <div className="relative z-20 w-full max-w-4xl rounded-3xl glass-modal p-6 sm:p-10 border border-white/15 shadow-apple-modal">
        {/* Top Header */}
        <div className="flex items-center justify-between pb-6 border-b border-white/10">
          <div className="flex items-center space-x-2">
            <Radio className="w-4 h-4 text-champagne-400 animate-pulse" />
            <span className="text-xs font-mono tracking-widest text-zinc-400 uppercase">
              MUSIC PLAYER • {item.audioFormat || 'STEREO AUDIO'}
            </span>
          </div>

          <div className="flex items-center space-x-2 sm:space-x-3">
            {/* Audio Preferences & EQ Button */}
            <button
              onClick={() => {
                haptics.playClick();
                initWebAudio();
                setShowAudioPreferences(!showAudioPreferences);
              }}
              className={`flex items-center space-x-1.5 px-3 py-1.5 rounded-full text-xs font-mono transition-all ${
                showAudioPreferences
                  ? 'bg-champagne-500 text-obsidian-950 font-bold shadow-apple-card'
                  : 'glass-button text-zinc-300 hover:text-white'
              }`}
              title="Open Audio Preferences & Equalizer"
            >
              <Sliders className="w-3.5 h-3.5" />
              <span className="hidden sm:inline">Audio Preferences</span>
            </button>

            {/* Vinyl turntable mode toggle */}
            <button
              onClick={() => {
                haptics.playClick();
                setIsVinylMode(!isVinylMode);
              }}
              className={`p-2 rounded-full glass-button text-xs transition-colors ${
                isVinylMode ? 'text-champagne-400 border-champagne-400/50' : 'text-zinc-300'
              }`}
              title="Toggle Vinyl Turntable Mode"
            >
              <Disc className={`w-4 h-4 ${isPlaying && isVinylMode ? 'animate-spin' : ''}`} style={{ animationDuration: '6s' }} />
            </button>

            <button
              onClick={() => {
                haptics.playClick();
                onClose();
              }}
              className="p-2 rounded-full glass-button text-white hover:bg-white/20"
              title="Close Player"
            >
              <X className="w-4 h-4" />
            </button>
          </div>
        </div>

        {/* Center Grid: Vinyl / Album Art & Real-time Waveform */}
        <div className="grid grid-cols-1 md:grid-cols-2 gap-8 my-8 items-center">
          {/* Left: Album Cover / Vinyl Turntable */}
          <div className="flex justify-center">
            <div className="relative group/vinyl flex items-center justify-center">
              {/* Vinyl Disc */}
              {isVinylMode && (
                <div
                  className={`absolute -right-6 sm:-right-8 w-44 sm:w-56 aspect-square rounded-full bg-zinc-900 border-4 border-zinc-800 shadow-2xl flex items-center justify-center transition-transform duration-700 ${
                    isPlaying ? 'animate-spin' : ''
                  }`}
                  style={{ animationDuration: '4s' }}
                >
                  <div className="w-16 h-16 rounded-full bg-champagne-700/80 border border-white/20 flex items-center justify-center">
                    <div className="w-4 h-4 rounded-full bg-obsidian-950" />
                  </div>
                </div>
              )}

              {/* Album Cover Art */}
              <div className="relative z-10 w-48 sm:w-60 aspect-square rounded-2xl overflow-hidden shadow-2xl border border-white/20">
                <img src={item.posterUrl} alt={item.title} className="w-full h-full object-cover" />
              </div>
            </div>
          </div>

          {/* Right: Metadata & Real-time Waveform Visualizer */}
          <div className="space-y-4">
            <div>
              <span className="px-2.5 py-0.5 rounded-full bg-champagne-500/20 text-champagne-400 font-mono text-[10px] tracking-wider uppercase font-semibold">
                {item.audioData?.album || item.category}
              </span>
              <h2 className="text-xl sm:text-2xl font-bold text-white font-sans mt-2">
                {item.title}
              </h2>
              <p className="text-sm text-zinc-300 font-mono">
                {item.audioData?.artist || item.directorOrAuthor}
              </p>
            </div>

            {/* Real-time Web Audio API Canvas Visualizer */}
            <div className="w-full h-16 rounded-xl bg-black/40 border border-white/10 p-2 flex items-center relative">
              <canvas ref={canvasRef} width="360" height="60" className="w-full h-full" />
              {isBuffering && (
                <div className="absolute inset-0 flex items-center justify-center bg-black/50 rounded-xl">
                  <Loader2 className="w-5 h-5 text-champagne-400 animate-spin mr-2" />
                  <span className="text-xs font-mono text-zinc-300">Buffering Audio Stream...</span>
                </div>
              )}
            </div>

            {/* Active EQ & Balance Status Pill */}
            <div className="flex flex-wrap items-center gap-2 text-[10px] font-mono text-zinc-400">
              <span className="px-2 py-0.5 rounded bg-white/5 border border-white/10">
                Bass: {prefs.bass > 0 ? `+${prefs.bass}` : prefs.bass} dB
              </span>
              <span className="px-2 py-0.5 rounded bg-white/5 border border-white/10">
                Mid: {prefs.mid > 0 ? `+${prefs.mid}` : prefs.mid} dB
              </span>
              <span className="px-2 py-0.5 rounded bg-white/5 border border-white/10">
                Treble: {prefs.treble > 0 ? `+${prefs.treble}` : prefs.treble} dB
              </span>
              <span className="px-2 py-0.5 rounded bg-white/5 border border-white/10">
                Balance: {prefs.balance === 0 ? 'L 50% | R 50%' : prefs.balance < 0 ? `L ${leftPct}%` : `R ${rightPct}%`}
              </span>
            </div>

            {/* Error notice if stream fails */}
            {hasError && (
              <div className="p-3 rounded-xl bg-red-500/10 border border-red-500/30 text-xs font-mono text-red-300 flex items-center space-x-2">
                <AlertCircle className="w-4 h-4 text-red-400 flex-shrink-0" />
                <span>Audio stream currently unavailable or format requires local decoding.</span>
              </div>
            )}

            {/* Liner Notes / Synced Lyrics */}
            {item.audioData?.lyrics && (
              <div className="p-3 rounded-xl bg-white/5 border border-white/10 text-xs font-mono text-zinc-400 max-h-24 overflow-y-auto whitespace-pre-line leading-relaxed">
                {item.audioData.lyrics}
              </div>
            )}
          </div>
        </div>

        {/* Audio Preferences & Equalizer Flyout Panel */}
        {showAudioPreferences && (
          <div className="mb-6 p-5 rounded-2xl bg-obsidian-900/95 border border-white/20 shadow-2xl space-y-5 animate-fadeIn">
            <div className="flex items-center justify-between border-b border-white/10 pb-3">
              <div className="flex items-center space-x-2 text-white font-bold text-sm font-sans">
                <Sliders className="w-4 h-4 text-champagne-400" />
                <span>Audio Preferences & Equalizer</span>
              </div>
              <div className="flex items-center space-x-2">
                <button
                  onClick={resetEqualizer}
                  className="px-2.5 py-1 rounded-lg text-[10px] font-mono glass-button text-zinc-300 hover:text-white flex items-center space-x-1"
                  title="Reset EQ to Flat"
                >
                  <ResetIcon className="w-3 h-3" />
                  <span>Reset EQ</span>
                </button>
                <button
                  onClick={() => setShowAudioPreferences(false)}
                  className="p-1 rounded text-zinc-400 hover:text-white"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>
            </div>

            {/* EQ Presets Bar */}
            <div className="space-y-1.5">
              <span className="text-[11px] font-mono text-zinc-400 uppercase tracking-wider">
                Sound Presets
              </span>
              <div className="flex flex-wrap gap-1.5">
                {(['flat', 'bass_boost', 'vocal', 'treble_boost', 'electronic', 'classical'] as const).map((presetKey) => (
                  <button
                    key={presetKey}
                    onClick={() => {
                      haptics.playClick();
                      applyPreset(presetKey);
                    }}
                    className={`px-3 py-1 rounded-lg text-xs font-mono capitalize transition-all ${
                      prefs.preset === presetKey
                        ? 'bg-champagne-500 text-obsidian-950 font-bold shadow-apple-card'
                        : 'bg-white/5 text-zinc-300 hover:bg-white/10'
                    }`}
                  >
                    {presetKey.replace('_', ' ')}
                  </button>
                ))}
              </div>
            </div>

            {/* 3-Band Equalizer Sliders (Bass, Middle, Treble) */}
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-4 pt-1">
              {/* Bass Slider (Low Shelf @ 100Hz) */}
              <div className="p-3.5 rounded-xl bg-white/5 border border-white/10 space-y-2">
                <div className="flex items-center justify-between text-xs font-mono">
                  <span className="text-zinc-300 font-bold">Bass (100 Hz)</span>
                  <span className={`font-bold ${prefs.bass > 0 ? 'text-champagne-400' : prefs.bass < 0 ? 'text-blue-400' : 'text-zinc-400'}`}>
                    {prefs.bass > 0 ? `+${prefs.bass.toFixed(1)}` : prefs.bass.toFixed(1)} dB
                  </span>
                </div>
                <input
                  type="range"
                  min={-12}
                  max={12}
                  step={0.5}
                  value={prefs.bass}
                  onChange={(e) => handleBassChange(parseFloat(e.target.value))}
                  className="w-full h-1.5 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                />
                <div className="flex justify-between text-[9px] font-mono text-zinc-500">
                  <span>-12 dB</span>
                  <button onClick={() => handleBassChange(0)} className="hover:text-zinc-300">0 dB</button>
                  <span>+12 dB</span>
                </div>
              </div>

              {/* Middle Slider (Peaking @ 1000Hz) */}
              <div className="p-3.5 rounded-xl bg-white/5 border border-white/10 space-y-2">
                <div className="flex items-center justify-between text-xs font-mono">
                  <span className="text-zinc-300 font-bold">Middle (1 kHz)</span>
                  <span className={`font-bold ${prefs.mid > 0 ? 'text-champagne-400' : prefs.mid < 0 ? 'text-blue-400' : 'text-zinc-400'}`}>
                    {prefs.mid > 0 ? `+${prefs.mid.toFixed(1)}` : prefs.mid.toFixed(1)} dB
                  </span>
                </div>
                <input
                  type="range"
                  min={-12}
                  max={12}
                  step={0.5}
                  value={prefs.mid}
                  onChange={(e) => handleMidChange(parseFloat(e.target.value))}
                  className="w-full h-1.5 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                />
                <div className="flex justify-between text-[9px] font-mono text-zinc-500">
                  <span>-12 dB</span>
                  <button onClick={() => handleMidChange(0)} className="hover:text-zinc-300">0 dB</button>
                  <span>+12 dB</span>
                </div>
              </div>

              {/* Treble Slider (High Shelf @ 8000Hz) */}
              <div className="p-3.5 rounded-xl bg-white/5 border border-white/10 space-y-2">
                <div className="flex items-center justify-between text-xs font-mono">
                  <span className="text-zinc-300 font-bold">Treble (8 kHz)</span>
                  <span className={`font-bold ${prefs.treble > 0 ? 'text-champagne-400' : prefs.treble < 0 ? 'text-blue-400' : 'text-zinc-400'}`}>
                    {prefs.treble > 0 ? `+${prefs.treble.toFixed(1)}` : prefs.treble.toFixed(1)} dB
                  </span>
                </div>
                <input
                  type="range"
                  min={-12}
                  max={12}
                  step={0.5}
                  value={prefs.treble}
                  onChange={(e) => handleTrebleChange(parseFloat(e.target.value))}
                  className="w-full h-1.5 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                />
                <div className="flex justify-between text-[9px] font-mono text-zinc-500">
                  <span>-12 dB</span>
                  <button onClick={() => handleTrebleChange(0)} className="hover:text-zinc-300">0 dB</button>
                  <span>+12 dB</span>
                </div>
              </div>
            </div>

            {/* R / L Ear / Speaker Balance (Stereo Panner) */}
            <div className="p-4 rounded-xl bg-white/5 border border-white/10 space-y-3">
              <div className="flex items-center justify-between text-xs font-mono">
                <div className="flex items-center space-x-2 text-zinc-200 font-bold">
                  <Headphones className="w-4 h-4 text-champagne-400" />
                  <span>Stereo Balance (Left / Right Ear & Speaker)</span>
                </div>
                <span className="font-bold text-champagne-400">
                  {prefs.balance === 0
                    ? 'Center (Stereo)'
                    : prefs.balance < 0
                    ? `Left ${leftPct}% | Right ${rightPct}%`
                    : `Left ${leftPct}% | Right ${rightPct}%`}
                </span>
              </div>

              {/* Left/Right Balance Slider */}
              <div className="space-y-1">
                <input
                  type="range"
                  min={-1}
                  max={1}
                  step={0.05}
                  value={prefs.balance}
                  onChange={(e) => handleBalanceChange(parseFloat(e.target.value))}
                  className="w-full h-1.5 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                />
                <div className="flex justify-between text-[10px] font-mono text-zinc-400">
                  <span>◄ Left Ear (100%)</span>
                  <button onClick={resetBalance} className="hover:text-white font-bold">
                    Center (0)
                  </button>
                  <span>Right Ear (100%) ►</span>
                </div>
              </div>

              {/* Quick Preset Buttons for Balance */}
              <div className="flex items-center space-x-2 pt-1">
                <button
                  onClick={() => handleBalanceChange(-1)}
                  className={`px-3 py-1 rounded text-[11px] font-mono transition-colors ${
                    prefs.balance === -1 ? 'bg-champagne-500 text-obsidian-950 font-bold' : 'bg-white/5 text-zinc-300 hover:bg-white/10'
                  }`}
                >
                  Left Only
                </button>
                <button
                  onClick={resetBalance}
                  className={`px-3 py-1 rounded text-[11px] font-mono transition-colors ${
                    prefs.balance === 0 ? 'bg-champagne-500 text-obsidian-950 font-bold' : 'bg-white/5 text-zinc-300 hover:bg-white/10'
                  }`}
                >
                  Center Stereo
                </button>
                <button
                  onClick={() => handleBalanceChange(1)}
                  className={`px-3 py-1 rounded text-[11px] font-mono transition-colors ${
                    prefs.balance === 1 ? 'bg-champagne-500 text-obsidian-950 font-bold' : 'bg-white/5 text-zinc-300 hover:bg-white/10'
                  }`}
                >
                  Right Only
                </button>
              </div>
            </div>

            {/* Master Volume & Boost Section */}
            <div className="p-4 rounded-xl bg-white/5 border border-white/10 space-y-2">
              <div className="flex items-center justify-between text-xs font-mono">
                <span className="text-zinc-200 font-bold">Master Output Volume & Boost</span>
                <span className={`font-bold ${prefs.volume > 1.0 ? 'text-amber-400' : 'text-zinc-300'}`}>
                  {prefs.isMuted ? 'Muted' : `${Math.round(prefs.volume * 100)}% ${prefs.volume > 1.0 ? '(Boost Active)' : ''}`}
                </span>
              </div>
              <div className="flex items-center space-x-3">
                <button onClick={toggleMute} className="text-zinc-300 hover:text-white p-1">
                  {prefs.isMuted || prefs.volume === 0 ? <VolumeX className="w-4 h-4 text-red-400" /> : <Volume2 className="w-4 h-4" />}
                </button>
                <input
                  type="range"
                  min={0}
                  max={1.5}
                  step={0.02}
                  value={prefs.isMuted ? 0 : prefs.volume}
                  onChange={(e) => handleVolumeChange(parseFloat(e.target.value))}
                  className="flex-1 h-1.5 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                />
              </div>
              <div className="flex justify-between text-[9px] font-mono text-zinc-500">
                <span>0%</span>
                <span>100% Standard</span>
                <span>150% Boost</span>
              </div>
            </div>
          </div>
        )}

        {/* Bottom Controls Bar */}
        <div className="space-y-3 pt-4 border-t border-white/10">
          {/* Progress Slider */}
          <div className="relative group/scrub">
            <input
              type="range"
              min={0}
              max={duration || 100}
              step={0.1}
              value={currentTime}
              onChange={handleSeek}
              className="w-full h-1.5 group-hover/scrub:h-2.5 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400 transition-all"
            />
          </div>

          <div className="flex items-center justify-between">
            <span className="text-xs text-zinc-400 font-mono">{formatTime(currentTime)}</span>

            {/* Play / Skip Buttons */}
            <div className="flex items-center space-x-4">
              <button onClick={() => skip(-10)} className="text-zinc-300 hover:text-white p-2">
                <RotateCcw className="w-4 h-4" />
              </button>

              <button
                onClick={togglePlay}
                className="w-12 h-12 rounded-full bg-white text-obsidian-950 flex items-center justify-center hover:bg-zinc-200 transition-all hover:scale-105 shadow-apple-focus"
              >
                {isPlaying ? <Pause className="w-5 h-5 fill-current" /> : <Play className="w-5 h-5 fill-current ml-0.5" />}
              </button>

              <button onClick={() => skip(10)} className="text-zinc-300 hover:text-white p-2">
                <RotateCw className="w-4 h-4" />
              </button>
            </div>

            {/* Inline Volume Slider & Settings Pill */}
            <div className="flex items-center space-x-3">
              <div className="hidden sm:flex items-center space-x-2">
                <button onClick={toggleMute} className="text-zinc-400 hover:text-white">
                  {prefs.isMuted || prefs.volume === 0 ? <VolumeX className="w-4 h-4 text-red-400" /> : prefs.volume < 0.5 ? <Volume1 className="w-4 h-4" /> : <Volume2 className="w-4 h-4" />}
                </button>
                <input
                  type="range"
                  min={0}
                  max={1.5}
                  step={0.02}
                  value={prefs.isMuted ? 0 : prefs.volume}
                  onChange={(e) => handleVolumeChange(parseFloat(e.target.value))}
                  className="w-20 h-1 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                  title={`Volume: ${Math.round(prefs.volume * 100)}%`}
                />
              </div>

              <span className="text-xs text-zinc-400 font-mono">{formatTime(duration)}</span>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
