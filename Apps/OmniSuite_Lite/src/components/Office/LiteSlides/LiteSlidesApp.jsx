import React, { useState, useEffect, useRef } from 'react';
import {
  Presentation, Plus, Trash2, Copy, Play, Download,
  Square, Circle, Type, Image as ImageIcon, Palette,
  Move, ChevronLeft, ChevronRight, Maximize, Clock,
  Save, Sparkles, MessageSquare, Monitor, RotateCcw,
  Sliders, Layers, ArrowUp, ArrowDown, AlignLeft, AlignCenter,
  AlignRight, Share2, Printer, FileText, FileCode,
  FileSpreadsheet, Grid, Star, Triangle,
  Eye, Check, Shield, Pause, RefreshCw, PenTool, Eraser
} from 'lucide-react';
import {
  exportInteractiveHTML,
  exportKeynoteJSON,
  exportPowerPointJSON,
  exportPrintablePDF,
  exportSlideCanvasImage,
  exportSlideSVG,
  exportMarpMarkdown,
  exportPlainTextOutline,
  exportSlideCSV,
  exportRTFHandout,
  exportLaTeXBeamer,
  exportNativeLSlide
} from './slideExportEngine';

// Signature Apple Keynote Color Themes
const KEYNOTE_THEMES = [
  {
    id: 'cupertino-dark',
    name: 'Cupertino Dark',
    bg: 'linear-gradient(135deg, #090d16 0%, #111827 50%, #1e293b 100%)',
    textColor: '#f8fafc',
    accentColor: '#38bdf8',
    cardBg: 'rgba(30, 41, 59, 0.75)'
  },
  {
    id: 'apple-minimal',
    name: 'Apple Minimal',
    bg: '#ffffff',
    textColor: '#0f172a',
    accentColor: '#2563eb',
    cardBg: '#f8fafc'
  },
  {
    id: 'editorial-warm',
    name: 'Editorial Warm',
    bg: '#faf7f2',
    textColor: '#292524',
    accentColor: '#d97706',
    cardBg: '#f5efe6'
  },
  {
    id: 'aurora-violet',
    name: 'Aurora Violet',
    bg: 'linear-gradient(135deg, #1e1b4b 0%, #312e81 50%, #4338ca 100%)',
    textColor: '#ffffff',
    accentColor: '#a5b4fc',
    cardBg: 'rgba(49, 46, 129, 0.7)'
  },
  {
    id: 'emerald-tech',
    name: 'Emerald Tech',
    bg: 'linear-gradient(135deg, #064e3b 0%, #065f46 50%, #047857 100%)',
    textColor: '#ffffff',
    accentColor: '#34d399',
    cardBg: 'rgba(6, 78, 59, 0.7)'
  },
  {
    id: 'sunset-rose',
    name: 'Sunset Rose',
    bg: 'linear-gradient(135deg, #4c0519 0%, #831843 50%, #be185d 100%)',
    textColor: '#ffffff',
    accentColor: '#fda4af',
    cardBg: 'rgba(131, 24, 67, 0.7)'
  },
  {
    id: 'deep-space',
    name: 'Deep Space',
    bg: '#000000',
    textColor: '#ffffff',
    accentColor: '#60a5fa',
    cardBg: 'rgba(23, 23, 23, 0.8)'
  },
  {
    id: 'swiss-bold',
    name: 'Swiss Pure',
    bg: '#f1f5f9',
    textColor: '#0f172a',
    accentColor: '#ea580c',
    cardBg: '#ffffff'
  },
  {
    id: 'keynote-transparent',
    name: 'No Fill (Transparent)',
    bg: 'transparent',
    textColor: '#ffffff',
    accentColor: '#38bdf8',
    cardBg: 'rgba(30, 41, 59, 0.75)',
    isTransparent: true
  }
];

// Initial Presentation Deck
const INITIAL_SLIDES = [
  {
    id: 'slide-1',
    background: 'linear-gradient(135deg, #090d16 0%, #111827 50%, #1e293b 100%)',
    transition: 'Magic Move',
    transitionDuration: 1.0,
    elements: [
      {
        id: 'el-badge',
        type: 'shape',
        shape: 'pill',
        x: 80,
        y: 110,
        width: 170,
        height: 36,
        bg: '#2563eb',
        color: '#ffffff',
        content: ' Keynote Pro Suite'
      },
      {
        id: 'el-title',
        type: 'text',
        x: 80,
        y: 165,
        width: 800,
        content: 'Next-Gen Presentation Engine',
        fontSize: 48,
        fontWeight: 'bold',
        fontFamily: 'sans',
        color: '#ffffff',
        align: 'left'
      },
      {
        id: 'el-sub',
        type: 'text',
        x: 80,
        y: 240,
        width: 780,
        content: 'Craft cinematic slide decks with drag-and-drop precision, dual-display presenter mode, and export to 14+ file formats.',
        fontSize: 22,
        fontWeight: 'normal',
        fontFamily: 'sans',
        color: '#94a3b8',
        align: 'left'
      },
      {
        id: 'el-stat1',
        type: 'card',
        x: 80,
        y: 340,
        width: 250,
        height: 140,
        bg: 'rgba(30, 41, 59, 0.75)',
        title: '60 FPS Canvas',
        content: 'Hardware accelerated typography and vector shapes with zero latency.'
      },
      {
        id: 'el-stat2',
        type: 'card',
        x: 355,
        y: 340,
        width: 250,
        height: 140,
        bg: 'rgba(30, 41, 59, 0.75)',
        title: '14+ Export Types',
        content: 'Keynote, PowerPoint, Interactive HTML, PDF, PNG, SVG, LaTeX Beamer.'
      },
      {
        id: 'el-stat3',
        type: 'card',
        x: 630,
        y: 340,
        width: 250,
        height: 140,
        bg: 'rgba(30, 41, 59, 0.75)',
        title: 'Dual Presenter',
        content: 'Live clock, stopwatch, speaker notes, and glowing laser pointer.'
      }
    ],
    notes: 'Welcome attendees and introduce the new Apple Keynote-grade presentation capabilities.'
  },
  {
    id: 'slide-2',
    background: '#0b0f19',
    transition: 'Dissolve',
    transitionDuration: 0.8,
    elements: [
      {
        id: 'el-title2',
        type: 'text',
        x: 80,
        y: 60,
        width: 800,
        content: 'Keynote 3-Tab Inspector & Workflows',
        fontSize: 38,
        fontWeight: 'bold',
        fontFamily: 'sans',
        color: '#ffffff',
        align: 'left'
      },
      {
        id: 'el-sub2',
        type: 'text',
        x: 80,
        y: 120,
        width: 800,
        content: 'Precision design controls tuned for high-impact visual storytelling.',
        fontSize: 20,
        color: '#38bdf8',
        align: 'left'
      },
      {
        id: 'el-card-format',
        type: 'card',
        x: 80,
        y: 180,
        width: 260,
        height: 280,
        bg: 'rgba(30, 41, 59, 0.85)',
        title: 'Format Inspector',
        content: 'Customize fills, gradients, typography, borders, shadows, corner radii, and layer positioning with live canvas feedback.'
      },
      {
        id: 'el-card-animate',
        type: 'card',
        x: 360,
        y: 180,
        width: 260,
        height: 280,
        bg: 'rgba(30, 41, 59, 0.85)',
        title: 'Animate Inspector',
        content: 'Choose from cinematic transitions including Magic Move, Cube 3D, Dissolve, Wipe, and Push with configurable durations.'
      },
      {
        id: 'el-card-doc',
        type: 'card',
        x: 640,
        y: 180,
        width: 260,
        height: 280,
        bg: 'rgba(30, 41, 59, 0.85)',
        title: 'Document Inspector',
        content: 'Toggle aspect ratios between 16:9 Widescreen and 4:3 Standard, manage presentation metadata, and apply global themes.'
      }
    ],
    notes: 'Walk through the 3 tabs on the right inspector panel: Format, Animate, and Document.'
  },
  {
    id: 'slide-3',
    background: 'linear-gradient(135deg, #1e1b4b 0%, #312e81 50%, #4338ca 100%)',
    transition: 'Cube 3D',
    transitionDuration: 1.2,
    elements: [
      {
        id: 'el-title3',
        type: 'text',
        x: 80,
        y: 90,
        width: 800,
        content: 'Export Across Every Medium',
        fontSize: 42,
        fontWeight: 'bold',
        fontFamily: 'sans',
        color: '#ffffff',
        align: 'left'
      },
      {
        id: 'el-desc3',
        type: 'text',
        x: 80,
        y: 170,
        width: 500,
        content: 'Never get locked into a single proprietary presentation format again. Export standalone interactive HTML decks that run in any browser offline, Apple Keynote interchange, PowerPoint JSON, Marp Markdown, LaTeX Beamer, or high-res vector SVG.',
        fontSize: 18,
        lineHeight: 1.6,
        color: '#c7d2fe',
        align: 'left'
      },
      {
        id: 'el-box1',
        type: 'shape',
        shape: 'rounded-rect',
        x: 620,
        y: 160,
        width: 260,
        height: 80,
        bg: '#4f46e5',
        color: '#ffffff',
        content: '🌐 Standalone HTML5'
      },
      {
        id: 'el-box2',
        type: 'shape',
        shape: 'rounded-rect',
        x: 620,
        y: 260,
        width: 260,
        height: 80,
        bg: '#0284c7',
        color: '#ffffff',
        content: '🍏 Apple Keynote (.key)'
      },
      {
        id: 'el-box3',
        type: 'shape',
        shape: 'rounded-rect',
        x: 620,
        y: 360,
        width: 260,
        height: 80,
        bg: '#d97706',
        color: '#ffffff',
        content: '📊 PowerPoint (.pptx)'
      }
    ],
    notes: 'Highlight export versatility and open standards support.'
  }
];

