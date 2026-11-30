import React, { useState, useRef } from 'react';
import {
  PenTool, MousePointer, Square, Circle, Star, Type,
  Minus, Download, Upload, Copy, Trash2, ArrowUp, ArrowDown,
  Layers, Save, Palette, Sparkles, ZoomIn, ZoomOut, Check,
  AlignCenter, AlignLeft, AlignRight, AlignVerticalJustifyCenter,
  Code2, Eye
} from 'lucide-react';

const INITIAL_SHAPES = [
  {
    id: 'shape-1',
    type: 'polygon',
    points: '400,100 480,240 320,240',
    fill: '#f97316',
    stroke: '#ea580c',
    strokeWidth: 3,
    opacity: 1
  },
  {
    id: 'shape-2',
    type: 'circle',
    cx: 400,
    cy: 280,
    r: 90,
    fill: '#3b82f6',
    stroke: '#1d4ed8',
    strokeWidth: 4,
    opacity: 0.95
  },
  {
    id: 'shape-3',
    type: 'star',
    cx: 400,
    cy: 280,
    rOuter: 55,
    rInner: 25,
    fill: '#fbbf24',
    stroke: '#d97706',
    strokeWidth: 2,
    opacity: 1
  },
  {
    id: 'shape-4',
    type: 'text',
    x: 400,
    y: 430,
    text: 'VECTOR DESIGN LAB',
    fontSize: 26,
    fontWeight: 'bold',
    fill: '#0f172a',
    align: 'middle'
  }
];

