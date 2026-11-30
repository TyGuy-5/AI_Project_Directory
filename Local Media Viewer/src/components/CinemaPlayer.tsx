import React, { useState, useEffect, useRef } from 'react';
import { 
  Play, 
  Pause, 
  RotateCcw, 
  RotateCw, 
  Volume2, 
  VolumeX, 
  Maximize, 
  Minimize, 
  Settings, 
  X, 
  ListFilter,
  AlertCircle,
  RefreshCw,
  Loader2,
  ExternalLink,
  FolderOpen,
  Cpu,
  Sliders,
  SlidersHorizontal,
  Headphones,
  Sun,
  Contrast,
  Sparkles,
  Zap,
  Volume1,
  RotateCcw as ResetIcon
} from 'lucide-react';
import { MediaItem } from '../types/media';
import { haptics } from '../utils/audioHaptics';

interface CinemaPlayerProps {
  item: MediaItem;
  onClose: () => void;
  onUpdateProgress: (id: string, progress: number, positionSeconds: number) => void;
}

export const CinemaPlayer: React.FC<CinemaPlayerProps> = ({
  item,
  onClose,
  onUpdateProgress,
}) => {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const containerRef = useRef<HTMLDivElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);

  const initialSource = item.contentUrl || item.previewVideoUrl || '/sample_cinema.mp4';
  const [activeSource, setActiveSource] = useState<string>(initialSource);

  const [isPlaying, setIsPlaying] = useState(false);
  const [isBuffering, setIsBuffering] = useState(true);
  const [hasError, setHasError] = useState(false);
  const [errorMessage, setErrorMessage] = useState('');
  const [needsUserGesture, setNeedsUserGesture] = useState(false);

  const [currentTime, setCurrentTime] = useState(0);
  const [duration, setDuration] = useState(item.durationSeconds || 100);
  const [volume, setVolume] = useState(0.85);
  const [isMuted, setIsMuted] = useState(false);
  const [isFullscreen, setIsFullscreen] = useState(false);
  const [showControls, setShowControls] = useState(true);
  const [playbackSpeed, setPlaybackSpeed] = useState(1);
  const [aspectRatio, setAspectRatio] = useState<'fit' | 'cinemascope' | 'imax'>('fit');
  const [showSettings, setShowSettings] = useState(false);
  const [settingsTab, setSettingsTab] = useState<'video' | 'audio'>('video');
  const [showChapters, setShowChapters] = useState(false);
  const [ambientGlow, setAmbientGlow] = useState(false);
  const [ambientRgb, setAmbientRgb] = useState('rgba(212, 175, 55, 0.25)');

  // Video Encoding Profile State
  const [encodingProfile, setEncodingProfile] = useState<'original' | '1080p' | '720p' | '480p' | 'hevc'>('original');

  // Video Picture Adjustments (GPU CSS Filters)
  const [brightness, setBrightness] = useState(100);
  const [contrast, setContrast] = useState(100);
  const [saturation, setSaturation] = useState(100);

  // Audio Equalizer & Balance State in Video Player
  const [audioBass, setAudioBass] = useState(0);       // -12 to +12 dB
  const [audioMid, setAudioMid] = useState(0);         // -12 to +12 dB
  const [audioTreble, setAudioTreble] = useState(0);   // -12 to +12 dB
  const [audioBalance, setAudioBalance] = useState(0); // -1.0 (Left) to +1.0 (Right)
  const [volumeBoost, setVolumeBoost] = useState(1.0);  // 1.0 to 2.0 (dialogue boost)

  // Web Audio API refs for video element
  const videoAudioCtxRef = useRef<AudioContext | null>(null);
  const videoSourceNodeRef = useRef<MediaElementAudioSourceNode | null>(null);
  const videoBassNodeRef = useRef<BiquadFilterNode | null>(null);
  const videoMidNodeRef = useRef<BiquadFilterNode | null>(null);
  const videoTrebleNodeRef = useRef<BiquadFilterNode | null>(null);
  const videoPannerNodeRef = useRef<StereoPannerNode | null>(null);
  const videoGainNodeRef = useRef<GainNode | null>(null);
  const isVideoAudioConnectedRef = useRef(false);

  // Lazy initialize Web Audio API for video element
  const initVideoAudio = () => {
    const video = videoRef.current;
    if (!video || isVideoAudioConnectedRef.current) return;

    try {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      if (!AudioCtx) return;

      const ctx = videoAudioCtxRef.current || new AudioCtx();
      videoAudioCtxRef.current = ctx;

      if (!videoSourceNodeRef.current) {
        video.crossOrigin = 'anonymous';
        videoSourceNodeRef.current = ctx.createMediaElementSource(video);
      }

      const bass = ctx.createBiquadFilter();
      bass.type = 'lowshelf';
      bass.frequency.value = 100;
      bass.gain.value = audioBass;
      videoBassNodeRef.current = bass;

      const mid = ctx.createBiquadFilter();
      mid.type = 'peaking';
      mid.frequency.value = 1000;
      mid.Q.value = 1.0;
      mid.gain.value = audioMid;
      videoMidNodeRef.current = mid;

      const treble = ctx.createBiquadFilter();
      treble.type = 'highshelf';
      treble.frequency.value = 8000;
      treble.gain.value = audioTreble;
      videoTrebleNodeRef.current = treble;

      let panner: StereoPannerNode | null = null;
      if (typeof ctx.createStereoPanner === 'function') {
        panner = ctx.createStereoPanner();
        panner.pan.value = audioBalance;
        videoPannerNodeRef.current = panner;
      }

      const gain = ctx.createGain();
      gain.gain.value = volumeBoost;
      videoGainNodeRef.current = gain;

      const src = videoSourceNodeRef.current;
      src.connect(bass);
      bass.connect(mid);
      mid.connect(treble);

      if (panner) {
        treble.connect(panner);
        panner.connect(gain);
      } else {
        treble.connect(gain);
      }

      gain.connect(ctx.destination);
      isVideoAudioConnectedRef.current = true;
    } catch (err) {
      console.warn('Video Web Audio API initialization notice:', err);
    }
  };

  // Adjust Video Equalizer Bass
  const handleAudioBassChange = (val: number) => {
    initVideoAudio();
    if (videoAudioCtxRef.current && videoBassNodeRef.current) {
      videoBassNodeRef.current.gain.setTargetAtTime(val, videoAudioCtxRef.current.currentTime, 0.02);
    }
    setAudioBass(val);
  };

  // Adjust Video Equalizer Mid
  const handleAudioMidChange = (val: number) => {
    initVideoAudio();
    if (videoAudioCtxRef.current && videoMidNodeRef.current) {
      videoMidNodeRef.current.gain.setTargetAtTime(val, videoAudioCtxRef.current.currentTime, 0.02);
    }
    setAudioMid(val);
  };

  // Adjust Video Equalizer Treble
  const handleAudioTrebleChange = (val: number) => {
    initVideoAudio();
    if (videoAudioCtxRef.current && videoTrebleNodeRef.current) {
      videoTrebleNodeRef.current.gain.setTargetAtTime(val, videoAudioCtxRef.current.currentTime, 0.02);
    }
    setAudioTreble(val);
  };

  // Adjust Video Stereo Balance
  const handleAudioBalanceChange = (val: number) => {
    initVideoAudio();
    if (videoAudioCtxRef.current && videoPannerNodeRef.current) {
      videoPannerNodeRef.current.pan.setTargetAtTime(val, videoAudioCtxRef.current.currentTime, 0.02);
    }
    setAudioBalance(val);
  };

  // Adjust Video Dialogue / Volume Boost
  const handleVolumeBoostChange = (val: number) => {
    initVideoAudio();
    if (videoAudioCtxRef.current && videoGainNodeRef.current) {
      videoGainNodeRef.current.gain.setTargetAtTime(val, videoAudioCtxRef.current.currentTime, 0.02);
    }
    setVolumeBoost(val);
  };

  // Switch Video Encoding Profile
  const handleSwitchEncoding = (profile: 'original' | '1080p' | '720p' | '480p' | 'hevc') => {
    haptics.playClick();
    setEncodingProfile(profile);
    const curTime = videoRef.current ? videoRef.current.currentTime : currentTime;

    if (profile === 'original') {
      const fresh = item.contentUrl || item.previewVideoUrl || '/sample_cinema.mp4';
      setActiveSource(fresh);
      if (videoRef.current) {
        videoRef.current.currentTime = curTime;
      }
    } else {
      const targetPath = item.localPath || (item.contentUrl?.startsWith('/api/fs/stream?path=') ? item.contentUrl.replace('/api/fs/stream?path=', '') : '');
      if (targetPath) {
        const quality = profile === 'hevc' ? '1080p' : profile;
        const codec = profile === 'hevc' ? 'hevc' : 'h264';
        const newUrl = `/api/fs/stream?path=${encodeURIComponent(targetPath)}&quality=${quality}&codec=${codec}&encode=1&ss=${Math.floor(curTime)}`;
        setActiveSource(newUrl);
      }
    }
    setIsBuffering(true);
  };

  // Reset Picture Settings
  const resetPictureSettings = () => {
    setBrightness(100);
    setContrast(100);
    setSaturation(100);
  };

  // Reset Video Audio Equalizer
  const resetVideoAudio = () => {
    handleAudioBassChange(0);
    handleAudioMidChange(0);
    handleAudioTrebleChange(0);
    handleAudioBalanceChange(0);
    handleVolumeBoostChange(1.0);
  };

  const controlsTimeoutRef = useRef<NodeJS.Timeout | null>(null);

  // Keep activeSource synced with item
  useEffect(() => {
    const freshSource = item.contentUrl || item.previewVideoUrl || '/sample_cinema.mp4';
    setActiveSource(freshSource);
    setCurrentTime(0);
    setHasError(false);
    setIsBuffering(true);
  }, [item.id, item.contentUrl]);

  // Safe playback start after media can play
  useEffect(() => {
    const video = videoRef.current;
    if (!video) return;

    setHasError(false);
    setIsBuffering(true);

    let isMounted = true;

    const attemptPlay = () => {
      if (!isMounted) return;
      setIsBuffering(false);
      const playPromise = video.play();
      if (playPromise !== undefined) {
        playPromise
          .then(() => {
            if (isMounted) {
              setIsPlaying(true);
              setIsBuffering(false);
              setNeedsUserGesture(false);
            }
          })
          .catch((err) => {
            console.warn('Autoplay prevented by browser:', err);
            if (isMounted) {
              setIsPlaying(false);
              setIsBuffering(false);
              setNeedsUserGesture(true);
            }
          });
      }
    };

    // If video is already ready to play, start immediately
    if (video.readyState >= 3) {
      attemptPlay();
    } else {
      video.addEventListener('canplay', attemptPlay, { once: true });
    }

    return () => {
      isMounted = false;
      video.removeEventListener('canplay', attemptPlay);
    };
  }, [activeSource]);

  // Safe seek after metadata loaded
  const handleLoadedMetadata = () => {
    const video = videoRef.current;
    if (!video) return;

    setIsBuffering(false);
    const dur = video.duration || item.durationSeconds || 100;
    setDuration(dur);

    if (item.playbackPositionSeconds && item.playbackPositionSeconds > 2 && item.playbackPositionSeconds < dur - 5) {
      try {
        video.currentTime = item.playbackPositionSeconds;
      } catch (e) {
        console.warn('Could not seek to saved position', e);
      }
    }
  };

  const handleLoadedData = () => {
    setIsBuffering(false);
  };

  const handleCanPlay = () => {
    setIsBuffering(false);
  };

  const handlePlaying = () => {
    setIsPlaying(true);
    setIsBuffering(false);
    setNeedsUserGesture(false);
  };

  const handlePause = () => {
    setIsPlaying(false);
    setIsBuffering(false);
  };

  const handleWaiting = () => {
    if (isPlaying) {
      setIsBuffering(true);
    }
  };

  const handleError = () => {
    setIsBuffering(false);
    setIsPlaying(false);
    setHasError(true);

    const code = videoRef.current?.error?.code;
    let msg = 'This high-definition master file can be played directly in your Mac video player (QuickTime / IINA / VLC).';
    if (code === 4) {
      msg = item.localPath
        ? 'This high-definition master file can be opened directly in your default Mac video player (QuickTime / IINA / VLC) for smooth hardware playback.'
        : 'Video stream could not be decoded. Switched to offline high-definition master.';
    } else if (code === 2) {
      msg = 'Network connection error while buffering stream.';
    }
    setErrorMessage(msg);
  };

  // Lightweight Ambient Lighting (throttled to 1.5s and paused when tab is inactive)
  useEffect(() => {
    if (!ambientGlow) return;
    const interval = setInterval(() => {
      if (document.hidden) return;
      const video = videoRef.current;
      const canvas = canvasRef.current;
      if (!video || !canvas || video.paused || video.ended || video.readyState < 2) return;

      try {
        const ctx = canvas.getContext('2d', { willReadFrequently: true });
        if (ctx) {
          ctx.drawImage(video, 0, 0, 16, 9);
          const pixel = ctx.getImageData(8, 4, 1, 1).data;
          setAmbientRgb(`rgba(${pixel[0]}, ${pixel[1]}, ${pixel[2]}, 0.35)`);
        }
      } catch {}
    }, 1500);

    return () => clearInterval(interval);
  }, [ambientGlow]);

  const handleMouseMove = () => {
    setShowControls(true);
    if (controlsTimeoutRef.current) clearTimeout(controlsTimeoutRef.current);
    controlsTimeoutRef.current = setTimeout(() => {
      if (isPlaying && !hasError && !needsUserGesture) {
        setShowControls(false);
      }
    }, 3200);
  };

  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === ' ' || e.key === 'k') {
        e.preventDefault();
        togglePlay();
      } else if (e.key === 'ArrowLeft' || e.key === 'j') {
        e.preventDefault();
        skip(-10);
      } else if (e.key === 'ArrowRight' || e.key === 'l') {
        e.preventDefault();
        skip(10);
      } else if (e.key === 'f') {
        e.preventDefault();
        toggleFullscreen();
      } else if (e.key === 'm') {
        e.preventDefault();
        toggleMute();
      } else if (e.key === 'Escape') {
        if (!isFullscreen) {
          onClose();
        }
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [isPlaying, isFullscreen, duration]);

  const togglePlay = () => {
    haptics.playClick();
    const video = videoRef.current;
    if (!video) return;

    if (video.paused) {
      const playPromise = video.play();
      if (playPromise !== undefined) {
        playPromise
          .then(() => {
            setIsPlaying(true);
            setIsBuffering(false);
            setNeedsUserGesture(false);
          })
          .catch((err) => {
            console.warn('Play failed', err);
            setIsBuffering(false);
            setNeedsUserGesture(true);
          });
      }
    } else {
      video.pause();
      setIsPlaying(false);
      setIsBuffering(false);
    }
  };

  const skip = (seconds: number) => {
    haptics.playClick();
    if (!videoRef.current) return;
    videoRef.current.currentTime = Math.max(0, Math.min(duration, videoRef.current.currentTime + seconds));
  };

  const handleTimeUpdate = () => {
    if (!videoRef.current) return;
    if (isBuffering) setIsBuffering(false);
    const cur = videoRef.current.currentTime;
    const dur = videoRef.current.duration || duration;
    setCurrentTime(cur);
    setDuration(dur);
    if (dur > 0) {
      const prog = cur / dur;
      onUpdateProgress(item.id, prog, cur);
    }
  };

  const handleSeek = (e: React.ChangeEvent<HTMLInputElement>) => {
    const time = parseFloat(e.target.value);
    setCurrentTime(time);
    if (videoRef.current && !activeSource.includes('transmux=1') && !activeSource.includes('encode=1')) {
      videoRef.current.currentTime = time;
    }
  };

  const handleSeekEnd = () => {
    if (activeSource.includes('transmux=1') || activeSource.includes('encode=1')) {
      try {
        const u = new URL(activeSource, window.location.origin);
        u.searchParams.set('ss', String(Math.floor(currentTime)));
        setActiveSource(u.pathname + u.search);
        setIsBuffering(true);
      } catch {}
    } else if (videoRef.current) {
      videoRef.current.currentTime = currentTime;
    }
  };

  const toggleMute = () => {
    haptics.playClick();
    if (!videoRef.current) return;
    videoRef.current.muted = !isMuted;
    setIsMuted(!isMuted);
  };

  const handleVolumeChange = (e: React.ChangeEvent<HTMLInputElement>) => {
    const val = parseFloat(e.target.value);
    setVolume(val);
    if (videoRef.current) {
      videoRef.current.volume = val;
      videoRef.current.muted = val === 0;
      setIsMuted(val === 0);
    }
  };

  const toggleFullscreen = () => {
    haptics.playClick();
    if (!containerRef.current) return;
    if (!document.fullscreenElement) {
      containerRef.current.requestFullscreen().then(() => setIsFullscreen(true)).catch(() => {});
    } else {
      document.exitFullscreen().then(() => setIsFullscreen(false)).catch(() => {});
    }
  };

  const retryPlayback = () => {
    haptics.playClick();
    setHasError(false);
    setIsBuffering(true);
    if (videoRef.current) {
      videoRef.current.load();
      videoRef.current.play().then(() => setIsPlaying(true)).catch(() => {});
    }
  };

  // Transmux on the fly via FFmpeg for MKV / AVI / AC3 containers
  const triggerFFmpegTransmux = () => {
    haptics.playClick();
    if (item.localPath) {
      const newUrl = `/api/fs/stream?path=${encodeURIComponent(item.localPath)}&transmux=1`;
      setActiveSource(newUrl);
      setHasError(false);
      setIsBuffering(true);
    }
  };

  // Open with Mac default player (QuickTime / IINA / VLC)
  const openInSystemPlayer = () => {
    haptics.playClick();
    if (item.localPath) {
      fetch(`/api/fs/open?path=${encodeURIComponent(item.localPath)}`).catch(() => {});
    }
  };

  // Reveal file in macOS Finder
  const revealInFinder = () => {
    haptics.playClick();
    if (item.localPath) {
      fetch(`/api/fs/reveal?path=${encodeURIComponent(item.localPath)}`).catch(() => {});
    }
  };

  // Switch to offline local sample video
  const playOfflineSample = () => {
    haptics.playClick();
    setActiveSource('/sample_cinema.mp4');
    setHasError(false);
    setIsBuffering(true);
  };

  const formatTime = (seconds: number) => {
    if (isNaN(seconds) || seconds < 0) return '0:00';
    const h = Math.floor(seconds / 3600);
    const m = Math.floor((seconds % 3600) / 60);
    const s = Math.floor(seconds % 60);
    if (h > 0) {
      return `${h}:${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}`;
    }
    return `${m}:${s.toString().padStart(2, '0')}`;
  };

  const getAspectClass = () => {
    switch (aspectRatio) {
      case 'cinemascope':
        return 'aspect-[2.39/1] max-w-full';
      case 'imax':
        return 'aspect-[1.90/1] max-w-full';
      case 'fit':
      default:
        return 'max-h-screen max-w-full';
    }
  };

  return (
    <div
      ref={containerRef}
      onMouseMove={handleMouseMove}
      className="fixed inset-0 z-50 bg-black flex items-center justify-center overflow-hidden select-none"
    >
      <canvas ref={canvasRef} width="16" height="9" className="hidden" />

      {ambientGlow && (
        <div
          className="absolute inset-0 pointer-events-none transition-all duration-700 blur-[90px] opacity-75"
          style={{ background: `radial-gradient(circle at center, ${ambientRgb} 0%, transparent 80%)` }}
        />
      )}

      {/* Video Element Container */}
      <div className={`relative flex items-center justify-center w-full h-full ${getAspectClass()}`}>
        <video
          ref={videoRef}
          src={activeSource}
          preload="auto"
          playsInline
          onLoadedMetadata={handleLoadedMetadata}
          onLoadedData={handleLoadedData}
          onCanPlay={handleCanPlay}
          onCanPlayThrough={handleCanPlay}
          onPlaying={handlePlaying}
          onPause={handlePause}
          onWaiting={handleWaiting}
          onError={handleError}
          onTimeUpdate={handleTimeUpdate}
          onEnded={() => setIsPlaying(false)}
          onClick={togglePlay}
          style={{ filter: `brightness(${brightness}%) contrast(${contrast}%) saturate(${saturation}%)` }}
          className="w-full h-full object-contain cursor-pointer shadow-2xl transition-[filter] duration-150"
        />

        {/* Buffering Spinner: only show if actively buffering and no user gesture is pending */}
        {isBuffering && !hasError && !needsUserGesture && (
          <div className="absolute inset-0 flex flex-col items-center justify-center bg-black/40 pointer-events-none">
            <Loader2 className="w-12 h-12 text-champagne-400 animate-spin" />
            <span className="text-xs font-mono text-zinc-300 mt-3 tracking-wider">
              Buffering Master Stream...
            </span>
          </div>
        )}

        {/* Autoplay blocked prompt */}
        {needsUserGesture && !isPlaying && !hasError && (
          <div className="absolute inset-0 flex items-center justify-center bg-black/50 z-30">
            <button
              onClick={togglePlay}
              className="px-8 py-3.5 rounded-full bg-white text-obsidian-950 font-bold text-sm flex items-center space-x-3 shadow-apple-focus hover:scale-105 transition-transform"
            >
              <Play className="w-5 h-5 fill-current" />
              <span>Click to Start Playback</span>
            </button>
          </div>
        )}

        {/* Error Fallback Banner */}
        {hasError && (
          <div className="absolute inset-0 flex items-center justify-center bg-obsidian-950/95 z-30 p-6">
            <div className="max-w-lg w-full rounded-2xl glass-modal p-6 text-center space-y-4 border border-white/20 shadow-apple-modal">
              <div className="w-12 h-12 rounded-full bg-champagne-500/20 text-champagne-400 flex items-center justify-center mx-auto">
                <AlertCircle className="w-6 h-6" />
              </div>
              <h3 className="text-lg font-bold text-white font-sans">
                Stream Playback Options
              </h3>
              <p className="text-xs text-zinc-300 font-mono leading-relaxed">
                {errorMessage}
              </p>

              <div className="flex flex-wrap items-center justify-center gap-3 pt-2">
                {item.localPath && (
                  <>
                    <button
                      onClick={openInSystemPlayer}
                      className="flex items-center space-x-2 px-6 py-2.5 rounded-full bg-champagne-500 hover:bg-champagne-400 text-obsidian-950 font-bold text-xs shadow-lg transition-all hover:scale-105"
                      title="Launch file directly in QuickTime / IINA / VLC"
                    >
                      <ExternalLink className="w-4 h-4 text-obsidian-950" />
                      <span>Open in Mac Player (QuickTime / IINA)</span>
                    </button>
                    <button
                      onClick={retryPlayback}
                      className="flex items-center space-x-1.5 px-4 py-2.5 rounded-full glass-button text-xs text-white hover:bg-white/20 transition-colors"
                      title="Retry browser playback"
                    >
                      <RotateCcw className="w-3.5 h-3.5" />
                      <span>Retry</span>
                    </button>
                    <button
                      onClick={revealInFinder}
                      className="flex items-center space-x-1.5 px-4 py-2.5 rounded-full glass-button text-xs text-zinc-300 hover:bg-white/20 transition-colors"
                      title="Show in Finder"
                    >
                      <FolderOpen className="w-3.5 h-3.5" />
                      <span>Finder</span>
                    </button>
                  </>
                )}

                {!item.localPath && (
                  <button
                    onClick={playOfflineSample}
                    className="flex items-center space-x-2 px-5 py-2 rounded-full bg-champagne-500 hover:bg-champagne-400 text-obsidian-950 font-bold text-xs transition-colors"
                  >
                    <Play className="w-3.5 h-3.5 fill-current" />
                    <span>Play Sample Video</span>
                  </button>
                )}

                <button
                  onClick={retryPlayback}
                  className="flex items-center space-x-1.5 px-4 py-2 rounded-full glass-button text-xs text-zinc-300 hover:text-white"
                >
                  <RefreshCw className="w-3.5 h-3.5" />
                  <span>Retry</span>
                </button>

                <button
                  onClick={onClose}
                  className="px-4 py-2 rounded-full glass-button text-xs text-zinc-400 hover:text-white"
                >
                  Close
                </button>
              </div>
            </div>
          </div>
        )}
      </div>

      {/* Top Bar with Title & Close (fades out on inactivity) */}
      <div
        className={`absolute top-0 inset-x-0 p-6 flex items-center justify-between z-40 bg-gradient-to-b from-black/80 via-black/40 to-transparent transition-opacity duration-300 ${
          showControls ? 'opacity-100' : 'opacity-0 pointer-events-none'
        }`}
      >
        <div className="flex items-center space-x-3">
          <button
            onClick={() => {
              haptics.playClick();
              onClose();
            }}
            className="w-10 h-10 rounded-full glass-modal flex items-center justify-center text-white hover:bg-white/20 transition-all hover:scale-105"
            title="Close Player (Esc)"
          >
            <X className="w-5 h-5" />
          </button>
          <div>
            <h2 className="text-base sm:text-lg font-bold text-white font-sans">{item.title}</h2>
            <p className="text-xs text-zinc-400 font-mono">
              {item.resolution} • {item.audioFormat} {item.hdrFormat && `• ${item.hdrFormat}`}
            </p>
          </div>
        </div>

        {/* Top Right Quick Settings */}
        <div className="flex items-center space-x-3">
          {item.localPath && (
            <button
              onClick={openInSystemPlayer}
              className="px-3 py-1.5 rounded-full glass-button text-xs text-zinc-300 hover:text-white flex items-center space-x-1.5"
              title="Open with IINA / VLC / QuickTime"
            >
              <ExternalLink className="w-3.5 h-3.5 text-champagne-400" />
              <span className="hidden sm:inline">Mac Player</span>
            </button>
          )}

          {item.chapters && item.chapters.length > 0 && (
            <button
              onClick={() => {
                haptics.playClick();
                setShowChapters(!showChapters);
              }}
              className="px-3 py-1.5 rounded-full glass-button text-xs text-zinc-300 hover:text-white flex items-center space-x-1.5"
            >
              <ListFilter className="w-3.5 h-3.5 text-champagne-400" />
              <span>Chapters</span>
            </button>
          )}

          <button
            onClick={() => {
              haptics.playClick();
              setShowSettings(!showSettings);
            }}
            className="p-2 rounded-full glass-button text-zinc-300 hover:text-white"
            title="Playback Settings"
          >
            <Settings className="w-4 h-4" />
          </button>
        </div>
      </div>

      {/* Chapters Overlay Drawer */}
      {showChapters && item.chapters && (
        <div className="absolute right-6 top-20 z-50 w-72 rounded-2xl glass-modal p-4 space-y-2 border border-white/20 shadow-apple-modal">
          <div className="flex items-center justify-between pb-2 border-b border-white/10">
            <span className="text-xs font-bold text-champagne-400 font-mono uppercase tracking-wider">
              Chapter Index
            </span>
            <button onClick={() => setShowChapters(false)} className="text-zinc-400 hover:text-white">
              <X className="w-3.5 h-3.5" />
            </button>
          </div>
          <div className="max-h-60 overflow-y-auto divide-y divide-white/5 space-y-1">
            {item.chapters.map((ch, idx) => (
              <button
                key={idx}
                onClick={() => {
                  haptics.playClick();
                  if (videoRef.current) {
                    videoRef.current.currentTime = ch.time;
                  }
                  setShowChapters(false);
                }}
                className="w-full text-left py-2 px-1 text-xs text-zinc-300 hover:text-white hover:bg-white/5 rounded flex justify-between font-mono"
              >
                <span className="truncate pr-2">{ch.title}</span>
                <span className="text-zinc-500">{formatTime(ch.time)}</span>
              </button>
            ))}
          </div>
        </div>
      )}

      {/* Settings Flyout Modal */}
      {showSettings && (
        <div className="absolute right-6 bottom-24 z-50 w-88 sm:w-96 rounded-2xl glass-modal p-5 space-y-4 border border-white/20 shadow-apple-modal text-xs max-h-[82vh] overflow-y-auto">
          {/* Header & Tabs */}
          <div className="flex items-center justify-between pb-3 border-b border-white/10">
            <div className="flex items-center space-x-1 glass-button rounded-xl p-1 border border-white/10">
              <button
                onClick={() => { haptics.playClick(); setSettingsTab('video'); }}
                className={`flex items-center space-x-1.5 px-3 py-1.5 rounded-lg font-mono text-[11px] uppercase transition-all ${
                  settingsTab === 'video'
                    ? 'bg-champagne-500 text-obsidian-950 font-bold shadow-apple-card'
                    : 'text-zinc-400 hover:text-white'
                }`}
              >
                <Cpu className="w-3.5 h-3.5" />
                <span>Video & Encoding</span>
              </button>
              <button
                onClick={() => { haptics.playClick(); setSettingsTab('audio'); initVideoAudio(); }}
                className={`flex items-center space-x-1.5 px-3 py-1.5 rounded-lg font-mono text-[11px] uppercase transition-all ${
                  settingsTab === 'audio'
                    ? 'bg-champagne-500 text-obsidian-950 font-bold shadow-apple-card'
                    : 'text-zinc-400 hover:text-white'
                }`}
              >
                <Sliders className="w-3.5 h-3.5" />
                <span>Audio & EQ</span>
              </button>
            </div>

            <button onClick={() => setShowSettings(false)} className="text-zinc-400 hover:text-white p-1">
              <X className="w-4 h-4" />
            </button>
          </div>

          {/* TAB 1: Video & Encoding */}
          {settingsTab === 'video' && (
            <div className="space-y-4">
              {/* Video Encoding Profile Selector */}
              <div className="space-y-2">
                <div className="flex items-center justify-between">
                  <span className="font-mono text-zinc-300 font-bold flex items-center space-x-1.5">
                    <Cpu className="w-3.5 h-3.5 text-champagne-400" />
                    <span>Hardware Video Encoding</span>
                  </span>
                  <span className="px-2 py-0.5 rounded bg-emerald-500/20 border border-emerald-400/30 text-emerald-300 font-mono text-[10px]">
                    VideoToolbox GPU
                  </span>
                </div>

                <div className="grid grid-cols-2 gap-1.5 font-mono text-[11px]">
                  {[
                    { key: 'original', label: 'Direct Play', sub: 'Original Stream' },
                    { key: '1080p', label: '1080p Full HD', sub: 'H.264 • 6 Mbps' },
                    { key: '720p', label: '720p HD', sub: 'H.264 • 3 Mbps' },
                    { key: '480p', label: '480p SD', sub: 'H.264 • 1.5 Mbps' },
                    { key: 'hevc', label: 'HEVC / H.265', sub: 'VideoToolbox • 4M' }
                  ].map((prof) => (
                    <button
                      key={prof.key}
                      onClick={() => handleSwitchEncoding(prof.key as any)}
                      className={`p-2 rounded-xl text-left border transition-all ${
                        encodingProfile === prof.key
                          ? 'bg-champagne-500/20 border-champagne-400 text-white shadow-apple-card'
                          : 'bg-white/5 border-white/10 text-zinc-300 hover:bg-white/10'
                      }`}
                    >
                      <p className="font-bold">{prof.label}</p>
                      <p className="text-[10px] text-zinc-400">{prof.sub}</p>
                    </button>
                  ))}
                </div>
              </div>

              {/* Picture Adjustments (Brightness, Contrast, Saturation) */}
              <div className="space-y-3 pt-2 border-t border-white/10">
                <div className="flex items-center justify-between">
                  <span className="font-mono text-zinc-300 font-bold flex items-center space-x-1.5">
                    <Sun className="w-3.5 h-3.5 text-champagne-400" />
                    <span>Picture Settings (GPU Filters)</span>
                  </span>
                  <button
                    onClick={resetPictureSettings}
                    className="text-[10px] font-mono glass-button px-2 py-0.5 rounded text-zinc-300 hover:text-white"
                  >
                    Reset
                  </button>
                </div>

                {/* Brightness */}
                <div className="space-y-1">
                  <div className="flex justify-between text-[11px] font-mono text-zinc-400">
                    <span>Brightness</span>
                    <span className="text-white">{brightness}%</span>
                  </div>
                  <input
                    type="range"
                    min={50}
                    max={150}
                    value={brightness}
                    onChange={(e) => setBrightness(parseInt(e.target.value, 10))}
                    className="w-full h-1 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                  />
                </div>

                {/* Contrast */}
                <div className="space-y-1">
                  <div className="flex justify-between text-[11px] font-mono text-zinc-400">
                    <span>Contrast</span>
                    <span className="text-white">{contrast}%</span>
                  </div>
                  <input
                    type="range"
                    min={50}
                    max={150}
                    value={contrast}
                    onChange={(e) => setContrast(parseInt(e.target.value, 10))}
                    className="w-full h-1 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                  />
                </div>

                {/* Saturation */}
                <div className="space-y-1">
                  <div className="flex justify-between text-[11px] font-mono text-zinc-400">
                    <span>Color Saturation</span>
                    <span className="text-white">{saturation}%</span>
                  </div>
                  <input
                    type="range"
                    min={0}
                    max={200}
                    value={saturation}
                    onChange={(e) => setSaturation(parseInt(e.target.value, 10))}
                    className="w-full h-1 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                  />
                </div>
              </div>

              {/* Aspect Ratio Switcher */}
              <div className="space-y-1.5 pt-2 border-t border-white/10">
                <span className="text-zinc-400 font-mono">Aspect Ratio Format</span>
                <div className="grid grid-cols-3 gap-1.5">
                  {(['fit', 'cinemascope', 'imax'] as const).map((ratio) => (
                    <button
                      key={ratio}
                      onClick={() => {
                        haptics.playClick();
                        setAspectRatio(ratio);
                      }}
                      className={`py-1.5 px-2 rounded-lg text-center font-mono text-[11px] uppercase transition-colors ${
                        aspectRatio === ratio
                          ? 'bg-champagne-500 text-obsidian-950 font-bold'
                          : 'bg-white/5 text-zinc-300 hover:bg-white/10'
                      }`}
                    >
                      {ratio === 'fit' ? '16:9' : ratio === 'cinemascope' ? '2.39:1' : '1.90:1'}
                    </button>
                  ))}
                </div>
              </div>

              {/* Speed Selector */}
              <div className="space-y-1.5">
                <span className="text-zinc-400 font-mono">Playback Speed</span>
                <div className="grid grid-cols-5 gap-1 text-center font-mono">
                  {[0.75, 1, 1.25, 1.5, 2].map((spd) => (
                    <button
                      key={spd}
                      onClick={() => {
                        haptics.playClick();
                        setPlaybackSpeed(spd);
                        if (videoRef.current) videoRef.current.playbackRate = spd;
                      }}
                      className={`py-1 rounded text-[11px] transition-colors ${
                        playbackSpeed === spd
                          ? 'bg-white text-obsidian-950 font-bold'
                          : 'bg-white/5 text-zinc-300 hover:bg-white/10'
                      }`}
                    >
                      {spd}x
                    </button>
                  ))}
                </div>
              </div>

              {/* Ambient Lighting Toggle */}
              <div className="flex items-center justify-between pt-2 border-t border-white/10">
                <div>
                  <p className="text-white font-medium">Ambient Glow</p>
                  <p className="text-[10px] text-zinc-400">Lighting matched to video edge</p>
                </div>
                <button
                  onClick={() => {
                    haptics.playClick();
                    setAmbientGlow(!ambientGlow);
                  }}
                  className={`w-11 h-6 rounded-full p-1 transition-colors ${
                    ambientGlow ? 'bg-champagne-500' : 'bg-white/20'
                  }`}
                >
                  <div
                    className={`w-4 h-4 rounded-full bg-white transition-transform ${
                      ambientGlow ? 'translate-x-5' : 'translate-x-0'
                    }`}
                  />
                </button>
              </div>
            </div>
          )}

          {/* TAB 2: Audio & Equalizer */}
          {settingsTab === 'audio' && (
            <div className="space-y-4">
              <div className="flex items-center justify-between pb-1">
                <span className="font-mono text-zinc-300 font-bold flex items-center space-x-1.5">
                  <Headphones className="w-3.5 h-3.5 text-champagne-400" />
                  <span>Equalizer & Speaker Balance</span>
                </span>
                <button
                  onClick={resetVideoAudio}
                  className="text-[10px] font-mono glass-button px-2 py-0.5 rounded text-zinc-300 hover:text-white"
                >
                  Reset Audio
                </button>
              </div>

              {/* Volume & Dialogue Boost */}
              <div className="p-3 rounded-xl bg-white/5 border border-white/10 space-y-1.5">
                <div className="flex justify-between text-[11px] font-mono text-zinc-400">
                  <span className="text-white font-bold">Dialogue Boost / Master Gain</span>
                  <span className={volumeBoost > 1.0 ? 'text-amber-400 font-bold' : 'text-zinc-300'}>
                    {Math.round(volumeBoost * 100)}%
                  </span>
                </div>
                <input
                  type="range"
                  min={1.0}
                  max={2.0}
                  step={0.05}
                  value={volumeBoost}
                  onChange={(e) => handleVolumeBoostChange(parseFloat(e.target.value))}
                  className="w-full h-1 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                />
                <div className="flex justify-between text-[9px] font-mono text-zinc-500">
                  <span>100% Standard</span>
                  <span>150% Boost</span>
                  <span>200% Max Boost</span>
                </div>
              </div>

              {/* 3-Band Audio EQ */}
              <div className="space-y-3 p-3 rounded-xl bg-white/5 border border-white/10">
                <span className="text-[10px] font-mono text-zinc-400 uppercase tracking-wider block">
                  3-Band Audio Equalizer
                </span>

                {/* Bass */}
                <div className="space-y-1">
                  <div className="flex justify-between text-[11px] font-mono">
                    <span className="text-zinc-300">Bass (100 Hz)</span>
                    <span className={audioBass > 0 ? 'text-champagne-400 font-bold' : 'text-zinc-400'}>
                      {audioBass > 0 ? `+${audioBass}` : audioBass} dB
                    </span>
                  </div>
                  <input
                    type="range"
                    min={-12}
                    max={12}
                    step={1}
                    value={audioBass}
                    onChange={(e) => handleAudioBassChange(parseInt(e.target.value, 10))}
                    className="w-full h-1 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                  />
                </div>

                {/* Mid / Dialogue */}
                <div className="space-y-1">
                  <div className="flex justify-between text-[11px] font-mono">
                    <span className="text-zinc-300">Middle / Dialogue (1 kHz)</span>
                    <span className={audioMid > 0 ? 'text-champagne-400 font-bold' : 'text-zinc-400'}>
                      {audioMid > 0 ? `+${audioMid}` : audioMid} dB
                    </span>
                  </div>
                  <input
                    type="range"
                    min={-12}
                    max={12}
                    step={1}
                    value={audioMid}
                    onChange={(e) => handleAudioMidChange(parseInt(e.target.value, 10))}
                    className="w-full h-1 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                  />
                </div>

                {/* Treble */}
                <div className="space-y-1">
                  <div className="flex justify-between text-[11px] font-mono">
                    <span className="text-zinc-300">Treble (8 kHz)</span>
                    <span className={audioTreble > 0 ? 'text-champagne-400 font-bold' : 'text-zinc-400'}>
                      {audioTreble > 0 ? `+${audioTreble}` : audioTreble} dB
                    </span>
                  </div>
                  <input
                    type="range"
                    min={-12}
                    max={12}
                    step={1}
                    value={audioTreble}
                    onChange={(e) => handleAudioTrebleChange(parseInt(e.target.value, 10))}
                    className="w-full h-1 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                  />
                </div>
              </div>

              {/* R / L Ear / Speaker Balance */}
              <div className="p-3 rounded-xl bg-white/5 border border-white/10 space-y-2">
                <div className="flex justify-between text-[11px] font-mono text-zinc-300">
                  <span className="font-bold">Stereo Balance (Left / Right)</span>
                  <span className="text-champagne-400 font-bold">
                    {audioBalance === 0 ? 'Center' : audioBalance < 0 ? `Left ${Math.round(Math.abs(audioBalance) * 100)}%` : `Right ${Math.round(audioBalance * 100)}%`}
                  </span>
                </div>
                <input
                  type="range"
                  min={-1}
                  max={1}
                  step={0.1}
                  value={audioBalance}
                  onChange={(e) => handleAudioBalanceChange(parseFloat(e.target.value))}
                  className="w-full h-1 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400"
                />
                <div className="flex items-center space-x-2 pt-1 font-mono text-[10px]">
                  <button
                    onClick={() => handleAudioBalanceChange(-1)}
                    className={`px-2 py-0.5 rounded transition-colors ${
                      audioBalance === -1 ? 'bg-champagne-500 text-obsidian-950 font-bold' : 'bg-white/5 text-zinc-300'
                    }`}
                  >
                    Left Only
                  </button>
                  <button
                    onClick={() => handleAudioBalanceChange(0)}
                    className={`px-2 py-0.5 rounded transition-colors ${
                      audioBalance === 0 ? 'bg-champagne-500 text-obsidian-950 font-bold' : 'bg-white/5 text-zinc-300'
                    }`}
                  >
                    Center
                  </button>
                  <button
                    onClick={() => handleAudioBalanceChange(1)}
                    className={`px-2 py-0.5 rounded transition-colors ${
                      audioBalance === 1 ? 'bg-champagne-500 text-obsidian-950 font-bold' : 'bg-white/5 text-zinc-300'
                    }`}
                  >
                    Right Only
                  </button>
                </div>
              </div>
            </div>
          )}
        </div>
      )}

      {/* Bottom Frosted Glass Control Bar */}
      <div
        className={`absolute bottom-0 inset-x-0 p-6 z-40 bg-gradient-to-t from-black/90 via-black/60 to-transparent transition-opacity duration-300 ${
          showControls ? 'opacity-100' : 'opacity-0 pointer-events-none'
        }`}
      >
        <div className="max-w-4xl mx-auto space-y-3">
          {/* Progress Timeline Scrubber */}
          <div className="relative group/scrub flex items-center">
            <input
              type="range"
              min={0}
              max={duration || 100}
              step={0.1}
              value={currentTime}
              onChange={handleSeek}
              onPointerUp={handleSeekEnd}
              onKeyUp={handleSeekEnd}
              className="w-full h-1.5 group-hover/scrub:h-2.5 bg-white/20 rounded-full appearance-none cursor-pointer accent-champagne-400 transition-all"
            />
          </div>

          {/* Time & Control Row */}
          <div className="flex items-center justify-between pt-1">
            <div className="flex items-center space-x-4">
              <button
                onClick={togglePlay}
                className="w-10 h-10 rounded-full bg-white text-obsidian-950 flex items-center justify-center hover:bg-zinc-200 transition-all hover:scale-105 shadow-md"
              >
                {isPlaying ? <Pause className="w-5 h-5 fill-current" /> : <Play className="w-5 h-5 fill-current ml-0.5" />}
              </button>

              <button
                onClick={() => skip(-10)}
                className="p-2 text-zinc-300 hover:text-white transition-colors"
                title="Rewind 10 Seconds (Left Arrow)"
              >
                <RotateCcw className="w-5 h-5" />
              </button>

              <button
                onClick={() => skip(10)}
                className="p-2 text-zinc-300 hover:text-white transition-colors"
                title="Fast Forward 10 Seconds (Right Arrow)"
              >
                <RotateCw className="w-5 h-5" />
              </button>

              <div className="flex items-center space-x-2 group/vol">
                <button
                  onClick={toggleMute}
                  className="p-2 text-zinc-300 hover:text-white transition-colors"
                >
                  {isMuted || volume === 0 ? <VolumeX className="w-5 h-5" /> : <Volume2 className="w-5 h-5" />}
                </button>
                <input
                  type="range"
                  min={0}
                  max={1}
                  step={0.05}
                  value={isMuted ? 0 : volume}
                  onChange={handleVolumeChange}
                  className="w-16 h-1 bg-white/20 rounded-full appearance-none cursor-pointer accent-white"
                />
              </div>

              <span className="text-xs text-zinc-300 font-mono tracking-wider">
                {formatTime(currentTime)} / {formatTime(duration)}
              </span>
            </div>

            <div className="flex items-center space-x-2">
              <button
                onClick={() => {
                  haptics.playClick();
                  setShowSettings(!showSettings);
                }}
                className={`p-2 rounded-full transition-colors ${
                  showSettings ? 'text-champagne-400 bg-white/15' : 'text-zinc-300 hover:text-white'
                }`}
                title="Video & Audio Settings (Sliders, EQ & Encoding)"
              >
                <Sliders className="w-5 h-5" />
              </button>

              <button
                onClick={toggleFullscreen}
                className="p-2 text-zinc-300 hover:text-white transition-colors"
                title={isFullscreen ? 'Exit Fullscreen (F)' : 'Fullscreen (F)'}
              >
                {isFullscreen ? <Minimize className="w-5 h-5" /> : <Maximize className="w-5 h-5" />}
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