export default function LiteSlidesApp({ activeProject, onSaveProject }) {
  const [deckTitle, setDeckTitle] = useState(activeProject?.title || 'Keynote Presentation');
  const [presenterName, setPresenterName] = useState(activeProject?.data?.presenterName || 'Presenter');
  const [slides, setSlides] = useState(activeProject?.data?.slides || INITIAL_SLIDES);
  const [currentSlideIndex, setCurrentSlideIndex] = useState(0);
  const [selectedElementId, setSelectedElementId] = useState(null);
  const [aspectRatio, setAspectRatio] = useState(activeProject?.data?.aspectRatio || '16:9');
  const [activeInspectorTab, setActiveInspectorTab] = useState('format'); // 'format' | 'animate' | 'document'
  const [canvasZoom, setCanvasZoom] = useState(1); // 0.75, 1, 1.25

  // Presenter Mode State
  const [isPresenterMode, setIsPresenterMode] = useState(false);
  const [presenterDisplayType, setPresenterDisplayType] = useState('dual'); // 'dual' | 'clean'
  const [presenterTimer, setPresenterTimer] = useState(0);
  const [isTimerRunning, setIsTimerRunning] = useState(true);
  const [currentTimeStr, setCurrentTimeStr] = useState('');
  const [showLaserPointer, setShowLaserPointer] = useState(false);
  const [laserPos, setLaserPos] = useState({ x: 0, y: 0 });
  const [isBlackout, setIsBlackout] = useState(false);
  const [speakerNotesFontSize, setSpeakerNotesFontSize] = useState(16);
  const [isDrawingPen, setIsDrawingPen] = useState(false);
  const [penColor, setPenColor] = useState('#ef4444');
  const [penStrokes, setPenStrokes] = useState([]);
  const isPenDownRef = useRef(false);

  // UI state
  const [showNotesDrawer, setShowNotesDrawer] = useState(true);
  const [showExportModal, setShowExportModal] = useState(false);
  const [exportTransparent, setExportTransparent] = useState(false);
  const [showAddSlideMenu, setShowAddSlideMenu] = useState(false);
  const [savedNotification, setSavedNotification] = useState(false);
  const [transitionPreviewing, setTransitionPreviewing] = useState(false);

  // Dragging and resizing elements on the canvas
  const [isDragging, setIsDragging] = useState(false);
  const [dragOffset, setDragOffset] = useState({ x: 0, y: 0 });
  const [isResizing, setIsResizing] = useState(false);
  const [resizeHandle, setResizeHandle] = useState(null);
  const [initialResizeState, setInitialResizeState] = useState(null);

  const canvasRef = useRef(null);
  const currentSlide = slides[currentSlideIndex] || slides[0] || {};
  const selectedElement = (currentSlide.elements || []).find(el => el.id === selectedElementId);

  // Presenter Clock updater
  useEffect(() => {
    const updateTime = () => {
      const now = new Date();
      setCurrentTimeStr(now.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' }));
    };
    updateTime();
    const interval = setInterval(updateTime, 1000);
    return () => clearInterval(interval);
  }, []);

  // Presenter Stopwatch
  useEffect(() => {
    let interval;
    if (isPresenterMode && isTimerRunning) {
      interval = setInterval(() => {
        setPresenterTimer(prev => prev + 1);
      }, 1000);
    }
    return () => clearInterval(interval);
  }, [isPresenterMode, isTimerRunning]);

  // Keyboard navigation
  useEffect(() => {
    const handleKeyDown = (e) => {
      // Ignore if typing inside input / textarea
      if (['INPUT', 'TEXTAREA'].includes(e.target.tagName)) return;

      if (isPresenterMode) {
        if (e.key === 'ArrowRight' || e.key === ' ' || e.key === 'PageDown') {
          e.preventDefault();
          setCurrentSlideIndex(prev => Math.min(slides.length - 1, prev + 1));
        } else if (e.key === 'ArrowLeft' || e.key === 'PageUp') {
          e.preventDefault();
          setCurrentSlideIndex(prev => Math.max(0, prev - 1));
        } else if (e.key === 'Escape') {
          setIsPresenterMode(false);
        } else if (e.key === 'b' || e.key === 'B') {
          setIsBlackout(prev => !prev);
        } else if (e.key === 'l' || e.key === 'L') {
          setShowLaserPointer(prev => !prev);
        }
      } else {
        if (e.key === 'ArrowRight') {
          if (e.metaKey || e.ctrlKey) {
            setCurrentSlideIndex(prev => Math.min(slides.length - 1, prev + 1));
          }
        } else if (e.key === 'ArrowLeft') {
          if (e.metaKey || e.ctrlKey) {
            setCurrentSlideIndex(prev => Math.max(0, prev - 1));
          }
        } else if ((e.key === 'Delete' || e.key === 'Backspace') && selectedElementId) {
          deleteElement(selectedElementId);
        }
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [isPresenterMode, slides.length, selectedElementId]);

  // Slide CRUD
  const addSlideWithLayout = (layoutType = 'blank') => {
    const now = Date.now();
    let newSlide = {
      id: `slide-${now}`,
      background: currentSlide.background || '#090d16',
      transition: 'Magic Move',
      transitionDuration: 1.0,
      elements: [],
      notes: ''
    };

    if (layoutType === 'title') {
      newSlide.elements = [
        {
          id: `el-${now}-1`,
          type: 'text',
          x: 100,
          y: 180,
          width: 760,
          content: 'Keynote Presentation Title',
          fontSize: 52,
          fontWeight: 'bold',
          color: '#ffffff',
          align: 'center'
        },
        {
          id: `el-${now}-2`,
          type: 'text',
          x: 100,
          y: 270,
          width: 760,
          content: 'Subtitle or Presenter Overview',
          fontSize: 24,
          color: '#94a3b8',
          align: 'center'
        }
      ];
    } else if (layoutType === 'three-cards') {
      newSlide.elements = [
        {
          id: `el-${now}-title`,
          type: 'text',
          x: 60,
          y: 60,
          width: 800,
          content: 'Strategic Pillars & Outcomes',
          fontSize: 36,
          fontWeight: 'bold',
          color: '#ffffff'
        },
        {
          id: `el-${now}-c1`,
          type: 'card',
          x: 60,
          y: 150,
          width: 260,
          height: 240,
          bg: 'rgba(30, 41, 59, 0.8)',
          title: 'Speed & Scale',
          content: 'Sub-millisecond reactivity with native hardware acceleration.'
        },
        {
          id: `el-${now}-c2`,
          type: 'card',
          x: 350,
          y: 150,
          width: 260,
          height: 240,
          bg: 'rgba(30, 41, 59, 0.8)',
          title: 'Format Freedom',
          content: 'Export cleanly to 14+ formats without vendor lock-in.'
        },
        {
          id: `el-${now}-c3`,
          type: 'card',
          x: 640,
          y: 150,
          width: 260,
          height: 240,
          bg: 'rgba(30, 41, 59, 0.8)',
          title: '100% Client Offline',
          content: 'Zero network reliance, fully secure on device.'
        }
      ];
    } else if (layoutType === 'big-stat') {
      newSlide.elements = [
        {
          id: `el-${now}-stat`,
          type: 'text',
          x: 80,
          y: 130,
          width: 800,
          content: '10x Faster',
          fontSize: 72,
          fontWeight: 'bold',
          color: '#38bdf8',
          align: 'left'
        },
        {
          id: `el-${now}-stat-lbl`,
          type: 'text',
          x: 80,
          y: 240,
          width: 700,
          content: 'Rendering benchmark improvement compared to traditional desktop office suites.',
          fontSize: 22,
          color: '#f8fafc',
          align: 'left'
        }
      ];
    } else if (layoutType === 'quote') {
      newSlide.elements = [
        {
          id: `el-${now}-q`,
          type: 'text',
          x: 100,
          y: 170,
          width: 760,
          content: '“Simplicity is the ultimate sophistication.”',
          fontSize: 38,
          fontWeight: 'bold',
          color: '#f8fafc',
          align: 'center'
        },
        {
          id: `el-${now}-qa`,
          type: 'text',
          x: 100,
          y: 260,
          width: 760,
          content: '— Leonardo da Vinci',
          fontSize: 20,
          color: '#a5b4fc',
          align: 'center'
        }
      ];
    } else {
      newSlide.elements = [
        {
          id: `el-${now}-blank`,
          type: 'text',
          x: 80,
          y: 80,
          width: 600,
          content: 'New Slide Title',
          fontSize: 40,
          fontWeight: 'bold',
          color: '#ffffff'
        }
      ];
    }

    const updated = [...slides];
    updated.splice(currentSlideIndex + 1, 0, newSlide);
    setSlides(updated);
    setCurrentSlideIndex(currentSlideIndex + 1);
    setSelectedElementId(null);
    setShowAddSlideMenu(false);
  };

  const duplicateSlide = () => {
    const clone = JSON.parse(JSON.stringify(currentSlide));
    clone.id = `slide-${Date.now()}`;
    const newSlides = [...slides];
    newSlides.splice(currentSlideIndex + 1, 0, clone);
    setSlides(newSlides);
    setCurrentSlideIndex(currentSlideIndex + 1);
  };

  const deleteSlide = () => {
    if (slides.length <= 1) return;
    const newSlides = slides.filter((_, idx) => idx !== currentSlideIndex);
    setSlides(newSlides);
    setCurrentSlideIndex(Math.max(0, currentSlideIndex - 1));
  };

  const moveSlide = (dir) => {
    const targetIdx = currentSlideIndex + dir;
    if (targetIdx < 0 || targetIdx >= slides.length) return;
    const updated = [...slides];
    const [moved] = updated.splice(currentSlideIndex, 1);
    updated.splice(targetIdx, 0, moved);
    setSlides(updated);
    setCurrentSlideIndex(targetIdx);
  };

  const updateCurrentSlide = (patch) => {
    setSlides(prev => {
      const updated = [...prev];
      updated[currentSlideIndex] = { ...updated[currentSlideIndex], ...patch };
      return updated;
    });
  };

  const applyThemeToAll = (theme) => {
    setSlides(prev => prev.map(s => ({
      ...s,
      background: theme.bg
    })));
  };

  // Element Actions
  const addElement = (type, customProps = {}) => {
    const now = Date.now();
    let newEl = null;

    if (type === 'text') {
      newEl = {
        id: `el-${now}`,
        type: 'text',
        x: 120,
        y: 160,
        width: 480,
        content: customProps.content || 'Click to edit text',
        fontSize: customProps.fontSize || 28,
        fontWeight: customProps.fontWeight || 'normal',
        fontFamily: 'sans',
        color: '#ffffff',
        align: 'left',
        ...customProps
      };
    } else if (type === 'shape') {
      newEl = {
        id: `el-${now}`,
        type: 'shape',
        shape: customProps.shape || 'rounded-rect',
        x: 200,
        y: 180,
        width: customProps.width || 200,
        height: customProps.height || 100,
        bg: customProps.bg || '#3b82f6',
        color: '#ffffff',
        content: customProps.content || 'Shape',
        ...customProps
      };
    } else if (type === 'card') {
      newEl = {
        id: `el-${now}`,
        type: 'card',
        x: 180,
        y: 140,
        width: 320,
        height: 200,
        bg: 'rgba(30, 41, 59, 0.85)',
        title: 'Feature Card',
        content: 'Highlight a key product takeaway or bullet point here.'
      };
    } else if (type === 'image') {
      newEl = {
        id: `el-${now}`,
        type: 'image',
        x: 200,
        y: 140,
        width: 340,
        height: 220,
        url: customProps.url || 'https://images.unsplash.com/photo-1550745165-9bc0b252726f?auto=format&fit=crop&w=800&q=80',
        caption: 'Slide Image'
      };
    }

    if (newEl) {
      const updatedElements = [...(currentSlide.elements || []), newEl];
      updateCurrentSlide({ elements: updatedElements });
      setSelectedElementId(newEl.id);
      setActiveInspectorTab('format');
    }
  };

  const updateElement = (elId, patch) => {
    const updatedElements = (currentSlide.elements || []).map(el => {
      if (el.id === elId) return { ...el, ...patch };
      return el;
    });
    updateCurrentSlide({ elements: updatedElements });
  };

  const deleteElement = (elId) => {
    const updatedElements = (currentSlide.elements || []).filter(el => el.id !== elId);
    updateCurrentSlide({ elements: updatedElements });
    setSelectedElementId(null);
  };

  const changeElementZIndex = (elId, direction) => {
    const elems = [...(currentSlide.elements || [])];
    const idx = elems.findIndex(e => e.id === elId);
    if (idx === -1) return;

    if (direction === 'top') {
      const [item] = elems.splice(idx, 1);
      elems.push(item);
    } else if (direction === 'bottom') {
      const [item] = elems.splice(idx, 1);
      elems.unshift(item);
    } else if (direction === 'up' && idx < elems.length - 1) {
      const temp = elems[idx];
      elems[idx] = elems[idx + 1];
      elems[idx + 1] = temp;
    } else if (direction === 'down' && idx > 0) {
      const temp = elems[idx];
      elems[idx] = elems[idx - 1];
      elems[idx - 1] = temp;
    }
    updateCurrentSlide({ elements: elems });
  };

  // Dragging Element on Canvas
  const handleElementMouseDown = (e, el) => {
    e.stopPropagation();
    setSelectedElementId(el.id);
    setIsDragging(true);

    const canvasRect = canvasRef.current.getBoundingClientRect();
    setDragOffset({
      x: (e.clientX - canvasRect.left) / canvasZoom - el.x,
      y: (e.clientY - canvasRect.top) / canvasZoom - el.y
    });
  };

  const handleCanvasMouseMove = (e) => {
    if (isDragging && selectedElement && canvasRef.current) {
      const canvasRect = canvasRef.current.getBoundingClientRect();
      const newX = Math.round((e.clientX - canvasRect.left) / canvasZoom - dragOffset.x);
      const newY = Math.round((e.clientY - canvasRect.top) / canvasZoom - dragOffset.y);

      // Snap to canvas boundary
      const boundedX = Math.max(0, Math.min(960 - (selectedElement.width || 100), newX));
      const boundedY = Math.max(0, Math.min(540 - (selectedElement.height || 40), newY));

      updateElement(selectedElement.id, { x: boundedX, y: boundedY });
    } else if (isResizing && selectedElement && initialResizeState && canvasRef.current) {
      const canvasRect = canvasRef.current.getBoundingClientRect();
      const currentMouseX = (e.clientX - canvasRect.left) / canvasZoom;
      const currentMouseY = (e.clientY - canvasRect.top) / canvasZoom;
      const deltaX = currentMouseX - initialResizeState.mouseX;
      const deltaY = currentMouseY - initialResizeState.mouseY;

      let newWidth = initialResizeState.width;
      let newHeight = initialResizeState.height;

      if (resizeHandle.includes('e')) newWidth = Math.max(40, initialResizeState.width + deltaX);
      if (resizeHandle.includes('s')) newHeight = Math.max(30, initialResizeState.height + deltaY);

      updateElement(selectedElement.id, { width: Math.round(newWidth), height: Math.round(newHeight) });
    }
  };

  const handleCanvasMouseUp = () => {
    setIsDragging(false);
    setIsResizing(false);
  };

  // Start Resizing Handle
  const handleResizeStart = (e, handle) => {
    e.stopPropagation();
    setIsResizing(true);
    setResizeHandle(handle);
    const canvasRect = canvasRef.current.getBoundingClientRect();
    setInitialResizeState({
      mouseX: (e.clientX - canvasRect.left) / canvasZoom,
      mouseY: (e.clientY - canvasRect.top) / canvasZoom,
      width: selectedElement.width || 200,
      height: selectedElement.height || 100
    });
  };

  // Save Project
  const handleSave = () => {
    const project = {
      id: activeProject?.id || `deck-${Date.now()}`,
      title: deckTitle,
      appId: 'powerpoint',
      data: {
        slides,
        presenterName,
        aspectRatio
      }
    };
    if (onSaveProject) onSaveProject(project);
    setSavedNotification(true);
    setTimeout(() => setSavedNotification(false), 2000);
  };

  // Trigger preview of the slide transition
  const triggerTransitionPreview = () => {
    setTransitionPreviewing(true);
    setTimeout(() => {
      setTransitionPreviewing(false);
    }, (currentSlide.transitionDuration || 1) * 1000);
  };

  // Presenter Drawing Pen
  const handlePresenterCanvasMouseDown = (e) => {
    if (!isDrawingPen) return;
    isPenDownRef.current = true;
    const rect = e.currentTarget.getBoundingClientRect();
    const x = e.clientX - rect.left;
    const y = e.clientY - rect.top;
    setPenStrokes(prev => [...prev, { color: penColor, points: [{ x, y }] }]);
  };

  const handlePresenterCanvasMouseMove = (e) => {
    if (!isDrawingPen || !isPenDownRef.current) return;
    const rect = e.currentTarget.getBoundingClientRect();
    const x = e.clientX - rect.left;
    const y = e.clientY - rect.top;

    setPenStrokes(prev => {
      const updated = [...prev];
      const currentStroke = updated[updated.length - 1];
      if (currentStroke) {
        currentStroke.points.push({ x, y });
      }
      return updated;
    });
  };

  const handlePresenterCanvasMouseUp = () => {
    isPenDownRef.current = false;
  };

  const formatTimer = (seconds) => {
    const m = Math.floor(seconds / 60);
    const s = seconds % 60;
    return `${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}`;
  };

  return (
    <div className="flex flex-col h-full bg-slate-900 text-slate-100 select-none overflow-hidden">
      {/* 🍏 Apple Keynote Top Command Bar */}
      <header className="flex items-center justify-between px-4 py-2 bg-slate-800/90 border-b border-slate-700/80 shadow-md backdrop-blur-md z-20">
        {/* Left: Keynote Branding & Presentation Title */}
        <div className="flex items-center gap-3">
          <div className="w-8 h-8 rounded-lg bg-gradient-to-tr from-sky-600 to-blue-500 flex items-center justify-center text-white shadow-md shadow-blue-500/20">
            <Presentation className="w-4 h-4" />
          </div>
          <div>
            <div className="flex items-center gap-2">
              <input
                type="text"
                value={deckTitle}
                onChange={(e) => setDeckTitle(e.target.value)}
                className="font-semibold text-sm text-slate-100 bg-transparent hover:bg-slate-700/50 px-1.5 py-0.5 rounded outline-none border border-transparent focus:border-blue-500 transition-colors"
              />
              <span className="text-[10px] px-1.5 py-0.5 rounded bg-blue-500/20 text-blue-400 font-mono">
                {aspectRatio}
              </span>
            </div>
            <div className="text-[11px] text-slate-400 flex items-center gap-2 px-1.5">
              <span>Apple Keynote Studio</span>
              <span>•</span>
              <span>Slide {currentSlideIndex + 1} of {slides.length}</span>
            </div>
          </div>
        </div>

        {/* Center: Insert Element Keynote Toolbar */}
        <div className="flex items-center bg-slate-700/60 p-1 rounded-lg border border-slate-600/60 shadow-inner gap-1">
          {/* Add Slide Dropdown */}
          <div className="relative">
            <button
              onClick={() => setShowAddSlideMenu(!showAddSlideMenu)}
              className="flex items-center gap-1 px-2.5 py-1 text-xs font-medium text-slate-200 hover:text-white hover:bg-slate-600 rounded transition-colors"
            >
              <Plus className="w-3.5 h-3.5 text-emerald-400" />
              <span>Add Slide</span>
            </button>
            {showAddSlideMenu && (
              <div className="absolute top-full left-0 mt-1.5 w-48 bg-slate-800 border border-slate-700 rounded-lg shadow-xl p-1 z-50 animate-fade-in text-xs">
                <button
                  onClick={() => addSlideWithLayout('title')}
                  className="w-full text-left px-2.5 py-1.5 rounded hover:bg-slate-700 text-slate-200 flex items-center gap-2"
                >
                  <Type className="w-3.5 h-3.5 text-blue-400" /> Title Slide
                </button>
                <button
                  onClick={() => addSlideWithLayout('three-cards')}
                  className="w-full text-left px-2.5 py-1.5 rounded hover:bg-slate-700 text-slate-200 flex items-center gap-2"
                >
                  <Grid className="w-3.5 h-3.5 text-emerald-400" /> 3 Feature Cards
                </button>
                <button
                  onClick={() => addSlideWithLayout('big-stat')}
                  className="w-full text-left px-2.5 py-1.5 rounded hover:bg-slate-700 text-slate-200 flex items-center gap-2"
                >
                  <Star className="w-3.5 h-3.5 text-amber-400" /> Big Stat Metric
                </button>
                <button
                  onClick={() => addSlideWithLayout('quote')}
                  className="w-full text-left px-2.5 py-1.5 rounded hover:bg-slate-700 text-slate-200 flex items-center gap-2"
                >
                  <MessageSquare className="w-3.5 h-3.5 text-purple-400" /> Keynote Quote
                </button>
                <button
                  onClick={() => addSlideWithLayout('blank')}
                  className="w-full text-left px-2.5 py-1.5 rounded hover:bg-slate-700 text-slate-200 flex items-center gap-2"
                >
                  <Square className="w-3.5 h-3.5 text-slate-400" /> Blank Slide
                </button>
              </div>
            )}
          </div>

          <div className="w-px h-4 bg-slate-600 mx-0.5" />

          {/* Insert Tools */}
          <button
            onClick={() => addElement('text')}
            className="flex items-center gap-1 px-2.5 py-1 text-xs font-medium text-slate-200 hover:text-white hover:bg-slate-600 rounded transition-colors"
            title="Insert Text Box"
          >
            <Type className="w-3.5 h-3.5 text-blue-400" /> Text
          </button>
          <button
            onClick={() => addElement('shape', { shape: 'rounded-rect', bg: '#2563eb' })}
            className="flex items-center gap-1 px-2.5 py-1 text-xs font-medium text-slate-200 hover:text-white hover:bg-slate-600 rounded transition-colors"
            title="Insert Shape"
          >
            <Square className="w-3.5 h-3.5 text-emerald-400" /> Shape
          </button>
          <button
            onClick={() => addElement('shape', { shape: 'pill', bg: '#8b5cf6', width: 140, height: 36, content: 'Badge' })}
            className="flex items-center gap-1 px-2.5 py-1 text-xs font-medium text-slate-200 hover:text-white hover:bg-slate-600 rounded transition-colors"
            title="Insert Pill Badge"
          >
            <Circle className="w-3.5 h-3.5 text-purple-400" /> Badge
          </button>
          <button
            onClick={() => addElement('card')}
            className="flex items-center gap-1 px-2.5 py-1 text-xs font-medium text-slate-200 hover:text-white hover:bg-slate-600 rounded transition-colors"
            title="Insert Feature Card"
          >
            <Layers className="w-3.5 h-3.5 text-amber-400" /> Card
          </button>
          <button
            onClick={() => addElement('image')}
            className="flex items-center gap-1 px-2.5 py-1 text-xs font-medium text-slate-200 hover:text-white hover:bg-slate-600 rounded transition-colors"
            title="Insert Image"
          >
            <ImageIcon className="w-3.5 h-3.5 text-pink-400" /> Image
          </button>
        </div>

        {/* Right: Actions, Present, Export, Inspector Toggle */}
        <div className="flex items-center gap-2">
          {savedNotification && (
            <span className="text-xs text-emerald-400 font-medium px-2 py-0.5 bg-emerald-950/60 rounded border border-emerald-800">
              Saved!
            </span>
          )}

          <button
            onClick={handleSave}
            className="flex items-center gap-1 px-2.5 py-1.5 bg-slate-700 hover:bg-slate-600 text-slate-200 hover:text-white rounded text-xs font-medium transition-colors"
          >
            <Save className="w-3.5 h-3.5" /> Save
          </button>

          {/* 🍏 Keynote Signature Play Button */}
          <button
            onClick={() => {
              setIsPresenterMode(true);
              setIsBlackout(false);
            }}
            className="flex items-center gap-1.5 px-3.5 py-1.5 bg-gradient-to-r from-emerald-600 to-teal-500 hover:from-emerald-500 hover:to-teal-400 text-white rounded text-xs font-semibold shadow-md shadow-emerald-600/30 transition-all"
          >
            <Play className="w-3.5 h-3.5 fill-white" /> Play
          </button>

          {/* 📦 All File Formats Export Button */}
          <button
            onClick={() => setShowExportModal(true)}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-blue-600 hover:bg-blue-500 text-white rounded text-xs font-semibold shadow-md shadow-blue-600/30 transition-all"
          >
            <Download className="w-3.5 h-3.5" /> Export Formats
          </button>

          <div className="w-px h-4 bg-slate-700 mx-1" />

          {/* Keynote 3-Tab Inspector Switcher */}
          <div className="flex bg-slate-700/80 p-0.5 rounded-lg border border-slate-600/70 text-xs">
            <button
              onClick={() => setActiveInspectorTab('format')}
              className={`px-2.5 py-1 rounded font-medium transition-all ${
                activeInspectorTab === 'format'
                  ? 'bg-blue-600 text-white shadow-sm'
                  : 'text-slate-300 hover:text-white'
              }`}
            >
              Format
            </button>
            <button
              onClick={() => setActiveInspectorTab('animate')}
              className={`px-2.5 py-1 rounded font-medium transition-all ${
                activeInspectorTab === 'animate'
                  ? 'bg-blue-600 text-white shadow-sm'
                  : 'text-slate-300 hover:text-white'
              }`}
            >
              Animate
            </button>
            <button
              onClick={() => setActiveInspectorTab('document')}
              className={`px-2.5 py-1 rounded font-medium transition-all ${
                activeInspectorTab === 'document'
                  ? 'bg-blue-600 text-white shadow-sm'
                  : 'text-slate-300 hover:text-white'
              }`}
            >
              Document
            </button>
          </div>
        </div>
      </header>

      {/* Main Keynote Studio Layout (Filmstrip + Stage + Inspector) */}
      <div className="flex-1 flex overflow-hidden">
        {/* Left: Keynote Slide Navigator / Filmstrip */}
        <aside className="w-56 bg-slate-900 border-r border-slate-800 flex flex-col p-3 overflow-y-auto">
          <div className="flex items-center justify-between mb-3 text-xs text-slate-400 font-semibold tracking-wider uppercase">
            <span>Slides ({slides.length})</span>
            <div className="flex items-center gap-1">
              <button
                onClick={() => moveSlide(-1)}
                disabled={currentSlideIndex === 0}
                title="Move Slide Up"
                className="p-1 hover:bg-slate-800 rounded disabled:opacity-30 text-slate-400 hover:text-white"
              >
                <ArrowUp className="w-3.5 h-3.5" />
              </button>
              <button
                onClick={() => moveSlide(1)}
                disabled={currentSlideIndex === slides.length - 1}
                title="Move Slide Down"
                className="p-1 hover:bg-slate-800 rounded disabled:opacity-30 text-slate-400 hover:text-white"
              >
                <ArrowDown className="w-3.5 h-3.5" />
              </button>
              <button
                onClick={duplicateSlide}
                title="Duplicate Slide"
                className="p-1 hover:bg-slate-800 rounded text-slate-400 hover:text-white"
              >
                <Copy className="w-3.5 h-3.5" />
              </button>
              <button
                onClick={deleteSlide}
                disabled={slides.length <= 1}
                title="Delete Slide"
                className="p-1 hover:bg-red-950/60 text-slate-400 hover:text-red-400 rounded disabled:opacity-30"
              >
                <Trash2 className="w-3.5 h-3.5" />
              </button>
            </div>
          </div>

          <div className="space-y-3">
            {slides.map((s, idx) => {
              const isSelected = currentSlideIndex === idx;
              const firstTitle = s.elements?.find(e => e.type === 'text')?.content || `Slide ${idx + 1}`;

              return (
                <div
                  key={s.id}
                  onClick={() => {
                    setCurrentSlideIndex(idx);
                    setSelectedElementId(null);
                  }}
                  className={`group relative cursor-pointer rounded-xl p-2 transition-all border ${
                    isSelected
                      ? 'border-blue-500 bg-slate-800/90 shadow-lg shadow-blue-500/10 ring-2 ring-blue-500/30'
                      : 'border-slate-800 bg-slate-800/40 hover:border-slate-700 hover:bg-slate-800/60'
                  }`}
                >
                  <div className="flex items-center justify-between text-[11px] mb-1.5 px-0.5">
                    <span className={`font-semibold ${isSelected ? 'text-blue-400' : 'text-slate-400'}`}>
                      {idx + 1}
                    </span>
                    <span className="text-[10px] text-slate-400 font-mono truncate max-w-[120px]">
                      {s.transition || 'Magic Move'}
                    </span>
                  </div>

                  {/* Thumbnail Preview */}
                  <div
                    className="w-full h-24 rounded-lg overflow-hidden relative p-2 shadow-inner border border-white/5"
                    style={{
                      background: s.background === 'transparent'
                        ? 'repeating-conic-gradient(#334155 0% 25%, #1e293b 0% 50%) 50% / 14px 14px'
                        : s.background
                    }}
                  >
                    <div className="text-[9px] font-semibold text-white/90 line-clamp-2 leading-tight">
                      {firstTitle}
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        </aside>

        {/* Center: Presentation Stage Viewport */}
        <main
          className="flex-1 flex flex-col bg-slate-950 relative overflow-hidden items-center justify-between p-4"
          onMouseMove={handleCanvasMouseMove}
          onMouseUp={handleCanvasMouseUp}
        >
          {/* Top Stage Helper Bar (Zoom & Quick Presets) */}
          <div className="w-full max-w-[960px] flex items-center justify-between text-xs text-slate-400 py-1">
            <div className="flex items-center gap-3">
              <span>Canvas: {aspectRatio === '16:9' ? '1920 × 1080 (16:9 Widescreen)' : '1024 × 768 (4:3 Standard)'}</span>
              {selectedElement && (
                <span className="text-blue-400 font-mono">
                  Selected: {selectedElement.type} (x: {selectedElement.x}, y: {selectedElement.y}, w: {selectedElement.width}, h: {selectedElement.height})
                </span>
              )}
            </div>

            <div className="flex items-center gap-2">
              <span className="text-[11px]">Zoom:</span>
              <button
                onClick={() => setCanvasZoom(0.75)}
                className={`px-1.5 py-0.5 rounded text-[11px] ${canvasZoom === 0.75 ? 'bg-blue-600 text-white' : 'hover:bg-slate-800'}`}
              >
                75%
              </button>
              <button
                onClick={() => setCanvasZoom(1)}
                className={`px-1.5 py-0.5 rounded text-[11px] ${canvasZoom === 1 ? 'bg-blue-600 text-white' : 'hover:bg-slate-800'}`}
              >
                100%
              </button>
              <button
                onClick={() => setShowNotesDrawer(!showNotesDrawer)}
                className={`px-2 py-0.5 rounded text-[11px] flex items-center gap-1 ${
                  showNotesDrawer ? 'bg-slate-800 text-blue-400' : 'hover:bg-slate-800'
                }`}
              >
                <MessageSquare className="w-3 h-3" /> Notes
              </button>
            </div>
          </div>

          {/* 16:9 Slide Canvas with Dragging and Resizing */}
          <div
            ref={canvasRef}
            onClick={() => setSelectedElementId(null)}
            className={`rounded-2xl shadow-2xl relative overflow-hidden select-none border border-slate-700/60 transition-all ${
              transitionPreviewing ? 'animate-pulse scale-95 duration-700' : ''
            }`}
            style={{
              width: '960px',
              height: aspectRatio === '16:9' ? '540px' : '720px',
              transform: `scale(${canvasZoom})`,
              transformOrigin: 'top center',
              background: currentSlide.background === 'transparent'
                ? 'repeating-conic-gradient(#334155 0% 25%, #1e293b 0% 50%) 50% / 24px 24px'
                : currentSlide.background
            }}
          >
            {(currentSlide.elements || []).map((el) => {
              const isSelected = selectedElementId === el.id;

              return (
                <div
                  key={el.id}
                  onMouseDown={(e) => handleElementMouseDown(e, el)}
                  className={`absolute group cursor-move ${
                    isSelected ? 'ring-2 ring-blue-500 shadow-xl' : 'hover:ring-1 hover:ring-blue-400/50'
                  }`}
                  style={{
                    left: `${el.x}px`,
                    top: `${el.y}px`,
                    width: `${el.width}px`,
                    height: el.height ? `${el.height}px` : 'auto',
                    opacity: el.opacity !== undefined ? el.opacity : 1
                  }}
                >
                  {/* Element Renderers */}
                  {el.type === 'text' && (
                    <div
                      style={{
                        color: el.color || '#ffffff',
                        fontSize: `${el.fontSize || 24}px`,
                        fontWeight: el.fontWeight || 'normal',
                        textAlign: el.align || 'left',
                        fontFamily: el.fontFamily === 'serif' ? 'Georgia, serif' : el.fontFamily === 'mono' ? 'monospace' : 'inherit',
                        lineHeight: el.lineHeight || 1.3
                      }}
                      className="p-1 outline-none"
                    >
                      <input
                        type="text"
                        value={el.content || ''}
                        onChange={(e) => updateElement(el.id, { content: e.target.value })}
                        className="bg-transparent w-full outline-none font-inherit text-inherit"
                      />
                    </div>
                  )}

                  {el.type === 'shape' && (
                    <div
                      className={`w-full h-full flex items-center justify-center font-semibold text-xs transition-all ${
                        el.shape === 'circle' ? 'rounded-full' : el.shape === 'pill' ? 'rounded-full' : 'rounded-xl'
                      }`}
                      style={{
                        backgroundColor: el.bg,
                        color: el.color || '#ffffff'
                      }}
                    >
                      {el.content}
                    </div>
                  )}

                  {el.type === 'card' && (
                    <div
                      className="w-full h-full p-4 rounded-xl border border-white/10 shadow-lg flex flex-col justify-between"
                      style={{ backgroundColor: el.bg }}
                    >
                      <div className="font-bold text-white text-base leading-tight mb-2">{el.title}</div>
                      <div className="text-slate-300 text-xs leading-relaxed">{el.content}</div>
                    </div>
                  )}

                  {el.type === 'image' && (
                    <img
                      src={el.url}
                      alt={el.caption || 'Slide visual'}
                      className="w-full h-full object-cover rounded-xl shadow-md border border-white/10 pointer-events-none"
                    />
                  )}

                  {/* 8-Point Keynote Resize Handles when selected */}
                  {isSelected && (
                    <>
                      <div
                        onMouseDown={(e) => handleResizeStart(e, 'se')}
                        className="absolute -bottom-1.5 -right-1.5 w-3 h-3 bg-white border-2 border-blue-600 rounded-full cursor-se-resize shadow"
                      />
                      <div
                        onMouseDown={(e) => handleResizeStart(e, 'e')}
                        className="absolute top-1/2 -right-1.5 -translate-y-1/2 w-3 h-3 bg-white border-2 border-blue-600 rounded-full cursor-e-resize shadow"
                      />
                      <div
                        onMouseDown={(e) => handleResizeStart(e, 's')}
                        className="absolute -bottom-1.5 left-1/2 -translate-x-1/2 w-3 h-3 bg-white border-2 border-blue-600 rounded-full cursor-s-resize shadow"
                      />
                    </>
                  )}
                </div>
              );
            })}
          </div>

          {/* Bottom Presenter Notes Drawer (Keynote Style) */}
          {showNotesDrawer && (
            <div className="w-full max-w-[960px] bg-slate-900/90 rounded-xl p-3 border border-slate-800 shadow-lg flex items-start gap-3 backdrop-blur-md">
              <MessageSquare className="w-4 h-4 text-blue-400 mt-1 flex-shrink-0" />
              <div className="flex-1">
                <div className="flex items-center justify-between mb-1">
                  <span className="text-xs font-semibold text-slate-300">
                    Presenter Speaker Notes (Slide {currentSlideIndex + 1})
                  </span>
                  <span className="text-[11px] text-slate-400">Notes display on dual presenter screen</span>
                </div>
                <textarea
                  value={currentSlide.notes || ''}
                  onChange={(e) => updateCurrentSlide({ notes: e.target.value })}
                  placeholder="Add private speaker notes, pacing cues, or speech talking points..."
                  rows={2}
                  className="w-full bg-slate-950 border border-slate-800 rounded-lg p-2 text-xs text-slate-200 outline-none focus:border-blue-500 transition-colors"
                />
              </div>
            </div>
          )}
        </main>

        {/* Right: Keynote 3-Tab Inspector Panel */}
        <aside className="w-80 bg-slate-900 border-l border-slate-800 flex flex-col p-4 overflow-y-auto">
          {/* TAB 1: FORMAT INSPECTOR */}
          {activeInspectorTab === 'format' && (
            <div className="space-y-5 animate-fade-in text-xs">
              {selectedElement ? (
                <>
                  <div className="flex items-center justify-between pb-2 border-b border-slate-800">
                    <span className="font-semibold text-slate-200 uppercase tracking-wider text-[11px]">
                      Format {selectedElement.type.toUpperCase()}
                    </span>
                    <button
                      onClick={() => deleteElement(selectedElement.id)}
                      className="text-red-400 hover:text-red-300 text-xs flex items-center gap-1 font-medium"
                    >
                      <Trash2 className="w-3.5 h-3.5" /> Delete
                    </button>
                  </div>

                  {/* Typography Controls if element has text */}
                  {selectedElement.type === 'text' && (
                    <div className="space-y-3">
                      <span className="font-semibold text-slate-300 block">Typography</span>

                      <div className="flex items-center gap-2">
                        <span className="text-slate-400 w-16">Font:</span>
                        <select
                          value={selectedElement.fontFamily || 'sans'}
                          onChange={(e) => updateElement(selectedElement.id, { fontFamily: e.target.value })}
                          className="flex-1 bg-slate-800 border border-slate-700 rounded px-2 py-1 text-slate-200"
                        >
                          <option value="sans">SF Pro / System Sans</option>
                          <option value="serif">Keynote Editorial Serif</option>
                          <option value="mono">Technical Monospace</option>
                        </select>
                      </div>

                      <div className="flex items-center gap-2">
                        <span className="text-slate-400 w-16">Size:</span>
                        <input
                          type="range"
                          min="14"
                          max="96"
                          value={selectedElement.fontSize || 24}
                          onChange={(e) => updateElement(selectedElement.id, { fontSize: Number(e.target.value) })}
                          className="flex-1 accent-blue-500"
                        />
                        <span className="font-mono text-slate-300 w-8">{selectedElement.fontSize || 24}px</span>
                      </div>

                      <div className="flex items-center gap-2">
                        <span className="text-slate-400 w-16">Weight:</span>
                        <div className="flex gap-1 flex-1">
                          {['normal', 'semibold', 'bold'].map(w => (
                            <button
                              key={w}
                              onClick={() => updateElement(selectedElement.id, { fontWeight: w })}
                              className={`flex-1 py-1 rounded capitalize ${
                                (selectedElement.fontWeight || 'normal') === w
                                  ? 'bg-blue-600 text-white font-bold'
                                  : 'bg-slate-800 text-slate-300 hover:bg-slate-700'
                              }`}
                            >
                              {w}
                            </button>
                          ))}
                        </div>
                      </div>

                      <div className="flex items-center gap-2">
                        <span className="text-slate-400 w-16">Align:</span>
                        <div className="flex gap-1 flex-1">
                          {[
                            { id: 'left', icon: AlignLeft },
                            { id: 'center', icon: AlignCenter },
                            { id: 'right', icon: AlignRight }
                          ].map(al => {
                            const Icon = al.icon;
                            return (
                              <button
                                key={al.id}
                                onClick={() => updateElement(selectedElement.id, { align: al.id })}
                                className={`flex-1 py-1 rounded flex items-center justify-center ${
                                  (selectedElement.align || 'left') === al.id
                                    ? 'bg-blue-600 text-white'
                                    : 'bg-slate-800 text-slate-300 hover:bg-slate-700'
                                }`}
                              >
                                <Icon className="w-3.5 h-3.5" />
                              </button>
                            );
                          })}
                        </div>
                      </div>

                      <div className="flex items-center gap-2">
                        <span className="text-slate-400 w-16">Color:</span>
                        <input
                          type="color"
                          value={selectedElement.color || '#ffffff'}
                          onChange={(e) => updateElement(selectedElement.id, { color: e.target.value })}
                          className="w-8 h-8 rounded border border-slate-700 bg-transparent cursor-pointer"
                        />
                        <div className="flex gap-1.5 flex-1">
                          {['#ffffff', '#38bdf8', '#34d399', '#f59e0b', '#f43f5e', '#a855f7'].map(c => (
                            <button
                              key={c}
                              onClick={() => updateElement(selectedElement.id, { color: c })}
                              className="w-5 h-5 rounded-full border border-slate-600"
                              style={{ backgroundColor: c }}
                            />
                          ))}
                        </div>
                      </div>
                    </div>
                  )}

                  {/* Shape & Card Styles */}
                  {(selectedElement.type === 'shape' || selectedElement.type === 'card') && (
                    <div className="space-y-3">
                      <span className="font-semibold text-slate-300 block">Style & Fill</span>

                      <div className="flex items-center gap-2">
                        <span className="text-slate-400 w-16">Fill Color:</span>
                        <input
                          type="color"
                          value={selectedElement.bg || '#3b82f6'}
                          onChange={(e) => updateElement(selectedElement.id, { bg: e.target.value })}
                          className="w-8 h-8 rounded border border-slate-700 bg-transparent cursor-pointer"
                        />
                        <div className="flex gap-1.5 flex-1">
                          {['#3b82f6', '#10b981', '#8b5cf6', '#f59e0b', '#ef4444', '#1e293b'].map(c => (
                            <button
                              key={c}
                              onClick={() => updateElement(selectedElement.id, { bg: c })}
                              className="w-5 h-5 rounded-full border border-slate-600"
                              style={{ backgroundColor: c }}
                            />
                          ))}
                        </div>
                      </div>

                      {selectedElement.type === 'card' && (
                        <>
                          <div className="space-y-1">
                            <span className="text-slate-400">Card Title:</span>
                            <input
                              type="text"
                              value={selectedElement.title || ''}
                              onChange={(e) => updateElement(selectedElement.id, { title: e.target.value })}
                              className="w-full bg-slate-800 border border-slate-700 rounded p-1.5 text-slate-100"
                            />
                          </div>
                          <div className="space-y-1">
                            <span className="text-slate-400">Card Body:</span>
                            <textarea
                              value={selectedElement.content || ''}
                              onChange={(e) => updateElement(selectedElement.id, { content: e.target.value })}
                              rows={3}
                              className="w-full bg-slate-800 border border-slate-700 rounded p-1.5 text-slate-100"
                            />
                          </div>
                        </>
                      )}
                    </div>
                  )}

                  {/* Arrange & Stacking */}
                  <div className="space-y-2 pt-3 border-t border-slate-800">
                    <span className="font-semibold text-slate-300 block">Layer Ordering</span>
                    <div className="grid grid-cols-2 gap-1.5">
                      <button
                        onClick={() => changeElementZIndex(selectedElement.id, 'top')}
                        className="py-1 px-2 bg-slate-800 hover:bg-slate-700 text-slate-200 rounded text-center"
                      >
                        Bring to Front
                      </button>
                      <button
                        onClick={() => changeElementZIndex(selectedElement.id, 'bottom')}
                        className="py-1 px-2 bg-slate-800 hover:bg-slate-700 text-slate-200 rounded text-center"
                      >
                        Send to Back
                      </button>
                      <button
                        onClick={() => changeElementZIndex(selectedElement.id, 'up')}
                        className="py-1 px-2 bg-slate-800 hover:bg-slate-700 text-slate-200 rounded text-center"
                      >
                        Forward
                      </button>
                      <button
                        onClick={() => changeElementZIndex(selectedElement.id, 'down')}
                        className="py-1 px-2 bg-slate-800 hover:bg-slate-700 text-slate-200 rounded text-center"
                      >
                        Backward
                      </button>
                    </div>
                  </div>
                </>
              ) : (
                /* Slide Background & Theme Format when no element is selected */
                <div className="space-y-4">
                  <span className="font-semibold text-slate-200 uppercase tracking-wider text-[11px] block pb-2 border-b border-slate-800">
                    Slide Background & Themes
                  </span>

                  <span className="text-slate-400 block">Apple Keynote Theme Palettes:</span>
                  <div className="grid grid-cols-2 gap-2">
                    {KEYNOTE_THEMES.map(theme => (
                      <button
                        key={theme.id}
                        onClick={() => updateCurrentSlide({ background: theme.bg })}
                        className={`p-2 rounded-xl border transition-all flex flex-col items-center gap-1.5 group text-left ${
                          currentSlide.background === theme.bg
                            ? 'border-blue-500 bg-blue-500/10 ring-1 ring-blue-500'
                            : 'border-slate-700 hover:border-blue-500'
                        }`}
                      >
                        <div
                          className="w-full h-12 rounded-lg shadow-inner border border-white/10 flex items-center justify-center"
                          style={{
                            background: theme.isTransparent
                              ? 'repeating-conic-gradient(#334155 0% 25%, #1e293b 0% 50%) 50% / 10px 10px'
                              : theme.bg
                          }}
                        >
                          {theme.isTransparent && (
                            <span className="text-[10px] font-bold px-1.5 py-0.5 rounded bg-black/60 text-white backdrop-blur-sm">
                              Alpha
                            </span>
                          )}
                        </div>
                        <span className="text-[11px] font-medium text-slate-300 group-hover:text-white">
                          {theme.name}
                        </span>
                      </button>
                    ))}
                  </div>

                  <div className="pt-2">
                    <button
                      onClick={() => {
                        const theme = KEYNOTE_THEMES.find(t => t.bg === currentSlide.background) || KEYNOTE_THEMES[0];
                        applyThemeToAll(theme);
                      }}
                      className="w-full py-2 bg-slate-800 hover:bg-slate-700 text-slate-200 rounded-lg text-xs font-semibold flex items-center justify-center gap-1.5 transition-colors"
                    >
                      <Sparkles className="w-3.5 h-3.5 text-blue-400" /> Apply Theme to All Slides
                    </button>
                  </div>
                </div>
              )}
            </div>
          )}

          {/* TAB 2: ANIMATE INSPECTOR (Transitions & Builds) */}
          {activeInspectorTab === 'animate' && (
            <div className="space-y-5 animate-fade-in text-xs">
              <span className="font-semibold text-slate-200 uppercase tracking-wider text-[11px] block pb-2 border-b border-slate-800">
                Keynote Slide Transition
              </span>

              <div className="space-y-2">
                <span className="text-slate-400 block">Transition Effect:</span>
                <div className="grid grid-cols-2 gap-1.5">
                  {['Magic Move', 'Cube 3D', 'Dissolve', 'Wipe Right', 'Push Up', 'Flip 3D', 'Iris Zoom'].map(effect => (
                    <button
                      key={effect}
                      onClick={() => updateCurrentSlide({ transition: effect })}
                      className={`p-2 rounded-lg font-medium text-left transition-all ${
                        (currentSlide.transition || 'Magic Move') === effect
                          ? 'bg-blue-600 text-white shadow-md'
                          : 'bg-slate-800 text-slate-300 hover:bg-slate-700'
                      }`}
                    >
                      {effect}
                    </button>
                  ))}
                </div>
              </div>

              <div className="space-y-1 pt-2">
                <div className="flex justify-between text-slate-400">
                  <span>Duration:</span>
                  <span className="font-mono text-slate-200">{currentSlide.transitionDuration || 1.0}s</span>
                </div>
                <input
                  type="range"
                  min="0.3"
                  max="3.0"
                  step="0.1"
                  value={currentSlide.transitionDuration || 1.0}
                  onChange={(e) => updateCurrentSlide({ transitionDuration: parseFloat(e.target.value) })}
                  className="w-full accent-blue-500"
                />
              </div>

              <button
                onClick={triggerTransitionPreview}
                className="w-full py-2 bg-blue-600 hover:bg-blue-500 text-white rounded-lg font-semibold flex items-center justify-center gap-2 shadow-md transition-all"
              >
                <Play className="w-3.5 h-3.5 fill-white" /> Preview Transition
              </button>

              <div className="pt-3 border-t border-slate-800">
                <span className="font-semibold text-slate-300 block mb-2">Build-In Object Animations</span>
                <p className="text-slate-400 text-[11px] leading-relaxed">
                  Keynote automatically synchronizes build-in and build-out object trajectories based on Magic Move layout geometry.
                </p>
              </div>
            </div>
          )}

          {/* TAB 3: DOCUMENT INSPECTOR */}
          {activeInspectorTab === 'document' && (
            <div className="space-y-5 animate-fade-in text-xs">
              <span className="font-semibold text-slate-200 uppercase tracking-wider text-[11px] block pb-2 border-b border-slate-800">
                Document Properties
              </span>

              <div className="space-y-2">
                <span className="text-slate-400">Presentation Deck Title:</span>
                <input
                  type="text"
                  value={deckTitle}
                  onChange={(e) => setDeckTitle(e.target.value)}
                  className="w-full bg-slate-800 border border-slate-700 rounded-lg p-2 text-slate-100 outline-none focus:border-blue-500"
                />
              </div>

              <div className="space-y-2">
                <span className="text-slate-400">Presenter Name:</span>
                <input
                  type="text"
                  value={presenterName}
                  onChange={(e) => setPresenterName(e.target.value)}
                  className="w-full bg-slate-800 border border-slate-700 rounded-lg p-2 text-slate-100 outline-none focus:border-blue-500"
                />
              </div>

              <div className="space-y-2">
                <span className="text-slate-400">Slide Aspect Ratio:</span>
                <div className="grid grid-cols-2 gap-2">
                  <button
                    onClick={() => setAspectRatio('16:9')}
                    className={`p-2.5 rounded-lg border text-center transition-all ${
                      aspectRatio === '16:9'
                        ? 'border-blue-500 bg-blue-600/20 text-white font-semibold'
                        : 'border-slate-700 bg-slate-800 text-slate-300 hover:bg-slate-700'
                    }`}
                  >
                    <div className="font-bold">16:9</div>
                    <div className="text-[10px] text-slate-400">Widescreen HD</div>
                  </button>
                  <button
                    onClick={() => setAspectRatio('4:3')}
                    className={`p-2.5 rounded-lg border text-center transition-all ${
                      aspectRatio === '4:3'
                        ? 'border-blue-500 bg-blue-600/20 text-white font-semibold'
                        : 'border-slate-700 bg-slate-800 text-slate-300 hover:bg-slate-700'
                    }`}
                  >
                    <div className="font-bold">4:3</div>
                    <div className="text-[10px] text-slate-400">Standard Keynote</div>
                  </button>
                </div>
              </div>

              <div className="pt-3 border-t border-slate-800 space-y-2 text-slate-400">
                <div className="flex justify-between">
                  <span>Total Slides:</span>
                  <span className="font-mono text-slate-200">{slides.length}</span>
                </div>
                <div className="flex justify-between">
                  <span>Total Elements:</span>
                  <span className="font-mono text-slate-200">
                    {slides.reduce((acc, s) => acc + (s.elements?.length || 0), 0)}
                  </span>
                </div>
                <div className="flex justify-between">
                  <span>Estimated Speaking Time:</span>
                  <span className="font-mono text-slate-200">~{Math.max(1, Math.round(slides.length * 1.5))} mins</span>
                </div>
              </div>
            </div>
          )}
        </aside>
      </div>

      {/* 🍏 KEYNOTE DUAL PRESENTER MODE (Full Experience) */}
      {isPresenterMode && (
        <div
          onMouseMove={(e) => {
            if (showLaserPointer) {
              setLaserPos({ x: e.clientX, y: e.clientY });
            }
          }}
          className="fixed inset-0 z-50 bg-black flex flex-col justify-between text-white select-none animate-fade-in"
        >
          {/* Laser Pointer Glow Effect */}
          {showLaserPointer && (
            <div
              className="fixed w-7 h-7 rounded-full bg-red-500/90 pointer-events-none -translate-x-1/2 -translate-y-1/2 shadow-[0_0_28px_8px_rgba(239,68,68,0.95)] z-50 transition-transform duration-75"
              style={{ left: `${laserPos.x}px`, top: `${laserPos.y}px` }}
            />
          )}

          {/* Top Keynote Presenter Display Bar */}
          <header className="flex items-center justify-between px-8 py-3 bg-slate-900/90 border-b border-slate-800 backdrop-blur-md">
            <div className="flex items-center gap-6">
              {/* Real World Digital Clock */}
              <div className="flex items-center gap-2">
                <Clock className="w-4 h-4 text-sky-400" />
                <span className="font-mono text-base font-semibold tracking-wide text-slate-200">
                  {currentTimeStr}
                </span>
              </div>

              <div className="h-5 w-px bg-slate-700" />

              {/* Presentation Stopwatch */}
              <div className="flex items-center gap-2 bg-slate-800/80 px-3 py-1 rounded-full border border-slate-700">
                <span className="text-xs text-slate-400 uppercase font-bold">Elapsed:</span>
                <span className="font-mono text-base font-bold text-emerald-400">
                  {formatTimer(presenterTimer)}
                </span>
                <button
                  onClick={() => setIsTimerRunning(!isTimerRunning)}
                  className="p-1 hover:text-white text-slate-400"
                  title={isTimerRunning ? 'Pause Stopwatch' : 'Resume Stopwatch'}
                >
                  {isTimerRunning ? <Pause className="w-3.5 h-3.5" /> : <Play className="w-3.5 h-3.5" />}
                </button>
                <button
                  onClick={() => setPresenterTimer(0)}
                  className="p-1 hover:text-white text-slate-400"
                  title="Reset Stopwatch"
                >
                  <RotateCcw className="w-3.5 h-3.5" />
                </button>
              </div>
            </div>

            {/* Slide Index Counter */}
            <div className="text-sm font-semibold text-slate-300">
              Slide <span className="text-blue-400 font-bold">{currentSlideIndex + 1}</span> of {slides.length}
            </div>

            {/* Display Switcher & Exit */}
            <div className="flex items-center gap-3">
              <button
                onClick={() => setPresenterDisplayType(prev => prev === 'dual' ? 'clean' : 'dual')}
                className="text-xs bg-slate-800 hover:bg-slate-700 px-3 py-1.5 rounded-lg border border-slate-700 text-slate-200"
              >
                {presenterDisplayType === 'dual' ? 'Clean Fullscreen View' : 'Dual Presenter Display'}
              </button>

              <button
                onClick={() => setIsPresenterMode(false)}
                className="text-xs bg-red-600 hover:bg-red-500 text-white font-semibold px-4 py-1.5 rounded-lg shadow transition-colors"
              >
                End Show (Esc)
              </button>
            </div>
          </header>

          {/* Main Presenter Stage: Dual Viewport or Full Clean */}
          {presenterDisplayType === 'dual' ? (
            /* DUAL PRESENTER DISPLAY: Current Slide (Left) + Next Slide Preview & Notes (Right) */
            <div className="flex-1 flex gap-6 p-8 overflow-hidden items-center justify-center">
              {/* Left 65%: Current Slide Stage */}
              <div className="flex-1 flex flex-col items-center justify-center relative">
                <div
                  onMouseDown={handlePresenterCanvasMouseDown}
                  onMouseMove={handlePresenterCanvasMouseMove}
                  onMouseUp={handlePresenterCanvasMouseUp}
                  className={`w-[840px] h-[472px] rounded-2xl relative overflow-hidden shadow-2xl border border-white/10 ${
                    isBlackout ? 'bg-black' : ''
                  }`}
                  style={{
                    background: isBlackout ? '#000000' : (
                      currentSlide.background === 'transparent'
                        ? 'repeating-conic-gradient(#334155 0% 25%, #1e293b 0% 50%) 50% / 24px 24px'
                        : currentSlide.background
                    )
                  }}
                >
                  {!isBlackout && (
                    <>
                      {(currentSlide.elements || []).map(el => {
                        if (el.type === 'text') {
                          return (
                            <div
                              key={el.id}
                              className="absolute"
                              style={{
                                left: `${el.x * 0.875}px`,
                                top: `${el.y * 0.875}px`,
                                width: `${el.width * 0.875}px`,
                                color: el.color || '#ffffff',
                                fontSize: `${(el.fontSize || 24) * 0.875}px`,
                                fontWeight: el.fontWeight || 'normal',
                                textAlign: el.align || 'left',
                                lineHeight: el.lineHeight || 1.3
                              }}
                            >
                              {el.content}
                            </div>
                          );
                        }
                        if (el.type === 'shape') {
                          return (
                            <div
                              key={el.id}
                              className={`absolute flex items-center justify-center font-semibold ${
                                el.shape === 'circle' ? 'rounded-full' : el.shape === 'pill' ? 'rounded-full' : 'rounded-xl'
                              }`}
                              style={{
                                left: `${el.x * 0.875}px`,
                                top: `${el.y * 0.875}px`,
                                width: `${el.width * 0.875}px`,
                                height: `${(el.height || 60) * 0.875}px`,
                                backgroundColor: el.bg,
                                color: el.color || '#ffffff',
                                fontSize: '13px'
                              }}
                            >
                              {el.content}
                            </div>
                          );
                        }
                        if (el.type === 'card') {
                          return (
                            <div
                              key={el.id}
                              className="absolute p-4 rounded-xl border border-white/10 shadow-xl"
                              style={{
                                left: `${el.x * 0.875}px`,
                                top: `${el.y * 0.875}px`,
                                width: `${el.width * 0.875}px`,
                                height: `${(el.height || 180) * 0.875}px`,
                                backgroundColor: el.bg
                              }}
                            >
                              <div className="font-bold text-white text-base mb-1">{el.title}</div>
                              <div className="text-slate-300 text-xs leading-relaxed">{el.content}</div>
                            </div>
                          );
                        }
                        return null;
                      })}

                      {/* Live Annotation Drawing Canvas */}
                      <svg className="absolute inset-0 w-full h-full pointer-events-none">
                        {penStrokes.map((stroke, strokeIdx) => (
                          <path
                            key={strokeIdx}
                            d={stroke.points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${p.x} ${p.y}`).join(' ')}
                            stroke={stroke.color}
                            strokeWidth="3"
                            fill="none"
                            strokeLinecap="round"
                            strokeLinejoin="round"
                          />
                        ))}
                      </svg>
                    </>
                  )}
                </div>
              </div>

              {/* Right 35%: Next Slide Preview + Speaker Notes */}
              <div className="w-[380px] h-[472px] flex flex-col gap-4">
                {/* Next Slide Preview Box */}
                <div className="flex-1 bg-slate-900/90 rounded-2xl border border-slate-800 p-4 flex flex-col">
                  <div className="flex items-center justify-between mb-2">
                    <span className="text-[11px] font-bold text-blue-400 uppercase tracking-wider">
                      Next Slide Preview
                    </span>
                    <span className="text-[11px] text-slate-400">
                      {currentSlideIndex < slides.length - 1 ? `Slide ${currentSlideIndex + 2}` : 'End of Deck'}
                    </span>
                  </div>

                  <div
                    className="flex-1 rounded-xl relative overflow-hidden border border-white/10 p-3 shadow-inner flex flex-col justify-center"
                    style={{
                      background: slides[currentSlideIndex + 1]?.background || '#090d16'
                    }}
                  >
                    {currentSlideIndex < slides.length - 1 ? (
                      <div className="text-sm font-semibold text-white/90">
                        {slides[currentSlideIndex + 1]?.elements?.[0]?.content || 'Next Slide'}
                      </div>
                    ) : (
                      <div className="text-center text-slate-400 text-xs font-semibold">
                        🏁 End of Presentation
                      </div>
                    )}
                  </div>
                </div>

                {/* Presenter Speaker Notes Box */}
                <div className="flex-1 bg-slate-900/90 rounded-2xl border border-slate-800 p-4 flex flex-col">
                  <div className="flex items-center justify-between mb-2">
                    <span className="text-[11px] font-bold text-slate-300 uppercase tracking-wider">
                      Speaker Talking Points
                    </span>
                    <div className="flex items-center gap-1">
                      <button
                        onClick={() => setSpeakerNotesFontSize(prev => Math.max(12, prev - 2))}
                        className="p-1 hover:bg-slate-800 rounded text-xs text-slate-400 hover:text-white"
                        title="Smaller Text"
                      >
                        A-
                      </button>
                      <button
                        onClick={() => setSpeakerNotesFontSize(prev => Math.min(26, prev + 2))}
                        className="p-1 hover:bg-slate-800 rounded text-xs text-slate-400 hover:text-white"
                        title="Larger Text"
                      >
                        A+
                      </button>
                    </div>
                  </div>

                  <div
                    className="flex-1 overflow-y-auto text-slate-200 leading-relaxed font-sans pr-1"
                    style={{ fontSize: `${speakerNotesFontSize}px` }}
                  >
                    {currentSlide.notes || (
                      <span className="text-slate-400 italic">No notes written for this slide.</span>
                    )}
                  </div>
                </div>
              </div>
            </div>
          ) : (
            /* CLEAN FULLSCREEN MODE */
            <div className="flex-1 flex items-center justify-center relative">
              <div
                className={`w-[1280px] h-[720px] rounded-2xl relative overflow-hidden shadow-2xl border border-white/10 ${
                  isBlackout ? 'bg-black' : ''
                }`}
                style={{
                  background: isBlackout ? '#000000' : (
                    currentSlide.background === 'transparent'
                      ? 'repeating-conic-gradient(#334155 0% 25%, #1e293b 0% 50%) 50% / 24px 24px'
                      : currentSlide.background
                  )
                }}
              >
                {!isBlackout && (
                  (currentSlide.elements || []).map(el => {
                    if (el.type === 'text') {
                      return (
                        <div
                          key={el.id}
                          className="absolute"
                          style={{
                            left: `${el.x * 1.33}px`,
                            top: `${el.y * 1.33}px`,
                            width: `${el.width * 1.33}px`,
                            color: el.color || '#ffffff',
                            fontSize: `${(el.fontSize || 24) * 1.33}px`,
                            fontWeight: el.fontWeight || 'normal',
                            textAlign: el.align || 'left',
                            lineHeight: el.lineHeight || 1.3
                          }}
                        >
                          {el.content}
                        </div>
                      );
                    }
                    if (el.type === 'shape') {
                      return (
                        <div
                          key={el.id}
                          className={`absolute flex items-center justify-center font-semibold ${
                            el.shape === 'circle' ? 'rounded-full' : el.shape === 'pill' ? 'rounded-full' : 'rounded-xl'
                          }`}
                          style={{
                            left: `${el.x * 1.33}px`,
                            top: `${el.y * 1.33}px`,
                            width: `${el.width * 1.33}px`,
                            height: `${(el.height || 60) * 1.33}px`,
                            backgroundColor: el.bg,
                            color: el.color || '#ffffff',
                            fontSize: '16px'
                          }}
                        >
                          {el.content}
                        </div>
                      );
                    }
                    if (el.type === 'card') {
                      return (
                        <div
                          key={el.id}
                          className="absolute p-6 rounded-2xl border border-white/10 shadow-2xl"
                          style={{
                            left: `${el.x * 1.33}px`,
                            top: `${el.y * 1.33}px`,
                            width: `${el.width * 1.33}px`,
                            height: `${(el.height || 180) * 1.33}px`,
                            backgroundColor: el.bg
                          }}
                        >
                          <div className="font-bold text-white text-xl mb-2">{el.title}</div>
                          <div className="text-slate-300 text-sm leading-relaxed">{el.content}</div>
                        </div>
                      );
                    }
                    return null;
                  })
                )}
              </div>
            </div>
          )}

          {/* Bottom Presenter Toolbelt HUD */}
          <footer className="flex items-center justify-between px-8 py-4 bg-slate-900/90 border-t border-slate-800 backdrop-blur-md">
            {/* Slide Navigation Buttons */}
            <div className="flex items-center gap-2">
              <button
                onClick={() => setCurrentSlideIndex(prev => Math.max(0, prev - 1))}
                disabled={currentSlideIndex === 0}
                className="p-2 bg-slate-800 hover:bg-slate-700 rounded-lg disabled:opacity-30 text-slate-200"
                title="Previous Slide (Left Arrow)"
              >
                <ChevronLeft className="w-5 h-5" />
              </button>

              <button
                onClick={() => setCurrentSlideIndex(prev => Math.min(slides.length - 1, prev + 1))}
                disabled={currentSlideIndex === slides.length - 1}
                className="p-2 bg-slate-800 hover:bg-slate-700 rounded-lg disabled:opacity-30 text-slate-200"
                title="Next Slide (Right Arrow or Space)"
              >
                <ChevronRight className="w-5 h-5" />
              </button>

              <div className="h-5 w-px bg-slate-700 mx-2" />

              {/* Laser Pointer Toggle */}
              <button
                onClick={() => setShowLaserPointer(!showLaserPointer)}
                className={`px-3 py-1.5 rounded-lg text-xs font-semibold flex items-center gap-2 transition-all ${
                  showLaserPointer
                    ? 'bg-red-600 text-white shadow-lg shadow-red-600/40'
                    : 'bg-slate-800 hover:bg-slate-700 text-slate-300'
                }`}
                title="Toggle Glowing Red Laser Pointer (L)"
              >
                <span className="w-2.5 h-2.5 rounded-full bg-red-400 animate-ping" />
                Laser (L)
              </button>

              {/* Annotation Pen */}
              <button
                onClick={() => setIsDrawingPen(!isDrawingPen)}
                className={`px-3 py-1.5 rounded-lg text-xs font-semibold flex items-center gap-2 transition-all ${
                  isDrawingPen
                    ? 'bg-blue-600 text-white shadow-lg shadow-blue-600/40'
                    : 'bg-slate-800 hover:bg-slate-700 text-slate-300'
                }`}
                title="Draw on slide in real time"
              >
                <PenTool className="w-3.5 h-3.5" /> Pen
              </button>

              {isDrawingPen && (
                <button
                  onClick={() => setPenStrokes([])}
                  className="px-2 py-1.5 rounded-lg text-xs bg-slate-800 hover:bg-slate-700 text-slate-400 hover:text-white"
                  title="Clear drawing strokes"
                >
                  <Eraser className="w-3.5 h-3.5" />
                </button>
              )}

              {/* Blackout Screen Toggle */}
              <button
                onClick={() => setIsBlackout(!isBlackout)}
                className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition-all ${
                  isBlackout ? 'bg-amber-600 text-white' : 'bg-slate-800 hover:bg-slate-700 text-slate-300'
                }`}
                title="Blackout screen to focus audience (B)"
              >
                Black Screen (B)
              </button>
            </div>

            {/* Slide Strip Mini Picker */}
            <div className="flex items-center gap-1.5 overflow-x-auto max-w-[500px] py-1 px-2">
              {slides.map((s, idx) => (
                <button
                  key={s.id}
                  onClick={() => setCurrentSlideIndex(idx)}
                  className={`px-2.5 py-1 rounded text-xs font-mono transition-all ${
                    currentSlideIndex === idx
                      ? 'bg-blue-600 text-white font-bold ring-2 ring-blue-400'
                      : 'bg-slate-800 hover:bg-slate-700 text-slate-400'
                  }`}
                >
                  {idx + 1}
                </button>
              ))}
            </div>
          </footer>
        </div>
      )}

      {/* 🚀 COMPREHENSIVE EXPORT MODAL (ALL FILE FORMATS) */}
      {showExportModal && (
        <div className="fixed inset-0 z-50 bg-black/80 backdrop-blur-md flex items-center justify-center p-4 animate-fade-in">
          <div className="bg-slate-900 border border-slate-700 rounded-2xl w-full max-w-3xl shadow-2xl overflow-hidden flex flex-col max-h-[90vh]">
            {/* Modal Header */}
            <div className="px-6 py-4 bg-slate-800/80 border-b border-slate-700 flex items-center justify-between">
              <div className="flex items-center gap-3">
                <div className="w-9 h-9 rounded-xl bg-blue-600 flex items-center justify-center text-white shadow-md shadow-blue-500/20">
                  <Download className="w-5 h-5" />
                </div>
                <div>
                  <h3 className="font-bold text-base text-slate-100">Export Presentation Deck</h3>
                  <p className="text-xs text-slate-400">Choose from 14 industry, interchange, document, and image formats</p>
                </div>
              </div>
              <button
                onClick={() => setShowExportModal(false)}
                className="text-slate-400 hover:text-white p-1 rounded-lg hover:bg-slate-700"
              >
                ✕
              </button>
            </div>

            {/* Modal Formats Grid */}
            <div className="p-6 overflow-y-auto space-y-6">
              {/* Category 1: Interactive & Presentations */}
              <div>
                <span className="text-xs font-bold text-blue-400 uppercase tracking-wider block mb-3">
                  Interactive & Presentation Formats
                </span>
                <div className="grid grid-cols-2 gap-3">
                  <button
                    onClick={() => {
                      exportInteractiveHTML(deckTitle, slides, aspectRatio);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-blue-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">🌐</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-blue-400">
                        Interactive HTML (.html)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Self-contained offline deck with built-in Keynote transitions, keyboard navigation, and speaker notes. Runs anywhere.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportKeynoteJSON(deckTitle, slides, aspectRatio);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-blue-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">🍏</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-blue-400">
                        Apple Keynote (.keynote.json)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Keynote interchange structure with layer hierarchy, master themes, typography, and transition metadata.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportPowerPointJSON(deckTitle, slides, aspectRatio);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-blue-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">📊</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-blue-400">
                        PowerPoint Deck (.pptx.json)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Office OpenXML presentation format containing slide shapes, text runs, dimensions, and notes masters.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportPrintablePDF(deckTitle, slides);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-blue-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">🖨️</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-blue-400">
                        Printable Handouts & PDF (.pdf)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Optimized multi-page print document with full slide layouts, speaker notes lines, and clean page breaks.
                    </p>
                  </button>
                </div>
              </div>

              {/* Category 2: High-Resolution Images & Vector */}
              <div>
                <div className="flex items-center justify-between mb-2">
                  <span className="text-xs font-bold text-emerald-400 uppercase tracking-wider">
                    Visual Media & Vector Artwork
                  </span>
                </div>

                {/* Transparent Background Toggle Banner */}
                <div className="flex items-center justify-between p-3.5 rounded-xl bg-slate-800/80 border border-slate-700/80 mb-3.5">
                  <div className="flex items-center gap-3">
                    <div className="w-8 h-8 rounded-lg bg-emerald-500/20 border border-emerald-500/30 flex items-center justify-center text-emerald-400 font-bold text-sm">
                      α
                    </div>
                    <div>
                      <div className="flex items-center gap-2">
                        <span className="font-semibold text-sm text-slate-100">Transparent Background (Alpha Channel)</span>
                        <span className="text-[10px] uppercase font-bold px-1.5 py-0.5 rounded bg-emerald-500/20 text-emerald-300">
                          PNG • WebP • SVG
                        </span>
                      </div>
                      <p className="text-xs text-slate-400">
                        Omits background fills so your slide exports with transparent pixels. Ideal for lower-thirds, video overlays & graphic assets.
                      </p>
                    </div>
                  </div>
                  <button
                    type="button"
                    onClick={() => setExportTransparent(!exportTransparent)}
                    className={`relative inline-flex h-6 w-11 items-center rounded-full transition-colors focus:outline-none ${
                      exportTransparent ? 'bg-emerald-600' : 'bg-slate-700'
                    }`}
                  >
                    <span
                      className={`inline-block h-4 w-4 transform rounded-full bg-white transition-transform ${
                        exportTransparent ? 'translate-x-6' : 'translate-x-1'
                      }`}
                    />
                  </button>
                </div>

                <div className="grid grid-cols-2 gap-3">
                  <button
                    onClick={() => {
                      exportSlideCanvasImage(deckTitle, currentSlide, 'png', currentSlideIndex, exportTransparent);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-emerald-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">🖼️</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-emerald-400">
                        {exportTransparent ? 'Transparent PNG (.png)' : 'High-Res PNG (.png)'}
                      </span>
                      {exportTransparent && (
                        <span className="text-[10px] bg-emerald-500/20 text-emerald-300 font-bold px-1.5 py-0.5 rounded">
                          Alpha
                        </span>
                      )}
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      {exportTransparent
                        ? '1920×1080 raster PNG with 100% transparent background for overlays and video compositing.'
                        : 'Crisp 1920×1080 raster image of the active slide with all gradients, shapes, and typography.'}
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportSlideCanvasImage(deckTitle, currentSlide, 'png', currentSlideIndex, true);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-emerald-500/40 bg-emerald-950/20 hover:bg-emerald-950/40 hover:border-emerald-400 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">✨</span>
                      <span className="font-semibold text-sm text-emerald-300 group-hover:text-emerald-200">
                        Instant Transparent PNG (.png)
                      </span>
                      <span className="text-[10px] bg-emerald-500/30 text-emerald-200 font-bold px-1.5 py-0.5 rounded">
                        1-Click
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Instant 1-click download with transparent alpha background regardless of deck theme.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportSlideCanvasImage(deckTitle, currentSlide, 'jpg', currentSlideIndex, false);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-emerald-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">📷</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-emerald-400">
                        Compressed JPEG (.jpg)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      High-quality 95% compressed JPEG image suitable for web sharing, emails, and social thumbnails.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportSlideCanvasImage(deckTitle, currentSlide, 'webp', currentSlideIndex, exportTransparent);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-emerald-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">🌐</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-emerald-400">
                        {exportTransparent ? 'Transparent WebP (.webp)' : 'Modern WebP (.webp)'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Next-generation modern image format with alpha-channel transparency and lightweight compression.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportSlideSVG(deckTitle, currentSlide, currentSlideIndex, exportTransparent);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-emerald-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">📐</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-emerald-400">
                        {exportTransparent ? 'Transparent Vector SVG (.svg)' : 'Scalable Vector Graphics (.svg)'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Pristine vector artboard {exportTransparent ? 'without background rect ' : ''}editable in Illustrator, Figma, or Sketch.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportSlideSVG(deckTitle, currentSlide, currentSlideIndex, true);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-emerald-500/40 bg-emerald-950/20 hover:bg-emerald-950/40 hover:border-emerald-400 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">⚡</span>
                      <span className="font-semibold text-sm text-emerald-300 group-hover:text-emerald-200">
                        Instant Transparent SVG (.svg)
                      </span>
                      <span className="text-[10px] bg-emerald-500/30 text-emerald-200 font-bold px-1.5 py-0.5 rounded">
                        Vector
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Instant transparent vector elements export for Illustrator, Figma, or web SVG icons.
                    </p>
                  </button>
                </div>
              </div>

              {/* Category 3: Academic, Code & Documents */}
              <div>
                <span className="text-xs font-bold text-purple-400 uppercase tracking-wider block mb-3">
                  Documents, Code & Academic Formats
                </span>
                <div className="grid grid-cols-2 gap-3">
                  <button
                    onClick={() => {
                      exportMarpMarkdown(deckTitle, slides);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-purple-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">📝</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-purple-400">
                        Marp Markdown (.md)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Standardized Marp slide deck format with frontmatter, slide delimiters, and formatted speaker notes.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportLaTeXBeamer(deckTitle, slides);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-purple-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">🔬</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-purple-400">
                        LaTeX Beamer (.tex)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Academic presentation source code using Beamer frames, Madrid themes, blocks, and note environments.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportRTFHandout(deckTitle, slides);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-purple-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">📑</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-purple-400">
                        Rich Text Document (.rtf)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Rich text format handout readable in Word, Apple Pages, TextEdit, and LibreOffice.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportPlainTextOutline(deckTitle, slides);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-purple-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">📄</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-purple-400">
                        Plain Text Transcript (.txt)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Clean hierarchical outline of headlines, bullet points, and speaker notes.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportSlideCSV(deckTitle, slides);
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-purple-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">📊</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-purple-400">
                        CSV Metadata & Word Counts (.csv)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Tabular spreadsheet index of slide numbers, titles, word counts, and speaker notes.
                    </p>
                  </button>

                  <button
                    onClick={() => {
                      exportNativeLSlide(deckTitle, slides, { presenterName, aspectRatio });
                      setShowExportModal(false);
                    }}
                    className="p-3.5 rounded-xl border border-slate-800 bg-slate-800/50 hover:bg-slate-800 hover:border-purple-500 text-left transition-all group"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-lg">💾</span>
                      <span className="font-semibold text-sm text-slate-100 group-hover:text-purple-400">
                        Native Project Deck (.lslide)
                      </span>
                    </div>
                    <p className="text-xs text-slate-400 leading-relaxed">
                      Complete native OmniSuite JSON project file for backup, restoration, and seamless re-editing.
                    </p>
                  </button>
                </div>
              </div>
            </div>

            {/* Modal Footer */}
            <div className="px-6 py-3 bg-slate-800/80 border-t border-slate-700 flex justify-end">
              <button
                onClick={() => setShowExportModal(false)}
                className="px-4 py-2 bg-slate-700 hover:bg-slate-600 text-slate-200 text-xs font-semibold rounded-lg transition-colors"
              >
                Close
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
