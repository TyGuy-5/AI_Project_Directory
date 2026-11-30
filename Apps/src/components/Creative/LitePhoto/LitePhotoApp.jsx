import React, { useState, useRef, useEffect, useCallback } from 'react';
import {
  Image as ImageIcon, Brush, Eraser, Move, Eye, EyeOff,
  Layers, Plus, Trash2, Download, Upload, Sliders, Palette,
  Pipette, Square, Circle, Type, ZoomIn, ZoomOut, Save,
  RotateCw, Undo, Redo, Sparkles, Scissors, Lock, Unlock,
  Maximize2, ArrowLeftRight, History, Activity, SlidersHorizontal
} from 'lucide-react';

const RESOLUTION_PRESETS = [
  { name: 'Standard Artwork', width: 800, height: 550 },
  { name: 'HD 1080p (16:9)', width: 1920, height: 1080 },
  { name: 'Square (1:1)', width: 1080, height: 1080 },
  { name: 'Social Banner', width: 1200, height: 630 }
];

export default function LitePhotoApp({ activeProject, onSaveProject }) {
  const [photoTitle, setPhotoTitle] = useState(activeProject?.title || 'Creative Masterpiece 1');
  const [canvasWidth, setCanvasWidth] = useState(800);
  const [canvasHeight, setCanvasHeight] = useState(550);
  const [zoom, setZoom] = useState(100);

  // Tools: 'move', 'brush', 'eraser', 'bucket', 'eyedropper', 'rect', 'circle', 'text'
  const [activeTool, setActiveTool] = useState('brush');
  const [fgColor, setFgColor] = useState('#2563eb');
  const [bgColor, setBgColor] = useState('#ffffff');
  const [brushSize, setBrushSize] = useState(16);
  const [brushOpacity, setBrushOpacity] = useState(100);
  const [brushHardness, setBrushHardness] = useState(80); // 0 = soft, 100 = hard

  // Layer Architecture with preview data
  const [layers, setLayers] = useState([
    { id: 'layer-bg', name: 'Background', visible: true, opacity: 100, blendMode: 'normal', locked: true },
    { id: 'layer-1', name: 'Artwork Layer 1', visible: true, opacity: 100, blendMode: 'normal', locked: false }
  ]);
  const [activeLayerId, setActiveLayerId] = useState('layer-1');

  // History & Undo Stack
  const [history, setHistory] = useState([
    { id: 'hist-init', name: 'New Document', timestamp: Date.now() }
  ]);
  const [historyIndex, setHistoryIndex] = useState(0);
  const undoStackRef = useRef([]);

  // Filter adjustments
  const [showFiltersModal, setShowFiltersModal] = useState(false);
  const [activeTab, setActiveTab] = useState('layers'); // 'layers' | 'history' | 'adjustments'
  const [brightness, setBrightness] = useState(100);
  const [contrast, setContrast] = useState(100);
  const [saturate, setSaturate] = useState(100);
  const [blur, setBlur] = useState(0);
  const [invert, setInvert] = useState(0);
  const [grayscale, setGrayscale] = useState(0);
  const [sepia, setSepia] = useState(0);

  const [savedNotification, setSavedNotification] = useState(false);

  // References
  const layerCanvasesRef = useRef({});
  const compositeCanvasRef = useRef(null);
  const isDrawingRef = useRef(false);
  const lastCoordRef = useRef({ x: 0, y: 0 });
  const fileInputRef = useRef(null);

  // Initialize background layer with white
  useEffect(() => {
    const bgCanvas = layerCanvasesRef.current['layer-bg'];
    if (bgCanvas) {
      const ctx = bgCanvas.getContext('2d');
      ctx.fillStyle = bgColor;
      ctx.fillRect(0, 0, canvasWidth, canvasHeight);
      updateComposite();
    }
  }, [canvasWidth, canvasHeight]);

  // Redraw composite canvas
  const updateComposite = useCallback(() => {
    const composite = compositeCanvasRef.current;
    if (!composite) return;
    const ctx = composite.getContext('2d');
    ctx.clearRect(0, 0, canvasWidth, canvasHeight);

    ctx.filter = `brightness(${brightness}%) contrast(${contrast}%) saturate(${saturate}%) blur(${blur}px) invert(${invert}%) grayscale(${grayscale}%) sepia(${sepia}%)`;

    // Draw from bottom to top
    const reversed = [...layers].reverse();
    reversed.forEach(layer => {
      if (!layer.visible) return;
      const layerCanvas = layerCanvasesRef.current[layer.id];
      if (layerCanvas) {
        ctx.globalAlpha = layer.opacity / 100;
        ctx.globalCompositeOperation = layer.blendMode || 'source-over';
        ctx.drawImage(layerCanvas, 0, 0);
      }
    });

    ctx.globalAlpha = 1;
    ctx.filter = 'none';
    ctx.globalCompositeOperation = 'source-over';
  }, [layers, brightness, contrast, saturate, blur, invert, grayscale, sepia, canvasWidth, canvasHeight]);

  useEffect(() => {
    updateComposite();
  }, [updateComposite]);

  const saveHistoryStep = (actionName) => {
    const activeCanvas = layerCanvasesRef.current[activeLayerId];
    if (!activeCanvas) return;
    const ctx = activeCanvas.getContext('2d');
    const imgData = ctx.getImageData(0, 0, canvasWidth, canvasHeight);

    undoStackRef.current.push({
      actionName,
      layerId: activeLayerId,
      imgData
    });

    setHistory(prev => [
      ...prev.slice(0, historyIndex + 1),
      { id: `hist-${Date.now()}`, name: actionName, timestamp: Date.now() }
    ]);
    setHistoryIndex(prev => prev + 1);
  };

  const handleUndo = () => {
    if (undoStackRef.current.length === 0) return;
    const last = undoStackRef.current.pop();
    const targetCanvas = layerCanvasesRef.current[last.layerId];
    if (targetCanvas) {
      const ctx = targetCanvas.getContext('2d');
      ctx.putImageData(last.imgData, 0, 0);
      updateComposite();
      setHistoryIndex(prev => Math.max(0, prev - 1));
    }
  };

  const swapColors = () => {
    const temp = fgColor;
    setFgColor(bgColor);
    setBgColor(temp);
  };

  const resetColors = () => {
    setFgColor('#000000');
    setBgColor('#ffffff');
  };

  const getCanvasCoordinates = (e) => {
    const canvas = compositeCanvasRef.current;
    if (!canvas) return { x: 0, y: 0 };
    const rect = canvas.getBoundingClientRect();
    const scaleX = canvasWidth / rect.width;
    const scaleY = canvasHeight / rect.height;
    return {
      x: (e.clientX - rect.left) * scaleX,
      y: (e.clientY - rect.top) * scaleY
    };
  };

  const handleMouseDown = (e) => {
    const activeCanvas = layerCanvasesRef.current[activeLayerId];
    if (!activeCanvas) return;
    const activeLayer = layers.find(l => l.id === activeLayerId);
    if (activeLayer?.locked) return;

    const ctx = activeCanvas.getContext('2d');
    const { x, y } = getCanvasCoordinates(e);

    if (activeTool === 'eyedropper') {
      const compositeCtx = compositeCanvasRef.current?.getContext('2d');
      if (compositeCtx) {
        const pixel = compositeCtx.getImageData(x, y, 1, 1).data;
        const hex = `#${((1 << 24) + (pixel[0] << 16) + (pixel[1] << 8) + pixel[2]).toString(16).slice(1)}`;
        setFgColor(hex);
        setActiveTool('brush');
      }
      return;
    }

    if (activeTool === 'bucket') {
      saveHistoryStep('Paint Bucket Fill');
      ctx.fillStyle = fgColor;
      ctx.fillRect(0, 0, canvasWidth, canvasHeight);
      updateComposite();
      return;
    }

    if (activeTool === 'rect') {
      saveHistoryStep('Draw Rectangle');
      ctx.fillStyle = fgColor;
      ctx.fillRect(x - 50, y - 50, 100, 100);
      updateComposite();
      return;
    }

    if (activeTool === 'circle') {
      saveHistoryStep('Draw Circle');
      ctx.fillStyle = fgColor;
      ctx.beginPath();
      ctx.arc(x, y, 50, 0, Math.PI * 2);
      ctx.fill();
      updateComposite();
      return;
    }

    if (activeTool === 'text') {
      const text = prompt('Enter text for new layer element:', 'Creative Studio');
      if (text) {
        saveHistoryStep(`Text: "${text.slice(0, 15)}"`);
        ctx.fillStyle = fgColor;
        ctx.font = `bold ${brushSize * 2}px Inter, sans-serif`;
        ctx.fillText(text, x, y);
        updateComposite();
      }
      return;
    }

    // Brush or Eraser setup
    isDrawingRef.current = true;
    lastCoordRef.current = { x, y };

    ctx.beginPath();
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.lineWidth = brushSize;

    if (activeTool === 'eraser') {
      ctx.globalCompositeOperation = 'destination-out';
      ctx.strokeStyle = 'rgba(0,0,0,1)';
    } else {
      ctx.globalCompositeOperation = 'source-over';
      ctx.strokeStyle = fgColor;
      ctx.globalAlpha = brushOpacity / 100;
      // Soft brush simulation
      if (brushHardness < 100) {
        ctx.shadowBlur = (100 - brushHardness) * 0.2;
        ctx.shadowColor = fgColor;
      } else {
        ctx.shadowBlur = 0;
      }
    }

    ctx.moveTo(x, y);
    ctx.lineTo(x, y);
    ctx.stroke();
    updateComposite();
  };

  const handleMouseMove = (e) => {
    if (!isDrawingRef.current) return;
    const activeCanvas = layerCanvasesRef.current[activeLayerId];
    if (!activeCanvas) return;
    const ctx = activeCanvas.getContext('2d');
    const { x, y } = getCanvasCoordinates(e);

    ctx.beginPath();
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.lineWidth = brushSize;

    if (activeTool === 'eraser') {
      ctx.globalCompositeOperation = 'destination-out';
    } else {
      ctx.globalCompositeOperation = 'source-over';
      ctx.strokeStyle = fgColor;
      ctx.globalAlpha = brushOpacity / 100;
    }

    ctx.moveTo(lastCoordRef.current.x, lastCoordRef.current.y);
    ctx.lineTo(x, y);
    ctx.stroke();

    lastCoordRef.current = { x, y };
    updateComposite();
  };

  const handleMouseUp = () => {
    if (isDrawingRef.current) {
      isDrawingRef.current = false;
      saveHistoryStep(activeTool === 'eraser' ? 'Eraser Stroke' : 'Brush Stroke');
    }
  };

  const addLayer = () => {
    const newId = `layer-${Date.now()}`;
    const newLayer = {
      id: newId,
      name: `Layer ${layers.length}`,
      visible: true,
      opacity: 100,
      blendMode: 'normal',
      locked: false
    };
    setLayers([newLayer, ...layers]);
    setActiveLayerId(newId);
    saveHistoryStep('New Layer');
  };

  const duplicateLayer = (id) => {
    const srcLayer = layers.find(l => l.id === id);
    if (!srcLayer) return;
    const newId = `layer-${Date.now()}`;
    const clone = {
      ...srcLayer,
      id: newId,
      name: `${srcLayer.name} Copy`,
      locked: false
    };
    setLayers([clone, ...layers]);
    setActiveLayerId(newId);

    setTimeout(() => {
      const srcCanvas = layerCanvasesRef.current[id];
      const destCanvas = layerCanvasesRef.current[newId];
      if (srcCanvas && destCanvas) {
        const destCtx = destCanvas.getContext('2d');
        destCtx.drawImage(srcCanvas, 0, 0);
        updateComposite();
      }
    }, 50);
    saveHistoryStep('Duplicate Layer');
  };

  const deleteLayer = (id) => {
    if (layers.length <= 1) return;
    const nextLayers = layers.filter(l => l.id !== id);
    setLayers(nextLayers);
    if (activeLayerId === id) {
      setActiveLayerId(nextLayers[0].id);
    }
    saveHistoryStep('Delete Layer');
  };

  const handleImageUpload = (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = (event) => {
      const img = new window.Image();
      img.onload = () => {
        const activeCanvas = layerCanvasesRef.current[activeLayerId];
        if (activeCanvas) {
          const ctx = activeCanvas.getContext('2d');
          ctx.drawImage(img, 0, 0, canvasWidth, canvasHeight);
          updateComposite();
          saveHistoryStep('Import Image');
        }
      };
      img.src = event.target?.result;
    };
    reader.readAsDataURL(file);
  };

  const handleExportPNG = () => {
    const composite = compositeCanvasRef.current;
    if (!composite) return;
    const url = composite.toDataURL('image/png');
    const a = document.createElement('a');
    a.href = url;
    a.download = `${photoTitle.toLowerCase().replace(/\s+/g, '-')}.png`;
    a.click();
  };

  const handleSave = () => {
    const project = {
      id: activeProject?.id || `photo-${Date.now()}`,
      title: photoTitle,
      appId: 'photoshop',
      data: {
        width: canvasWidth,
        height: canvasHeight,
        layers: layers.map(l => ({ id: l.id, name: l.name, visible: l.visible, opacity: l.opacity }))
      }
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
          <div className="w-8 h-8 rounded-lg bg-sky-600 flex items-center justify-center text-white shadow-sm font-bold text-xs">
            Ps
          </div>
          <div>
            <input
              type="text"
              value={photoTitle}
              onChange={(e) => setPhotoTitle(e.target.value)}
              className="font-semibold text-xs text-white bg-transparent hover:bg-[#333333] px-2 py-0.5 rounded outline-none border border-transparent focus:border-sky-500 transition-colors"
            />
            <div className="text-[10px] text-slate-400 px-2 flex items-center gap-2">
              <span>PhotoCraft Pro • Photoshop Architecture</span>
              <span>•</span>
              <span>{canvasWidth} &times; {canvasHeight}px</span>
            </div>
          </div>
        </div>

        <div className="flex items-center gap-2">
          {/* Preset Canvas Resolutions */}
          <select
            onChange={(e) => {
              const p = RESOLUTION_PRESETS.find(pr => pr.name === e.target.value);
              if (p) {
                setCanvasWidth(p.width);
                setCanvasHeight(p.height);
              }
            }}
            className="bg-[#2d2d2d] text-slate-300 border border-[#3e3e3e] rounded px-2 py-1 text-xs outline-none"
            defaultValue="Standard Artwork"
          >
            {RESOLUTION_PRESETS.map(p => (
              <option key={p.name} value={p.name}>{p.name} ({p.width}x{p.height})</option>
            ))}
          </select>

          {savedNotification && (
            <span className="text-xs text-emerald-400 font-medium px-2 py-0.5 bg-emerald-950/60 rounded border border-emerald-800">
              Saved!
            </span>
          )}

          <button
            onClick={handleUndo}
            title="Undo (Ctrl+Z)"
            className="p-1.5 rounded hover:bg-[#333333] text-slate-300"
          >
            <Undo className="w-4 h-4" />
          </button>

          <button
            onClick={handleSave}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-sky-600 hover:bg-sky-500 text-white rounded text-xs font-semibold shadow-sm transition-colors"
          >
            <Save className="w-3.5 h-3.5" /> Save Project
          </button>

          <button
            onClick={() => setShowFiltersModal(true)}
            className="flex items-center gap-1.5 px-2.5 py-1.5 bg-[#333333] hover:bg-[#3e3e3e] text-slate-200 rounded text-xs font-medium transition-colors"
          >
            <Sliders className="w-3.5 h-3.5 text-sky-400" /> Image Adjustments
          </button>

          <label className="flex items-center gap-1.5 px-2.5 py-1.5 bg-[#333333] hover:bg-[#3e3e3e] text-slate-200 rounded text-xs cursor-pointer transition-colors">
            <Upload className="w-3.5 h-3.5" /> Place Image
            <input
              type="file"
              accept="image/*"
              ref={fileInputRef}
              onChange={handleImageUpload}
              className="hidden"
            />
          </label>

          <button
            onClick={handleExportPNG}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-emerald-600 hover:bg-emerald-500 text-white rounded text-xs font-semibold shadow-sm transition-colors"
          >
            <Download className="w-3.5 h-3.5" /> Quick Export PNG
          </button>
        </div>
      </div>

      {/* Tool Context Options Bar (Top) */}
      <div className="flex items-center gap-6 px-4 py-1.5 bg-[#2d2d2d] border-b border-[#383838] text-xs text-slate-300">
        <div className="flex items-center gap-2">
          <span className="text-slate-400 font-medium">Tool:</span>
          <span className="uppercase text-sky-400 font-mono text-[11px] font-bold">{activeTool}</span>
        </div>

        <div className="h-4 w-px bg-[#3e3e3e]" />

        {/* Brush Controls */}
        <div className="flex items-center gap-2">
          <span>Size:</span>
          <input
            type="range"
            min="1"
            max="120"
            value={brushSize}
            onChange={(e) => setBrushSize(Number(e.target.value))}
            className="w-20 accent-sky-500"
          />
          <span className="font-mono w-7 text-right">{brushSize}px</span>
        </div>

        <div className="flex items-center gap-2">
          <span>Opacity:</span>
          <input
            type="range"
            min="5"
            max="100"
            value={brushOpacity}
            onChange={(e) => setBrushOpacity(Number(e.target.value))}
            className="w-20 accent-sky-500"
          />
          <span className="font-mono w-7 text-right">{brushOpacity}%</span>
        </div>

        <div className="flex items-center gap-2">
          <span>Hardness:</span>
          <input
            type="range"
            min="0"
            max="100"
            value={brushHardness}
            onChange={(e) => setBrushHardness(Number(e.target.value))}
            className="w-20 accent-sky-500"
          />
          <span className="font-mono w-7 text-right">{brushHardness}%</span>
        </div>

        <div className="flex items-center gap-2 ml-auto">
          <span>Zoom:</span>
          <button onClick={() => setZoom(Math.max(25, zoom - 15))} className="p-1 hover:bg-[#3e3e3e] rounded">
            <ZoomOut className="w-3.5 h-3.5" />
          </button>
          <span className="font-mono w-10 text-center">{zoom}%</span>
          <button onClick={() => setZoom(Math.min(300, zoom + 15))} className="p-1 hover:bg-[#3e3e3e] rounded">
            <ZoomIn className="w-3.5 h-3.5" />
          </button>
        </div>
      </div>

      {/* Main Studio Viewport */}
      <div className="flex-1 flex overflow-hidden">
        {/* Left Photoshop-style Vertical Tool Palette */}
        <div className="w-12 bg-[#252526] border-r border-[#333333] flex flex-col items-center py-2.5 gap-1.5">
          <button
            onClick={() => setActiveTool('move')}
            title="Move Tool (V)"
            className={`p-2 rounded transition-colors ${activeTool === 'move' ? 'bg-sky-600 text-white' : 'hover:bg-[#333333] text-slate-400'}`}
          >
            <Move className="w-4 h-4" />
          </button>

          <button
            onClick={() => setActiveTool('brush')}
            title="Brush Tool (B)"
            className={`p-2 rounded transition-colors ${activeTool === 'brush' ? 'bg-sky-600 text-white' : 'hover:bg-[#333333] text-slate-400'}`}
          >
            <Brush className="w-4 h-4" />
          </button>

          <button
            onClick={() => setActiveTool('eraser')}
            title="Eraser Tool (E)"
            className={`p-2 rounded transition-colors ${activeTool === 'eraser' ? 'bg-sky-600 text-white' : 'hover:bg-[#333333] text-slate-400'}`}
          >
            <Eraser className="w-4 h-4" />
          </button>

          <button
            onClick={() => setActiveTool('bucket')}
            title="Paint Bucket / Fill (G)"
            className={`p-2 rounded transition-colors ${activeTool === 'bucket' ? 'bg-sky-600 text-white' : 'hover:bg-[#333333] text-slate-400'}`}
          >
            <Palette className="w-4 h-4" />
          </button>

          <button
            onClick={() => setActiveTool('eyedropper')}
            title="Eyedropper / Color Picker (I)"
            className={`p-2 rounded transition-colors ${activeTool === 'eyedropper' ? 'bg-sky-600 text-white' : 'hover:bg-[#333333] text-slate-400'}`}
          >
            <Pipette className="w-4 h-4" />
          </button>

          <button
            onClick={() => setActiveTool('rect')}
            title="Rectangle Tool (U)"
            className={`p-2 rounded transition-colors ${activeTool === 'rect' ? 'bg-sky-600 text-white' : 'hover:bg-[#333333] text-slate-400'}`}
          >
            <Square className="w-4 h-4" />
          </button>

          <button
            onClick={() => setActiveTool('circle')}
            title="Circle Tool (O)"
            className={`p-2 rounded transition-colors ${activeTool === 'circle' ? 'bg-sky-600 text-white' : 'hover:bg-[#333333] text-slate-400'}`}
          >
            <Circle className="w-4 h-4" />
          </button>

          <button
            onClick={() => setActiveTool('text')}
            title="Horizontal Type Tool (T)"
            className={`p-2 rounded transition-colors ${activeTool === 'text' ? 'bg-sky-600 text-white' : 'hover:bg-[#333333] text-slate-400'}`}
          >
            <Type className="w-4 h-4" />
          </button>

          <div className="h-px w-6 bg-[#383838] my-2" />

          {/* Dual Color Swatches (Foreground & Background) */}
          <div className="relative w-8 h-8 mb-2">
            {/* Background swatch */}
            <div
              className="w-5 h-5 absolute bottom-0 right-0 rounded-xs border border-white shadow-sm cursor-pointer"
              style={{ backgroundColor: bgColor }}
              title="Background Color"
            >
              <input
                type="color"
                value={bgColor}
                onChange={(e) => setBgColor(e.target.value)}
                className="opacity-0 absolute inset-0 cursor-pointer"
              />
            </div>
            {/* Foreground swatch */}
            <div
              className="w-5 h-5 absolute top-0 left-0 rounded-xs border border-white shadow-md z-10 cursor-pointer"
              style={{ backgroundColor: fgColor }}
              title="Foreground Color"
            >
              <input
                type="color"
                value={fgColor}
                onChange={(e) => setFgColor(e.target.value)}
                className="opacity-0 absolute inset-0 cursor-pointer"
              />
            </div>
          </div>

          {/* Swap & Reset buttons */}
          <button onClick={swapColors} title="Switch Colors (X)" className="p-0.5 text-slate-400 hover:text-white">
            <ArrowLeftRight className="w-3 h-3" />
          </button>
          <button onClick={resetColors} title="Default Black & White (D)" className="text-[9px] font-mono text-slate-400 hover:text-white">
            D
          </button>
        </div>

        {/* Center Canvas Viewport */}
        <div className="flex-1 flex flex-col bg-[#141414] overflow-auto">
          <div className="flex-1 p-8 flex items-center justify-center overflow-auto">
            <div
              className="canvas-checkerboard relative shadow-2xl rounded-xs border border-[#2d2d2d]"
              style={{
                width: `${canvasWidth}px`,
                height: `${canvasHeight}px`,
                transform: `scale(${zoom / 100})`,
                transformOrigin: 'center center'
              }}
            >
              {/* Hidden Layer Canvases */}
              {layers.map(layer => (
                <canvas
                  key={layer.id}
                  ref={el => {
                    if (el) layerCanvasesRef.current[layer.id] = el;
                  }}
                  width={canvasWidth}
                  height={canvasHeight}
                  className="hidden"
                />
              ))}

              {/* Visible Composite Display Canvas */}
              <canvas
                ref={compositeCanvasRef}
                width={canvasWidth}
                height={canvasHeight}
                onMouseDown={handleMouseDown}
                onMouseMove={handleMouseMove}
                onMouseUp={handleMouseUp}
                onMouseLeave={handleMouseUp}
                className="cursor-crosshair w-full h-full block"
              />
            </div>
          </div>
        </div>

        {/* Right Dockable Panel Inspector (Layers, History, Adjustments) */}
        <div className="w-72 bg-[#252526] border-l border-[#333333] flex flex-col text-xs">
          {/* Panel Tab Navigation */}
          <div className="flex border-b border-[#333333] bg-[#1e1e1e]">
            <button
              onClick={() => setActiveTab('layers')}
              className={`flex-1 py-2 text-center font-semibold text-xs border-b-2 transition-colors ${
                activeTab === 'layers'
                  ? 'border-sky-500 text-white bg-[#252526]'
                  : 'border-transparent text-slate-400 hover:text-slate-200'
              }`}
            >
              Layers
            </button>
            <button
              onClick={() => setActiveTab('history')}
              className={`flex-1 py-2 text-center font-semibold text-xs border-b-2 transition-colors ${
                activeTab === 'history'
                  ? 'border-sky-500 text-white bg-[#252526]'
                  : 'border-transparent text-slate-400 hover:text-slate-200'
              }`}
            >
              History
            </button>
            <button
              onClick={() => setActiveTab('adjustments')}
              className={`flex-1 py-2 text-center font-semibold text-xs border-b-2 transition-colors ${
                activeTab === 'adjustments'
                  ? 'border-sky-500 text-white bg-[#252526]'
                  : 'border-transparent text-slate-400 hover:text-slate-200'
              }`}
            >
              Adjust
            </button>
          </div>

          {/* TAB 1: LAYERS PANEL */}
          {activeTab === 'layers' && (
            <div className="flex-1 flex flex-col overflow-hidden">
              {/* Opacity & Blend Mode Bar */}
              <div className="p-3 border-b border-[#333333] space-y-2 bg-[#2a2a2b]">
                <div className="flex items-center justify-between">
                  <span className="text-slate-400">Opacity:</span>
                  <div className="flex items-center gap-2">
                    <input
                      type="range"
                      min="0"
                      max="100"
                      value={layers.find(l => l.id === activeLayerId)?.opacity || 100}
                      onChange={(e) => {
                        const val = Number(e.target.value);
                        setLayers(layers.map(l => l.id === activeLayerId ? { ...l, opacity: val } : l));
                      }}
                      className="w-20 accent-sky-500"
                    />
                    <span className="font-mono w-7 text-right">
                      {layers.find(l => l.id === activeLayerId)?.opacity || 100}%
                    </span>
                  </div>
                </div>

                <div className="flex items-center justify-between">
                  <span className="text-slate-400">Blend Mode:</span>
                  <select
                    value={layers.find(l => l.id === activeLayerId)?.blendMode || 'normal'}
                    onChange={(e) => {
                      const mode = e.target.value;
                      setLayers(layers.map(l => l.id === activeLayerId ? { ...l, blendMode: mode } : l));
                    }}
                    className="bg-[#383838] border border-[#484848] rounded px-2 py-0.5 text-xs text-white outline-none"
                  >
                    <option value="normal">Normal</option>
                    <option value="multiply">Multiply</option>
                    <option value="screen">Screen</option>
                    <option value="overlay">Overlay</option>
                    <option value="darken">Darken</option>
                    <option value="lighten">Lighten</option>
                    <option value="color-dodge">Color Dodge</option>
                    <option value="difference">Difference</option>
                  </select>
                </div>
              </div>

              {/* Layers List */}
              <div className="flex-1 overflow-y-auto p-2 space-y-1">
                {layers.map(layer => {
                  const isActive = activeLayerId === layer.id;
                  return (
                    <div
                      key={layer.id}
                      onClick={() => setActiveLayerId(layer.id)}
                      className={`flex items-center justify-between p-2 rounded cursor-pointer transition-colors ${
                        isActive ? 'bg-sky-600/30 border border-sky-500/60 text-white' : 'hover:bg-[#333333] text-slate-300'
                      }`}
                    >
                      <div className="flex items-center gap-2 truncate">
                        <button
                          onClick={(e) => {
                            e.stopPropagation();
                            setLayers(layers.map(l => l.id === layer.id ? { ...l, visible: !l.visible } : l));
                          }}
                          className="text-slate-400 hover:text-white"
                        >
                          {layer.visible ? <Eye className="w-3.5 h-3.5" /> : <EyeOff className="w-3.5 h-3.5 text-slate-600" />}
                        </button>
                        <span className="font-medium truncate">{layer.name}</span>
                      </div>

                      <div className="flex items-center gap-2">
                        {layer.locked ? (
                          <Lock className="w-3 h-3 text-slate-500" />
                        ) : (
                          <button
                            onClick={(e) => {
                              e.stopPropagation();
                              duplicateLayer(layer.id);
                            }}
                            title="Duplicate Layer"
                            className="text-slate-400 hover:text-white"
                          >
                            <Plus className="w-3 h-3" />
                          </button>
                        )}
                        <span className="text-[10px] text-slate-500 font-mono">{layer.opacity}%</span>
                      </div>
                    </div>
                  );
                })}
              </div>

              {/* Bottom Layer Operations */}
              <div className="p-2 border-t border-[#333333] flex items-center justify-between bg-[#1e1e1e]">
                <button
                  onClick={addLayer}
                  title="New Layer"
                  className="p-1.5 rounded hover:bg-[#333333] text-slate-300"
                >
                  <Plus className="w-4 h-4 text-sky-400" />
                </button>
                <button
                  onClick={() => duplicateLayer(activeLayerId)}
                  title="Duplicate Layer"
                  className="p-1.5 rounded hover:bg-[#333333] text-slate-300"
                >
                  <Layers className="w-4 h-4 text-slate-400" />
                </button>
                <button
                  onClick={() => deleteLayer(activeLayerId)}
                  title="Delete Layer"
                  className="p-1.5 rounded hover:bg-red-900/50 text-red-400"
                >
                  <Trash2 className="w-4 h-4" />
                </button>
              </div>
            </div>
          )}

          {/* TAB 2: HISTORY PANEL */}
          {activeTab === 'history' && (
            <div className="flex-1 flex flex-col p-2 overflow-y-auto space-y-1">
              <div className="text-[11px] text-slate-400 uppercase tracking-wider mb-1 px-1">
                Undo States ({history.length})
              </div>
              {history.map((step, idx) => (
                <div
                  key={step.id}
                  className={`flex items-center gap-2 p-2 rounded text-xs cursor-pointer ${
                    idx === historyIndex
                      ? 'bg-sky-600/30 text-white font-semibold border-l-2 border-sky-500'
                      : 'hover:bg-[#333333] text-slate-400'
                  }`}
                >
                  <History className="w-3.5 h-3.5" />
                  <span className="truncate">{step.name}</span>
                </div>
              ))}
            </div>
          )}

          {/* TAB 3: ADJUSTMENTS PANEL */}
          {activeTab === 'adjustments' && (
            <div className="flex-1 p-3 space-y-3 overflow-y-auto">
              <div className="space-y-1">
                <div className="flex justify-between">
                  <span className="text-slate-400">Brightness</span>
                  <span className="font-mono">{brightness}%</span>
                </div>
                <input
                  type="range"
                  min="0"
                  max="200"
                  value={brightness}
                  onChange={(e) => setBrightness(Number(e.target.value))}
                  className="w-full accent-sky-500"
                />
              </div>

              <div className="space-y-1">
                <div className="flex justify-between">
                  <span className="text-slate-400">Contrast</span>
                  <span className="font-mono">{contrast}%</span>
                </div>
                <input
                  type="range"
                  min="0"
                  max="200"
                  value={contrast}
                  onChange={(e) => setContrast(Number(e.target.value))}
                  className="w-full accent-sky-500"
                />
              </div>

              <div className="space-y-1">
                <div className="flex justify-between">
                  <span className="text-slate-400">Saturation</span>
                  <span className="font-mono">{saturate}%</span>
                </div>
                <input
                  type="range"
                  min="0"
                  max="200"
                  value={saturate}
                  onChange={(e) => setSaturate(Number(e.target.value))}
                  className="w-full accent-sky-500"
                />
              </div>

              <div className="space-y-1">
                <div className="flex justify-between">
                  <span className="text-slate-400">Gaussian Blur</span>
                  <span className="font-mono">{blur}px</span>
                </div>
                <input
                  type="range"
                  min="0"
                  max="20"
                  value={blur}
                  onChange={(e) => setBlur(Number(e.target.value))}
                  className="w-full accent-sky-500"
                />
              </div>

              <div className="pt-2 border-t border-[#333333] grid grid-cols-2 gap-2">
                <button
                  onClick={() => setGrayscale(grayscale > 0 ? 0 : 100)}
                  className={`p-1.5 rounded border text-xs ${grayscale > 0 ? 'bg-sky-600 border-sky-400 text-white' : 'border-[#383838] hover:bg-[#333333]'}`}
                >
                  B & W
                </button>
                <button
                  onClick={() => setInvert(invert > 0 ? 0 : 100)}
                  className={`p-1.5 rounded border text-xs ${invert > 0 ? 'bg-sky-600 border-sky-400 text-white' : 'border-[#383838] hover:bg-[#333333]'}`}
                >
                  Invert
                </button>
              </div>
            </div>
          )}
        </div>
      </div>

      {/* Adjustments Modal */}
      {showFiltersModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-sm p-4">
          <div className="bg-[#252526] rounded-xl max-w-md w-full shadow-2xl border border-[#383838] p-5 text-xs text-slate-200">
            <div className="flex items-center justify-between pb-3 border-b border-[#383838]">
              <h3 className="font-bold text-white text-sm">Image Filter Matrix</h3>
              <button onClick={() => setShowFiltersModal(false)} className="text-slate-400 hover:text-white text-base">
                &times;
              </button>
            </div>

            <div className="py-4 space-y-3">
              <div>
                <div className="flex justify-between mb-1">
                  <span>Sepia Filter:</span>
                  <span className="font-mono">{sepia}%</span>
                </div>
                <input
                  type="range"
                  min="0"
                  max="100"
                  value={sepia}
                  onChange={(e) => setSepia(Number(e.target.value))}
                  className="w-full accent-sky-500"
                />
              </div>
            </div>

            <div className="flex justify-end gap-2 pt-3 border-t border-[#383838]">
              <button
                onClick={() => {
                  setBrightness(100);
                  setContrast(100);
                  setSaturate(100);
                  setBlur(0);
                  setInvert(0);
                  setGrayscale(0);
                  setSepia(0);
                }}
                className="px-3 py-1.5 rounded hover:bg-[#333333] text-slate-400"
              >
                Reset All
              </button>
              <button
                onClick={() => setShowFiltersModal(false)}
                className="px-4 py-1.5 bg-sky-600 hover:bg-sky-500 text-white rounded font-medium"
              >
                Done
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