export default function LiteVectorApp({ activeProject, onSaveProject }) {
  const [vectorTitle, setVectorTitle] = useState(activeProject?.title || 'Vector Brand Mark');
  const [shapes, setShapes] = useState(activeProject?.data?.shapes || INITIAL_SHAPES);
  const [selectedShapeId, setSelectedShapeId] = useState('shape-2');
  const [activeTool, setActiveTool] = useState('select'); // select, rect, circle, star, text
  const [zoom, setZoom] = useState(100);
  const [showSvgCode, setShowSvgCode] = useState(false);
  const [savedNotification, setSavedNotification] = useState(false);

  // SVG artboard dimensions
  const artboardWidth = 800;
  const artboardHeight = 550;

  const svgRef = useRef(null);
  const isDraggingRef = useRef(false);
  const dragStartRef = useRef({ x: 0, y: 0, shapeOrigX: 0, shapeOrigY: 0 });

  const selectedShape = shapes.find(s => s.id === selectedShapeId);

  const updateSelectedShape = (patch) => {
    if (!selectedShapeId) return;
    setShapes(shapes.map(s => s.id === selectedShapeId ? { ...s, ...patch } : s));
  };

  const addShape = (type) => {
    const now = Date.now();
    let newShape = null;

    if (type === 'rect') {
      newShape = {
        id: `rect-${now}`,
        type: 'rect',
        x: 330,
        y: 200,
        width: 140,
        height: 100,
        rx: 12,
        fill: '#ec4899',
        stroke: '#db2777',
        strokeWidth: 2,
        opacity: 1
      };
    } else if (type === 'circle') {
      newShape = {
        id: `circle-${now}`,
        type: 'circle',
        cx: 400,
        cy: 250,
        r: 60,
        fill: '#10b981',
        stroke: '#059669',
        strokeWidth: 3,
        opacity: 1
      };
    } else if (type === 'star') {
      newShape = {
        id: `star-${now}`,
        type: 'star',
        cx: 400,
        cy: 250,
        rOuter: 60,
        rInner: 30,
        fill: '#8b5cf6',
        stroke: '#6d28d9',
        strokeWidth: 2,
        opacity: 1
      };
    } else if (type === 'text') {
      newShape = {
        id: `text-${now}`,
        type: 'text',
        x: 400,
        y: 250,
        text: 'Editable Vector Typography',
        fontSize: 22,
        fontWeight: 'bold',
        fill: '#1e293b',
        align: 'middle'
      };
    }

    if (newShape) {
      setShapes([...shapes, newShape]);
      setSelectedShapeId(newShape.id);
      setActiveTool('select');
    }
  };

  const duplicateShape = () => {
    if (!selectedShape) return;
    const clone = JSON.parse(JSON.stringify(selectedShape));
    clone.id = `shape-${Date.now()}`;
    if (clone.x !== undefined) clone.x += 20;
    if (clone.y !== undefined) clone.y += 20;
    if (clone.cx !== undefined) clone.cx += 20;
    if (clone.cy !== undefined) clone.cy += 20;
    setShapes([...shapes, clone]);
    setSelectedShapeId(clone.id);
  };

  const deleteShape = (id) => {
    setShapes(shapes.filter(s => s.id !== id));
    if (selectedShapeId === id) setSelectedShapeId(null);
  };

  const bringForward = () => {
    if (!selectedShapeId) return;
    const idx = shapes.findIndex(s => s.id === selectedShapeId);
    if (idx < shapes.length - 1) {
      const copy = [...shapes];
      const [item] = copy.splice(idx, 1);
      copy.splice(idx + 1, 0, item);
      setShapes(copy);
    }
  };

  const sendBackward = () => {
    if (!selectedShapeId) return;
    const idx = shapes.findIndex(s => s.id === selectedShapeId);
    if (idx > 0) {
      const copy = [...shapes];
      const [item] = copy.splice(idx, 1);
      copy.splice(idx - 1, 0, item);
      setShapes(copy);
    }
  };

  // Alignment Tools
  const alignLeft = () => {
    if (!selectedShape) return;
    if (selectedShape.x !== undefined) updateSelectedShape({ x: 40 });
    if (selectedShape.cx !== undefined) updateSelectedShape({ cx: 40 + (selectedShape.r || selectedShape.rOuter || 0) });
  };

  const alignCenterH = () => {
    if (!selectedShape) return;
    if (selectedShape.x !== undefined) updateSelectedShape({ x: (artboardWidth - selectedShape.width) / 2 });
    if (selectedShape.cx !== undefined) updateSelectedShape({ cx: artboardWidth / 2 });
  };

  const alignRight = () => {
    if (!selectedShape) return;
    if (selectedShape.x !== undefined) updateSelectedShape({ x: artboardWidth - selectedShape.width - 40 });
    if (selectedShape.cx !== undefined) updateSelectedShape({ cx: artboardWidth - (selectedShape.r || selectedShape.rOuter || 0) - 40 });
  };

  const alignCenterV = () => {
    if (!selectedShape) return;
    if (selectedShape.y !== undefined) updateSelectedShape({ y: (artboardHeight - selectedShape.height) / 2 });
    if (selectedShape.cy !== undefined) updateSelectedShape({ cy: artboardHeight / 2 });
  };

  // Dragging event handlers
  const handleShapeMouseDown = (e, s) => {
    e.stopPropagation();
    setSelectedShapeId(s.id);
    isDraggingRef.current = true;
    dragStartRef.current = {
      x: e.clientX,
      y: e.clientY,
      origX: s.x !== undefined ? s.x : s.cx,
      origY: s.y !== undefined ? s.y : s.cy
    };
  };

  const handleSvgMouseMove = (e) => {
    if (!isDraggingRef.current || !selectedShape) return;
    const deltaX = (e.clientX - dragStartRef.current.x) * (100 / zoom);
    const deltaY = (e.clientY - dragStartRef.current.y) * (100 / zoom);

    if (selectedShape.type === 'rect') {
      updateSelectedShape({
        x: Math.round(dragStartRef.current.origX + deltaX),
        y: Math.round(dragStartRef.current.origY + deltaY)
      });
    } else if (selectedShape.type === 'circle' || selectedShape.type === 'star') {
      updateSelectedShape({
        cx: Math.round(dragStartRef.current.origX + deltaX),
        cy: Math.round(dragStartRef.current.origY + deltaY)
      });
    } else if (selectedShape.type === 'text') {
      updateSelectedShape({
        x: Math.round(dragStartRef.current.origX + deltaX),
        y: Math.round(dragStartRef.current.origY + deltaY)
      });
    }
  };

  const handleSvgMouseUp = () => {
    isDraggingRef.current = false;
  };

  // Helper to generate Star SVG points
  const getStarPoints = (cx, cy, rOuter, rInner, points = 5) => {
    let p = '';
    const angle = Math.PI / points;
    for (let i = 0; i < 2 * points; i++) {
      const r = i % 2 === 0 ? rOuter : rInner;
      const currAngle = i * angle - Math.PI / 2;
      const x = cx + r * Math.cos(currAngle);
      const y = cy + r * Math.sin(currAngle);
      p += `${x},${y} `;
    }
    return p.trim();
  };

  const handleExportSVG = () => {
    if (!svgRef.current) return;
    const serializer = new XMLSerializer();
    const svgStr = serializer.serializeToString(svgRef.current);
    const blob = new Blob([svgStr], { type: 'image/svg+xml;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `${vectorTitle.toLowerCase().replace(/\s+/g, '-')}.svg`;
    a.click();
    URL.revokeObjectURL(url);
  };

  const handleSave = () => {
    const project = {
      id: activeProject?.id || `vector-${Date.now()}`,
      title: vectorTitle,
      appId: 'illustrator',
      data: { shapes }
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
          <div className="w-8 h-8 rounded-lg bg-amber-600 flex items-center justify-center text-white shadow-sm font-bold text-xs">
            Ai
          </div>
          <div>
            <input
              type="text"
              value={vectorTitle}
              onChange={(e) => setVectorTitle(e.target.value)}
              className="font-semibold text-xs text-white bg-transparent hover:bg-[#333333] px-2 py-0.5 rounded outline-none border border-transparent focus:border-amber-500 transition-colors"
            />
            <div className="text-[10px] text-slate-400 px-2 flex items-center gap-2">
              <span>VectorCraft Pro • Illustrator Architecture</span>
              <span>•</span>
              <span>Artboard 800 &times; 550px</span>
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
            onClick={() => setShowSvgCode(!showSvgCode)}
            className={`flex items-center gap-1 px-2.5 py-1.5 rounded text-xs transition-colors ${
              showSvgCode ? 'bg-amber-600 text-white font-medium' : 'bg-[#333333] hover:bg-[#3e3e3e] text-slate-200'
            }`}
          >
            <Code2 className="w-3.5 h-3.5" /> SVG Code
          </button>

          <button
            onClick={handleSave}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-amber-600 hover:bg-amber-500 text-white rounded text-xs font-semibold shadow-sm transition-colors"
          >
            <Save className="w-3.5 h-3.5" /> Save Project
          </button>

          <button
            onClick={handleExportSVG}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-emerald-600 hover:bg-emerald-500 text-white rounded text-xs font-semibold shadow-sm transition-colors"
          >
            <Download className="w-3.5 h-3.5" /> Export Clean SVG
          </button>
        </div>
      </div>

      {/* Top Options Ribbon */}
      <div className="flex items-center gap-4 px-4 py-1.5 bg-[#2d2d2d] border-b border-[#383838] text-xs text-slate-300">
        <span className="text-slate-400 font-medium">Align Objects:</span>
        <button onClick={alignLeft} title="Align Left" className="p-1 hover:bg-[#3e3e3e] rounded">
          <AlignLeft className="w-3.5 h-3.5" />
        </button>
        <button onClick={alignCenterH} title="Align Horizontal Center" className="p-1 hover:bg-[#3e3e3e] rounded">
          <AlignCenter className="w-3.5 h-3.5" />
        </button>
        <button onClick={alignRight} title="Align Right" className="p-1 hover:bg-[#3e3e3e] rounded">
          <AlignRight className="w-3.5 h-3.5" />
        </button>
        <button onClick={alignCenterV} title="Align Vertical Center" className="p-1 hover:bg-[#3e3e3e] rounded">
          <AlignVerticalJustifyCenter className="w-3.5 h-3.5" />
        </button>

        <div className="h-4 w-px bg-[#3e3e3e] mx-1" />

        {selectedShape && (
          <button
            onClick={duplicateShape}
            title="Duplicate Shape"
            className="flex items-center gap-1 px-2 py-0.5 rounded bg-[#383838] hover:bg-[#444] text-[11px]"
          >
            <Copy className="w-3 h-3 text-amber-400" /> Duplicate
          </button>
        )}

        <div className="ml-auto flex items-center gap-2">
          <span>Zoom:</span>
          <button onClick={() => setZoom(Math.max(50, zoom - 10))} className="p-1 hover:bg-[#3e3e3e] rounded">
            <ZoomOut className="w-3.5 h-3.5" />
          </button>
          <span className="font-mono">{zoom}%</span>
          <button onClick={() => setZoom(Math.min(200, zoom + 10))} className="p-1 hover:bg-[#3e3e3e] rounded">
            <ZoomIn className="w-3.5 h-3.5" />
          </button>
        </div>
      </div>

      {/* Main Studio Viewport */}
      <div className="flex-1 flex overflow-hidden">
        {/* Left Vector Tool Palette */}
        <div className="w-12 bg-[#252526] border-r border-[#333333] flex flex-col items-center py-2.5 gap-1.5">
          <button
            onClick={() => setActiveTool('select')}
            title="Direct Selection Tool (V)"
            className={`p-2 rounded transition-colors ${activeTool === 'select' ? 'bg-amber-600 text-white' : 'hover:bg-[#333333] text-slate-400'}`}
          >
            <MousePointer className="w-4 h-4" />
          </button>
          <button
            onClick={() => addShape('rect')}
            title="Rectangle Tool (M)"
            className="p-2 rounded hover:bg-[#333333] text-slate-400"
          >
            <Square className="w-4 h-4" />
          </button>
          <button
            onClick={() => addShape('circle')}
            title="Circle / Ellipse Tool (L)"
            className="p-2 rounded hover:bg-[#333333] text-slate-400"
          >
            <Circle className="w-4 h-4" />
          </button>
          <button
            onClick={() => addShape('star')}
            title="Star Tool"
            className="p-2 rounded hover:bg-[#333333] text-slate-400"
          >
            <Star className="w-4 h-4" />
          </button>
          <button
            onClick={() => addShape('text')}
            title="Type Tool (T)"
            className="p-2 rounded hover:bg-[#333333] text-slate-400"
          >
            <Type className="w-4 h-4" />
          </button>
        </div>

        {/* Center SVG Artboard Viewport */}
        <div className="flex-1 flex flex-col bg-[#141414] overflow-auto">
          <div className="flex-1 p-8 flex items-center justify-center overflow-auto">
            {/* SVG Interactive Canvas */}
            <svg
              ref={svgRef}
              viewBox={`0 0 ${artboardWidth} ${artboardHeight}`}
              className="bg-white shadow-2xl rounded-xs border border-[#333333] select-none"
              style={{
                width: `${artboardWidth}px`,
                height: `${artboardHeight}px`,
                transform: `scale(${zoom / 100})`,
                transformOrigin: 'center center'
              }}
              onClick={() => setSelectedShapeId(null)}
              onMouseMove={handleSvgMouseMove}
              onMouseUp={handleSvgMouseUp}
              onMouseLeave={handleSvgMouseUp}
            >
              <defs>
                <pattern id="grid" width="20" height="20" patternUnits="userSpaceOnUse">
                  <path d="M 20 0 L 0 0 0 20" fill="none" stroke="#f1f5f9" strokeWidth="1" />
                </pattern>
              </defs>
              <rect width="100%" height="100%" fill="url(#grid)" />

              {shapes.map(s => {
                const isSelected = selectedShapeId === s.id;
                const strokeProps = {
                  stroke: isSelected ? '#3b82f6' : (s.stroke || 'none'),
                  strokeWidth: isSelected ? Math.max(3, (s.strokeWidth || 2) + 1) : (s.strokeWidth || 0),
                  strokeDasharray: isSelected ? '4 2' : undefined
                };

                if (s.type === 'rect') {
                  return (
                    <rect
                      key={s.id}
                      x={s.x}
                      y={s.y}
                      width={s.width}
                      height={s.height}
                      rx={s.rx || 0}
                      fill={s.fill}
                      opacity={s.opacity}
                      {...strokeProps}
                      className="cursor-move"
                      onMouseDown={(e) => handleShapeMouseDown(e, s)}
                    />
                  );
                }

                if (s.type === 'circle') {
                  return (
                    <circle
                      key={s.id}
                      cx={s.cx}
                      cy={s.cy}
                      r={s.r}
                      fill={s.fill}
                      opacity={s.opacity}
                      {...strokeProps}
                      className="cursor-move"
                      onMouseDown={(e) => handleShapeMouseDown(e, s)}
                    />
                  );
                }

                if (s.type === 'star') {
                  return (
                    <polygon
                      key={s.id}
                      points={getStarPoints(s.cx, s.cy, s.rOuter, s.rInner)}
                      fill={s.fill}
                      opacity={s.opacity}
                      {...strokeProps}
                      className="cursor-move"
                      onMouseDown={(e) => handleShapeMouseDown(e, s)}
                    />
                  );
                }

                if (s.type === 'polygon') {
                  return (
                    <polygon
                      key={s.id}
                      points={s.points}
                      fill={s.fill}
                      opacity={s.opacity}
                      {...strokeProps}
                      className="cursor-pointer"
                      onClick={(e) => {
                        e.stopPropagation();
                        setSelectedShapeId(s.id);
                      }}
                    />
                  );
                }

                if (s.type === 'text') {
                  return (
                    <text
                      key={s.id}
                      x={s.x}
                      y={s.y}
                      fill={s.fill}
                      fontSize={s.fontSize}
                      fontWeight={s.fontWeight}
                      textAnchor={s.align}
                      className="cursor-move select-none font-sans"
                      onMouseDown={(e) => handleShapeMouseDown(e, s)}
                    >
                      {s.text}
                    </text>
                  );
                }

                return null;
              })}
            </svg>
          </div>
        </div>

        {/* Right Inspector & Hierarchy Panel */}
        <div className="w-72 bg-[#252526] border-l border-[#333333] flex flex-col text-xs">
          <div className="p-3 border-b border-[#333333] font-semibold text-slate-200 flex items-center justify-between">
            <span>Inspector & Appearance</span>
            {selectedShapeId && (
              <button onClick={() => deleteShape(selectedShapeId)} className="text-red-400 hover:text-red-300">
                <Trash2 className="w-4 h-4" />
              </button>
            )}
          </div>

          {selectedShape ? (
            <div className="p-4 space-y-4 overflow-y-auto">
              <div className="text-slate-400 font-mono text-[11px] uppercase flex items-center justify-between">
                <span>Type: {selectedShape.type}</span>
                <span className="text-amber-400 font-bold">Selected</span>
              </div>

              {/* Position & Dimensions */}
              {selectedShape.type === 'rect' && (
                <div className="grid grid-cols-2 gap-2 bg-[#1e1e1e] p-2.5 rounded border border-[#333333]">
                  <div>
                    <label className="text-[10px] text-slate-500 block">X Pos</label>
                    <input
                      type="number"
                      value={selectedShape.x}
                      onChange={(e) => updateSelectedShape({ x: Number(e.target.value) })}
                      className="w-full bg-[#2a2a2b] border border-[#3e3e3e] rounded px-1.5 py-0.5 text-xs text-white"
                    />
                  </div>
                  <div>
                    <label className="text-[10px] text-slate-500 block">Y Pos</label>
                    <input
                      type="number"
                      value={selectedShape.y}
                      onChange={(e) => updateSelectedShape({ y: Number(e.target.value) })}
                      className="w-full bg-[#2a2a2b] border border-[#3e3e3e] rounded px-1.5 py-0.5 text-xs text-white"
                    />
                  </div>
                  <div>
                    <label className="text-[10px] text-slate-500 block">Width</label>
                    <input
                      type="number"
                      value={selectedShape.width}
                      onChange={(e) => updateSelectedShape({ width: Number(e.target.value) })}
                      className="w-full bg-[#2a2a2b] border border-[#3e3e3e] rounded px-1.5 py-0.5 text-xs text-white"
                    />
                  </div>
                  <div>
                    <label className="text-[10px] text-slate-500 block">Height</label>
                    <input
                      type="number"
                      value={selectedShape.height}
                      onChange={(e) => updateSelectedShape({ height: Number(e.target.value) })}
                      className="w-full bg-[#2a2a2b] border border-[#3e3e3e] rounded px-1.5 py-0.5 text-xs text-white"
                    />
                  </div>
                </div>
              )}

              {/* Fill Color */}
              <div className="space-y-1">
                <label className="text-slate-400 font-medium">Fill Color</label>
                <div className="flex items-center gap-2">
                  <input
                    type="color"
                    value={selectedShape.fill || '#000000'}
                    onChange={(e) => updateSelectedShape({ fill: e.target.value })}
                    className="w-8 h-8 rounded border border-[#383838] cursor-pointer"
                  />
                  <input
                    type="text"
                    value={selectedShape.fill || ''}
                    onChange={(e) => updateSelectedShape({ fill: e.target.value })}
                    className="flex-1 px-2 py-1 bg-[#1e1e1e] border border-[#383838] rounded font-mono text-xs text-white"
                  />
                </div>
              </div>

              {/* Stroke Color & Width */}
              {selectedShape.type !== 'text' && (
                <>
                  <div className="space-y-1">
                    <label className="text-slate-400 font-medium">Stroke Color</label>
                    <div className="flex items-center gap-2">
                      <input
                        type="color"
                        value={selectedShape.stroke || '#000000'}
                        onChange={(e) => updateSelectedShape({ stroke: e.target.value })}
                        className="w-8 h-8 rounded border border-[#383838] cursor-pointer"
                      />
                      <input
                        type="text"
                        value={selectedShape.stroke || ''}
                        onChange={(e) => updateSelectedShape({ stroke: e.target.value })}
                        className="flex-1 px-2 py-1 bg-[#1e1e1e] border border-[#383838] rounded font-mono text-xs text-white"
                      />
                    </div>
                  </div>

                  <div className="space-y-1">
                    <div className="flex justify-between">
                      <label className="text-slate-400 font-medium">Stroke Width</label>
                      <span className="font-mono">{selectedShape.strokeWidth || 0}px</span>
                    </div>
                    <input
                      type="range"
                      min="0"
                      max="24"
                      value={selectedShape.strokeWidth || 0}
                      onChange={(e) => updateSelectedShape({ strokeWidth: Number(e.target.value) })}
                      className="w-full accent-amber-500"
                    />
                  </div>
                </>
              )}

              {/* Text specific props */}
              {selectedShape.type === 'text' && (
                <div className="space-y-2">
                  <label className="text-slate-400 font-medium">Text Content</label>
                  <input
                    type="text"
                    value={selectedShape.text}
                    onChange={(e) => updateSelectedShape({ text: e.target.value })}
                    className="w-full px-2 py-1 bg-[#1e1e1e] border border-[#383838] rounded text-xs text-white"
                  />
                  <div className="flex justify-between">
                    <label className="text-slate-400 font-medium">Font Size</label>
                    <span className="font-mono">{selectedShape.fontSize}px</span>
                  </div>
                  <input
                    type="range"
                    min="10"
                    max="64"
                    value={selectedShape.fontSize || 20}
                    onChange={(e) => updateSelectedShape({ fontSize: Number(e.target.value) })}
                    className="w-full accent-amber-500"
                  />
                </div>
              )}

              {/* Layer Ordering */}
              <div className="pt-2 border-t border-[#333333] flex gap-2">
                <button
                  onClick={bringForward}
                  className="flex-1 flex items-center justify-center gap-1 p-2 bg-[#2d2d2d] hover:bg-[#383838] rounded text-slate-200"
                >
                  <ArrowUp className="w-3.5 h-3.5" /> Forward
                </button>
                <button
                  onClick={sendBackward}
                  className="flex-1 flex items-center justify-center gap-1 p-2 bg-[#2d2d2d] hover:bg-[#383838] rounded text-slate-200"
                >
                  <ArrowDown className="w-3.5 h-3.5" /> Backward
                </button>
              </div>
            </div>
          ) : (
            <div className="p-6 text-center text-slate-400 text-xs">
              Click and drag any shape on the artboard to reposition or adjust styling.
            </div>
          )}
        </div>
      </div>

      {/* SVG Code Inspector Modal */}
      {showSvgCode && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-sm p-4">
          <div className="bg-[#252526] rounded-xl max-w-xl w-full shadow-2xl border border-[#383838] p-5 text-xs text-slate-200">
            <div className="flex items-center justify-between pb-3 border-b border-[#383838]">
              <div className="flex items-center gap-2">
                <Code2 className="w-4 h-4 text-amber-400" />
                <h3 className="font-bold text-white text-sm">Clean SVG Vector Code</h3>
              </div>
              <button onClick={() => setShowSvgCode(false)} className="text-slate-400 hover:text-white text-base">
                &times;
              </button>
            </div>

            <div className="py-3">
              <textarea
                readOnly
                rows={10}
                value={svgRef.current ? new XMLSerializer().serializeToString(svgRef.current) : '<svg></svg>'}
                className="w-full bg-[#181818] border border-[#383838] rounded p-3 font-mono text-[11px] text-emerald-400 outline-none"
              />
            </div>

            <div className="flex justify-end gap-2 pt-2 border-t border-[#383838]">
              <button
                onClick={() => {
                  if (svgRef.current) {
                    navigator.clipboard.writeText(new XMLSerializer().serializeToString(svgRef.current));
                    alert('SVG markup copied to clipboard!');
                  }
                }}
                className="px-4 py-1.5 bg-amber-600 hover:bg-amber-500 text-white rounded font-medium"
              >
                Copy SVG Code
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
