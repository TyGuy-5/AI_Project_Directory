import React, { useState, useEffect, useMemo, useRef, useCallback } from 'react';
import {
  Table as TableIcon, Plus, Trash2, Download, Upload, BarChart2,
  PieChart, TrendingUp, DollarSign, Percent, Bold, Italic,
  AlignLeft, AlignCenter, AlignRight, FileSpreadsheet, Save,
  RefreshCw, CornerDownLeft, Eye, HelpCircle, Layers, Check
} from 'lucide-react';
import {
  colIndexToLetter, colLetterToIndex, parseCellCoord,
  expandRange, evaluateFormula, getCellValue
} from './formulaEngine';

const DEFAULT_COLS = 16;
const DEFAULT_ROWS = 40;

export default function LiteSheetApp({ activeProject, onSaveProject }) {
  const [sheetTitle, setSheetTitle] = useState(activeProject?.title || 'Financial Model 2026');
  const [sheets, setSheets] = useState([
    { id: 'sheet-1', name: 'Income Statement' },
    { id: 'sheet-2', name: 'Q1 Forecast' }
  ]);
  const [activeSheetId, setActiveSheetId] = useState('sheet-1');

  // Cell storage
  const [dataBySheet, setDataBySheet] = useState(() => {
    if (activeProject?.data?.dataBySheet) {
      return activeProject.data.dataBySheet;
    }
    return {
      'sheet-1': {
        'A1': { raw: 'Quarterly Financial Statement (2026)', format: { bold: true, size: 16 } },
        'A3': { raw: 'Metric / Line Item', format: { bold: true, bg: '#f1f5f9' } },
        'B3': { raw: 'Q1 2026', format: { bold: true, bg: '#f1f5f9', align: 'right' } },
        'C3': { raw: 'Q2 2026', format: { bold: true, bg: '#f1f5f9', align: 'right' } },
        'D3': { raw: 'Q3 2026', format: { bold: true, bg: '#f1f5f9', align: 'right' } },
        'E3': { raw: 'Q4 2026', format: { bold: true, bg: '#f1f5f9', align: 'right' } },
        'F3': { raw: 'Total FY26', format: { bold: true, bg: '#e2e8f0', align: 'right' } },

        'A4': { raw: 'SaaS Subscription Revenue', format: { bold: false } },
        'B4': { raw: '125000', format: { align: 'right', type: 'currency' } },
        'C4': { raw: '148000', format: { align: 'right', type: 'currency' } },
        'D4': { raw: '172000', format: { align: 'right', type: 'currency' } },
        'E4': { raw: '210000', format: { align: 'right', type: 'currency' } },
        'F4': { raw: '=SUM(B4:E4)', format: { bold: true, align: 'right', type: 'currency' } },

        'A5': { raw: 'Enterprise Consulting', format: { bold: false } },
        'B5': { raw: '45000', format: { align: 'right', type: 'currency' } },
        'C5': { raw: '52000', format: { align: 'right', type: 'currency' } },
        'D5': { raw: '61000', format: { align: 'right', type: 'currency' } },
        'E5': { raw: '75000', format: { align: 'right', type: 'currency' } },
        'F5': { raw: '=SUM(B5:E5)', format: { bold: true, align: 'right', type: 'currency' } },

        'A6': { raw: 'Total Gross Revenue', format: { bold: true, bg: '#eff6ff' } },
        'B6': { raw: '=B4+B5', format: { bold: true, bg: '#eff6ff', align: 'right', type: 'currency' } },
        'C6': { raw: '=C4+C5', format: { bold: true, bg: '#eff6ff', align: 'right', type: 'currency' } },
        'D6': { raw: '=D4+D5', format: { bold: true, bg: '#eff6ff', align: 'right', type: 'currency' } },
        'E6': { raw: '=E4+E5', format: { bold: true, bg: '#eff6ff', align: 'right', type: 'currency' } },
        'F6': { raw: '=SUM(B6:E6)', format: { bold: true, bg: '#dbeafe', align: 'right', type: 'currency' } },

        'A8': { raw: 'Cost of Goods Sold (COGS)', format: { bold: true, bg: '#f1f5f9' } },
        'A9': { raw: 'Cloud Hosting & Infra', format: { bold: false } },
        'B9': { raw: '24000', format: { align: 'right', type: 'currency' } },
        'C9': { raw: '26500', format: { align: 'right', type: 'currency' } },
        'D9': { raw: '29000', format: { align: 'right', type: 'currency' } },
        'E9': { raw: '33000', format: { align: 'right', type: 'currency' } },
        'F9': { raw: '=SUM(B9:E9)', format: { bold: true, align: 'right', type: 'currency' } },

        'A11': { raw: 'Gross Profit', format: { bold: true, bg: '#ecfdf5' } },
        'B11': { raw: '=B6-B9', format: { bold: true, bg: '#ecfdf5', align: 'right', type: 'currency' } },
        'C11': { raw: '=C6-C9', format: { bold: true, bg: '#ecfdf5', align: 'right', type: 'currency' } },
        'D11': { raw: '=D6-D9', format: { bold: true, bg: '#ecfdf5', align: 'right', type: 'currency' } },
        'E11': { raw: '=E6-E9', format: { bold: true, bg: '#ecfdf5', align: 'right', type: 'currency' } },
        'F11': { raw: '=SUM(B11:E11)', format: { bold: true, bg: '#d1fae5', align: 'right', type: 'currency' } }
      },
      'sheet-2': {
        'A1': { raw: 'Department Expenses', format: { bold: true } },
        'A2': { raw: 'Engineering', format: {} },
        'B2': { raw: '85000', format: { align: 'right', type: 'currency' } },
        'A3': { raw: 'Sales & Marketing', format: {} },
        'B3': { raw: '42000', format: { align: 'right', type: 'currency' } },
        'A4': { raw: 'Product & Design', format: {} },
        'B4': { raw: '31000', format: { align: 'right', type: 'currency' } },
        'A5': { raw: 'Total Spend', format: { bold: true } },
        'B5': { raw: '=SUM(B2:B4)', format: { bold: true, align: 'right', type: 'currency' } }
      }
    };
  });

  const [selectedCell, setSelectedCell] = useState('B4');
  const [editingCell, setEditingCell] = useState(null);
  const [formulaInputValue, setFormulaInputValue] = useState('');
  const [showChartModal, setShowChartModal] = useState(false);
  const [chartType, setChartType] = useState('bar');
  const [savedNotification, setSavedNotification] = useState(false);

  const fileInputRef = useRef(null);
  const editInputRef = useRef(null);
  const gridContainerRef = useRef(null);

  const currentSheetData = dataBySheet[activeSheetId] || {};

  // Is the user actively writing or editing a formula?
  const isFormulaMode = useMemo(() => {
    return formulaInputValue.startsWith('=') && (editingCell !== null || document.activeElement?.id === 'formula-bar-input');
  }, [formulaInputValue, editingCell]);

  // Cells referenced in the current active formula for colored visual highlights
  const referencedCells = useMemo(() => {
    if (!formulaInputValue || !formulaInputValue.startsWith('=')) return [];
    const matches = formulaInputValue.toUpperCase().match(/[A-Z]+[0-9]+/g);
    if (!matches) return [];

    const rangeMatches = formulaInputValue.toUpperCase().match(/([A-Z]+[0-9]+):([A-Z]+[0-9]+)/g);
    let all = [...matches];
    if (rangeMatches) {
      rangeMatches.forEach(rng => {
        all.push(...expandRange(rng));
      });
    }
    return [...new Set(all)];
  }, [formulaInputValue]);

  // Compute all cell formulas reactively
  const computedSheetData = useMemo(() => {
    const rawData = currentSheetData;
    const computed = {};

    // Pass 1: non-formulas
    Object.keys(rawData).forEach(key => {
      const cell = rawData[key];
      if (!cell?.raw?.startsWith('=')) {
        computed[key] = { ...cell, computed: cell.raw };
      }
    });

    // Pass 2: formulas
    Object.keys(rawData).forEach(key => {
      const cell = rawData[key];
      if (cell?.raw?.startsWith('=')) {
        const val = evaluateFormula(cell.raw, computed);
        computed[key] = { ...cell, computed: val };
      }
    });

    return computed;
  }, [currentSheetData]);

  // Keep formula bar in sync with selected cell when not editing
  useEffect(() => {
    if (!editingCell) {
      const raw = currentSheetData[selectedCell]?.raw || '';
      setFormulaInputValue(raw);
    }
  }, [selectedCell, activeSheetId, currentSheetData, editingCell]);

  const updateCell = useCallback((cellId, rawVal, extraFormat = null) => {
    setDataBySheet(prev => {
      const sheet = prev[activeSheetId] || {};
      const currentCell = sheet[cellId] || {};
      const newFormat = extraFormat ? { ...currentCell.format, ...extraFormat } : currentCell.format;
      return {
        ...prev,
        [activeSheetId]: {
          ...sheet,
          [cellId]: {
            ...currentCell,
            raw: rawVal,
            format: newFormat
          }
        }
      };
    });
  }, [activeSheetId]);

  const handleFormatChange = (key, value) => {
    if (!selectedCell) return;
    setDataBySheet(prev => {
      const sheet = prev[activeSheetId] || {};
      const cell = sheet[selectedCell] || { raw: '' };
      return {
        ...prev,
        [activeSheetId]: {
          ...sheet,
          [selectedCell]: {
            ...cell,
            format: {
              ...(cell.format || {}),
              [key]: value
            }
          }
        }
      };
    });
  };

  const formatDisplayValue = (val, format = {}) => {
    if (val === undefined || val === null || val === '') return '';
    if (typeof val === 'number' || (!isNaN(Number(val)) && val !== '')) {
      const num = Number(val);
      if (format.type === 'currency') {
        return `$${num.toLocaleString('en-US', { minimumFractionDigits: 0, maximumFractionDigits: 2 })}`;
      }
      if (format.type === 'percent') {
        return `${(num * 100).toFixed(1)}%`;
      }
      return num.toLocaleString('en-US');
    }
    return val;
  };

  // CELL CLICK HANDLER (supports cell reference insertion in formula mode)
  const handleCellClick = (cellId, e) => {
    if (isFormulaMode) {
      if (e) {
        e.preventDefault();
        e.stopPropagation();
      }

      // Append or substitute cell reference into the active formula
      const trimmed = formulaInputValue.trim();
      let nextFormula = formulaInputValue;

      if (trimmed === '=') {
        nextFormula = `=${cellId}`;
      } else if (/[+\-*/,(]$/.test(trimmed)) {
        nextFormula = `${formulaInputValue}${cellId}`;
      } else if (/:\s*$/.test(trimmed)) {
        nextFormula = `${formulaInputValue}${cellId}`;
      } else {
        // If it ended with another cell or operand without operator, append with '+'
        nextFormula = `${formulaInputValue}+${cellId}`;
      }

      setFormulaInputValue(nextFormula);
      const targetCell = editingCell || selectedCell;
      updateCell(targetCell, nextFormula);

      // Keep focus on the active input
      if (editInputRef.current) {
        editInputRef.current.value = nextFormula;
        editInputRef.current.focus();
      }
      return;
    }

    // Normal mode: select cell
    if (editingCell && editingCell !== cellId) {
      setEditingCell(null);
    }
    setSelectedCell(cellId);
  };

  // DIRECT TYPING & KEYBOARD NAVIGATION HANDLER
  useEffect(() => {
    const handleGlobalKeyDown = (e) => {
      // Do not intercept if user is in an external modal or text input outside table
      if (e.target.id === 'formula-bar-input') return;
      if (e.target.tagName === 'INPUT' && e.target !== editInputRef.current) return;
      if (e.target.tagName === 'TEXTAREA') return;

      const coord = parseCellCoord(selectedCell);
      if (!coord) return;

      // 1. If currently inside cell editor input:
      if (editingCell) {
        if (e.key === 'Enter') {
          e.preventDefault();
          const finalVal = editInputRef.current?.value ?? formulaInputValue;
          updateCell(editingCell, finalVal);
          setEditingCell(null);

          // Move down
          if (coord.row < DEFAULT_ROWS - 1) {
            setSelectedCell(`${colIndexToLetter(coord.col)}${coord.row + 2}`);
          }
        } else if (e.key === 'Tab') {
          e.preventDefault();
          const finalVal = editInputRef.current?.value ?? formulaInputValue;
          updateCell(editingCell, finalVal);
          setEditingCell(null);

          // Move right
          if (coord.col < DEFAULT_COLS - 1) {
            setSelectedCell(`${colIndexToLetter(coord.col + 1)}${coord.row + 1}`);
          }
        } else if (e.key === 'Escape') {
          e.preventDefault();
          setEditingCell(null);
          setFormulaInputValue(currentSheetData[selectedCell]?.raw || '');
        }
        return;
      }

      // 2. Navigation without edit mode:
      if (e.key === 'ArrowDown' || (e.key === 'Enter' && !e.shiftKey)) {
        e.preventDefault();
        if (coord.row < DEFAULT_ROWS - 1) {
          setSelectedCell(`${colIndexToLetter(coord.col)}${coord.row + 2}`);
        }
      } else if (e.key === 'ArrowUp' || (e.key === 'Enter' && e.shiftKey)) {
        e.preventDefault();
        if (coord.row > 0) {
          setSelectedCell(`${colIndexToLetter(coord.col)}${coord.row}`);
        }
      } else if (e.key === 'ArrowRight' || (e.key === 'Tab' && !e.shiftKey)) {
        e.preventDefault();
        if (coord.col < DEFAULT_COLS - 1) {
          setSelectedCell(`${colIndexToLetter(coord.col + 1)}${coord.row + 1}`);
        }
      } else if (e.key === 'ArrowLeft' || (e.key === 'Tab' && e.shiftKey)) {
        e.preventDefault();
        if (coord.col > 0) {
          setSelectedCell(`${colIndexToLetter(coord.col - 1)}${coord.row + 1}`);
        }
      } else if (e.key === 'Delete' || e.key === 'Backspace') {
        e.preventDefault();
        updateCell(selectedCell, '');
        setFormulaInputValue('');
      } else if (e.key.length === 1 && !e.ctrlKey && !e.metaKey && !e.altKey) {
        // DIRECT TYPING: Start typing immediately into the selected cell!
        e.preventDefault();
        setEditingCell(selectedCell);
        setFormulaInputValue(e.key);
        updateCell(selectedCell, e.key);
      }
    };

    window.addEventListener('keydown', handleGlobalKeyDown);
    return () => window.removeEventListener('keydown', handleGlobalKeyDown);
  }, [selectedCell, editingCell, formulaInputValue, currentSheetData, updateCell]);

  const handleSave = () => {
    const project = {
      id: activeProject?.id || `sheet-${Date.now()}`,
      title: sheetTitle,
      appId: 'excel',
      data: { dataBySheet, sheets }
    };
    if (onSaveProject) onSaveProject(project);
    setSavedNotification(true);
    setTimeout(() => setSavedNotification(false), 2000);
  };

  const handleExportCSV = () => {
    let csv = '';
    for (let r = 0; r < DEFAULT_ROWS; r++) {
      const rowVals = [];
      for (let c = 0; c < DEFAULT_COLS; c++) {
        const id = `${colIndexToLetter(c)}${r + 1}`;
        const val = computedSheetData[id]?.computed || computedSheetData[id]?.raw || '';
        const escaped = `"${String(val).replace(/"/g, '""')}"`;
        rowVals.push(escaped);
      }
      csv += rowVals.join(',') + '\n';
    }
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `${sheetTitle.toLowerCase().replace(/\s+/g, '-')}.csv`;
    a.click();
    URL.revokeObjectURL(url);
  };

  const handleImportCSV = (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = (event) => {
      const text = event.target?.result;
      if (typeof text !== 'string') return;
      const lines = text.split('\n');
      const newSheetData = {};
      lines.forEach((line, r) => {
        if (!line.trim()) return;
        const cols = line.split(',');
        cols.forEach((colVal, c) => {
          const cleanVal = colVal.replace(/^"|"$/g, '').trim();
          if (cleanVal) {
            const cellId = `${colIndexToLetter(c)}${r + 1}`;
            newSheetData[cellId] = { raw: cleanVal };
          }
        });
      });
      setDataBySheet(prev => ({
        ...prev,
        [activeSheetId]: newSheetData
      }));
    };
    reader.readAsText(file);
  };

  // Chart data extraction
  const chartPoints = useMemo(() => {
    const points = [];
    const quarters = ['B', 'C', 'D', 'E'];
    quarters.forEach((colLetter, idx) => {
      const label = computedSheetData[`${colLetter}3`]?.computed || `Q${idx + 1}`;
      const revVal = Number(computedSheetData[`${colLetter}6`]?.computed || 0);
      const profitVal = Number(computedSheetData[`${colLetter}11`]?.computed || 0);
      points.push({ label, revenue: revVal, profit: profitVal });
    });
    return points;
  }, [computedSheetData]);

  return (
    <div className="flex flex-col h-full bg-slate-100 dark:bg-slate-900 text-slate-800 dark:text-slate-100 select-none">
      {/* Top Application Bar */}
      <div className="flex items-center justify-between px-4 py-2 bg-white dark:bg-slate-800 border-b border-slate-200 dark:border-slate-700 shadow-sm">
        <div className="flex items-center gap-3">
          <div className="w-9 h-9 rounded-lg bg-emerald-600 flex items-center justify-center text-white shadow-sm shadow-emerald-500/30">
            <FileSpreadsheet className="w-5 h-5" />
          </div>
          <div>
            <input
              type="text"
              value={sheetTitle}
              onChange={(e) => setSheetTitle(e.target.value)}
              className="font-semibold text-slate-800 dark:text-slate-100 bg-transparent hover:bg-slate-100 dark:hover:bg-slate-700 px-2 py-0.5 rounded outline-none border border-transparent focus:border-emerald-500 transition-colors"
            />
            <div className="text-xs text-slate-500 px-2 flex items-center gap-2">
              <span>LiteSheet • Excel Architecture</span>
              <span>•</span>
              <span className="text-emerald-600 dark:text-emerald-400 font-medium">Direct Typing & Click-to-Ref Enabled</span>
            </div>
          </div>
        </div>

        <div className="flex items-center gap-2">
          {savedNotification && (
            <span className="text-xs text-emerald-600 dark:text-emerald-400 font-medium px-2 py-1 bg-emerald-50 dark:bg-emerald-950/40 rounded border border-emerald-200 dark:border-emerald-800 animate-fade-in">
              Saved!
            </span>
          )}
          <button
            onClick={handleSave}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-emerald-600 hover:bg-emerald-700 text-white rounded-md text-sm font-medium shadow-sm transition-colors"
          >
            <Save className="w-4 h-4" /> Save
          </button>

          <button
            onClick={() => setShowChartModal(true)}
            className="flex items-center gap-1.5 px-2.5 py-1.5 bg-blue-50 text-blue-700 hover:bg-blue-100 dark:bg-blue-900/40 dark:text-blue-300 rounded-md text-sm font-medium transition-colors"
          >
            <BarChart2 className="w-4 h-4" /> Visual Charts
          </button>

          <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

          <button
            onClick={handleExportCSV}
            title="Download CSV"
            className="flex items-center gap-1.5 px-2.5 py-1.5 bg-slate-100 hover:bg-slate-200 dark:bg-slate-700 dark:hover:bg-slate-600 rounded-md text-sm text-slate-700 dark:text-slate-200 transition-colors"
          >
            <Download className="w-4 h-4" /> Export CSV
          </button>

          <label className="flex items-center gap-1.5 px-2.5 py-1.5 bg-slate-100 hover:bg-slate-200 dark:bg-slate-700 dark:hover:bg-slate-600 rounded-md text-sm text-slate-700 dark:text-slate-200 cursor-pointer transition-colors">
            <Upload className="w-4 h-4" /> Import CSV
            <input
              type="file"
              accept=".csv"
              ref={fileInputRef}
              onChange={handleImportCSV}
              className="hidden"
            />
          </label>
        </div>
      </div>

      {/* Formatting & Style Toolbar */}
      <div className="flex flex-wrap items-center gap-1 px-4 py-1.5 bg-slate-50 dark:bg-slate-800/90 border-b border-slate-200 dark:border-slate-700 text-slate-700 dark:text-slate-300 text-xs">
        <button
          onClick={() => handleFormatChange('bold', !currentSheetData[selectedCell]?.format?.bold)}
          className={`p-1.5 rounded ${currentSheetData[selectedCell]?.format?.bold ? 'bg-emerald-100 text-emerald-800 dark:bg-emerald-900/60 dark:text-emerald-300 font-bold' : 'hover:bg-slate-200 dark:hover:bg-slate-700'}`}
          title="Bold (Ctrl+B)"
        >
          <Bold className="w-4 h-4" />
        </button>
        <button
          onClick={() => handleFormatChange('italic', !currentSheetData[selectedCell]?.format?.italic)}
          className={`p-1.5 rounded ${currentSheetData[selectedCell]?.format?.italic ? 'bg-emerald-100 text-emerald-800 dark:bg-emerald-900/60 dark:text-emerald-300' : 'hover:bg-slate-200 dark:hover:bg-slate-700'}`}
          title="Italic (Ctrl+I)"
        >
          <Italic className="w-4 h-4" />
        </button>
        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        <button
          onClick={() => handleFormatChange('align', 'left')}
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
          title="Align Left"
        >
          <AlignLeft className="w-4 h-4" />
        </button>
        <button
          onClick={() => handleFormatChange('align', 'center')}
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
          title="Align Center"
        >
          <AlignCenter className="w-4 h-4" />
        </button>
        <button
          onClick={() => handleFormatChange('align', 'right')}
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
          title="Align Right"
        >
          <AlignRight className="w-4 h-4" />
        </button>
        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        <button
          onClick={() => handleFormatChange('type', currentSheetData[selectedCell]?.format?.type === 'currency' ? null : 'currency')}
          className={`flex items-center gap-1 px-2 py-1 rounded ${currentSheetData[selectedCell]?.format?.type === 'currency' ? 'bg-emerald-100 text-emerald-800 dark:bg-emerald-900/60 dark:text-emerald-300 font-bold' : 'hover:bg-slate-200 dark:hover:bg-slate-700'}`}
          title="Format as Currency ($)"
        >
          <DollarSign className="w-3.5 h-3.5" /> Currency
        </button>

        <button
          onClick={() => handleFormatChange('type', currentSheetData[selectedCell]?.format?.type === 'percent' ? null : 'percent')}
          className={`flex items-center gap-1 px-2 py-1 rounded ${currentSheetData[selectedCell]?.format?.type === 'percent' ? 'bg-emerald-100 text-emerald-800 dark:bg-emerald-900/60 dark:text-emerald-300 font-bold' : 'hover:bg-slate-200 dark:hover:bg-slate-700'}`}
          title="Format as Percentage (%)"
        >
          <Percent className="w-3.5 h-3.5" /> Percent
        </button>

        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        <label className="flex items-center gap-1 cursor-pointer px-2 py-1 rounded hover:bg-slate-200 dark:hover:bg-slate-700">
          <span className="text-xs">Cell Fill</span>
          <input
            type="color"
            onChange={(e) => handleFormatChange('bg', e.target.value)}
            className="w-4 h-4 rounded cursor-pointer"
          />
        </label>
        <label className="flex items-center gap-1 cursor-pointer px-2 py-1 rounded hover:bg-slate-200 dark:hover:bg-slate-700">
          <span className="text-xs">Text Color</span>
          <input
            type="color"
            onChange={(e) => handleFormatChange('color', e.target.value)}
            className="w-4 h-4 rounded cursor-pointer"
          />
        </label>

        <div className="ml-auto text-xs text-slate-400 flex items-center gap-2">
          {isFormulaMode && (
            <span className="text-blue-600 dark:text-blue-400 font-medium animate-pulse flex items-center gap-1">
              <span className="w-2 h-2 rounded-full bg-blue-500" /> Click any cell to add reference
            </span>
          )}
          <span>Formulas: =SUM(B4:E4), =B4+B5, =IF(B4&gt;100000,"Target Met","Pending")</span>
        </div>
      </div>

      {/* Formula Bar */}
      <div className="flex items-center gap-2 px-4 py-1.5 bg-white dark:bg-slate-800 border-b border-slate-200 dark:border-slate-700 text-xs">
        <div className="font-mono font-bold bg-slate-100 dark:bg-slate-700 text-slate-700 dark:text-slate-200 px-3 py-1 rounded border border-slate-300 dark:border-slate-600 min-w-[50px] text-center">
          {selectedCell}
        </div>
        <div className="text-slate-400 font-serif italic text-sm select-none">fx</div>
        <input
          id="formula-bar-input"
          type="text"
          value={formulaInputValue}
          onChange={(e) => {
            setFormulaInputValue(e.target.value);
            updateCell(selectedCell, e.target.value);
          }}
          onKeyDown={(e) => {
            if (e.key === 'Enter') {
              e.preventDefault();
              e.currentTarget.blur();
              // Move down
              const coord = parseCellCoord(selectedCell);
              if (coord && coord.row < DEFAULT_ROWS - 1) {
                setSelectedCell(`${colIndexToLetter(coord.col)}${coord.row + 2}`);
              }
            }
          }}
          placeholder="Type directly or start with = to reference cells by clicking (e.g. =B4+B5)"
          className="flex-1 font-mono px-3 py-1 bg-slate-50 dark:bg-slate-700/60 border border-slate-200 dark:border-slate-600 rounded outline-none focus:border-emerald-500 focus:bg-white dark:focus:bg-slate-700 transition-colors"
        />
      </div>

      {/* SpreadSheet Grid */}
      <div
        ref={gridContainerRef}
        tabIndex={0}
        className="flex-1 overflow-auto bg-slate-100 dark:bg-slate-900 select-none outline-none"
      >
        <div className="inline-block min-w-full">
          <table className="border-collapse table-fixed w-full">
            <thead>
              <tr className="bg-slate-200 dark:bg-slate-800 text-slate-600 dark:text-slate-400 text-xs sticky top-0 z-10">
                <th className="w-12 border border-slate-300 dark:border-slate-700 p-1 text-center font-normal bg-slate-200 dark:bg-slate-800 sticky left-0 z-20">
                  #
                </th>
                {Array.from({ length: DEFAULT_COLS }).map((_, c) => (
                  <th
                    key={c}
                    className="w-32 border border-slate-300 dark:border-slate-700 p-1 font-medium text-center"
                  >
                    {colIndexToLetter(c)}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {Array.from({ length: DEFAULT_ROWS }).map((_, r) => (
                <tr key={r} className="hover:bg-slate-50/50 dark:hover:bg-slate-800/50">
                  {/* Row number header */}
                  <td className="w-12 border border-slate-300 dark:border-slate-700 bg-slate-200 dark:bg-slate-800 text-slate-500 dark:text-slate-400 font-mono text-xs text-center sticky left-0 z-10">
                    {r + 1}
                  </td>
                  {/* Cells */}
                  {Array.from({ length: DEFAULT_COLS }).map((_, c) => {
                    const cellId = `${colIndexToLetter(c)}${r + 1}`;
                    const cell = computedSheetData[cellId] || {};
                    const isSelected = selectedCell === cellId;
                    const isEditing = editingCell === cellId;
                    const isReferenced = referencedCells.includes(cellId) && isFormulaMode;
                    const format = cell.format || {};
                    const displayVal = formatDisplayValue(cell.computed !== undefined ? cell.computed : cell.raw, format);

                    return (
                      <td
                        key={c}
                        onMouseDown={(e) => {
                          if (isFormulaMode) {
                            // Prevent input blur so formula keeps building
                            e.preventDefault();
                            handleCellClick(cellId, e);
                          }
                        }}
                        onClick={(e) => {
                          if (!isFormulaMode) {
                            handleCellClick(cellId, e);
                          }
                        }}
                        onDoubleClick={() => {
                          setEditingCell(cellId);
                          setFormulaInputValue(cell.raw || '');
                        }}
                        className={`h-7 px-2 border border-slate-200 dark:border-slate-700 text-xs truncate cursor-cell transition-all relative ${
                          isSelected && !isEditing
                            ? 'outline outline-2 outline-emerald-600 bg-emerald-50/30 dark:bg-emerald-950/20 z-10'
                            : ''
                        } ${
                          isReferenced
                            ? 'outline outline-2 outline-dashed outline-blue-500 bg-blue-50/40 dark:bg-blue-900/30 z-20'
                            : ''
                        }`}
                        style={{
                          backgroundColor: format.bg || undefined,
                          color: format.color || undefined,
                          fontWeight: format.bold ? 'bold' : 'normal',
                          fontStyle: format.italic ? 'italic' : 'normal',
                          textAlign: format.align || 'left'
                        }}
                      >
                        {isEditing ? (
                          <input
                            ref={editInputRef}
                            type="text"
                            autoFocus
                            value={formulaInputValue}
                            onChange={(e) => {
                              setFormulaInputValue(e.target.value);
                              updateCell(cellId, e.target.value);
                            }}
                            onBlur={() => {
                              if (!isFormulaMode) {
                                setEditingCell(null);
                              }
                            }}
                            className="w-full h-full bg-white dark:bg-slate-800 outline-none p-0 border-0 font-mono text-xs text-slate-900 dark:text-slate-100"
                          />
                        ) : (
                          displayVal
                        )}
                      </td>
                    );
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>

      {/* Sheets Navigation Bar */}
      <div className="flex items-center justify-between px-3 py-1.5 bg-white dark:bg-slate-800 border-t border-slate-200 dark:border-slate-700 text-xs">
        <div className="flex items-center gap-1">
          {sheets.map(sheet => (
            <button
              key={sheet.id}
              onClick={() => setActiveSheetId(sheet.id)}
              className={`px-3 py-1 rounded font-medium transition-colors ${
                activeSheetId === sheet.id
                  ? 'bg-emerald-100 text-emerald-800 dark:bg-emerald-900/60 dark:text-emerald-300 border-b-2 border-emerald-600'
                  : 'hover:bg-slate-100 dark:hover:bg-slate-700 text-slate-600 dark:text-slate-400'
              }`}
            >
              {sheet.name}
            </button>
          ))}
          <button
            onClick={() => {
              const newId = `sheet-${Date.now()}`;
              setSheets([...sheets, { id: newId, name: `Sheet ${sheets.length + 1}` }]);
              setActiveSheetId(newId);
            }}
            className="p-1 rounded hover:bg-slate-100 dark:hover:bg-slate-700 text-slate-500"
            title="Add Sheet"
          >
            <Plus className="w-4 h-4" />
          </button>
        </div>

        <div className="flex items-center gap-4 text-xs text-slate-500 font-mono">
          <span>Active Cell: <strong>{selectedCell}</strong></span>
          <span>Raw: <strong>{currentSheetData[selectedCell]?.raw || ''}</strong></span>
          <span>Computed: <strong>{computedSheetData[selectedCell]?.computed ?? ''}</strong></span>
        </div>
      </div>

      {/* Interactive Charts Modal */}
      {showChartModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-sm p-4">
          <div className="bg-white dark:bg-slate-800 rounded-xl max-w-2xl w-full shadow-2xl border border-slate-200 dark:border-slate-700 overflow-hidden flex flex-col">
            <div className="flex items-center justify-between p-4 border-b border-slate-200 dark:border-slate-700">
              <div className="flex items-center gap-2">
                <BarChart2 className="w-5 h-5 text-emerald-600" />
                <h3 className="font-semibold text-slate-900 dark:text-slate-100">Live Data Chart</h3>
              </div>
              <div className="flex items-center gap-2">
                <button
                  onClick={() => setChartType('bar')}
                  className={`px-2.5 py-1 text-xs rounded ${chartType === 'bar' ? 'bg-emerald-600 text-white' : 'bg-slate-100 dark:bg-slate-700'}`}
                >
                  Bar
                </button>
                <button
                  onClick={() => setChartType('line')}
                  className={`px-2.5 py-1 text-xs rounded ${chartType === 'line' ? 'bg-emerald-600 text-white' : 'bg-slate-100 dark:bg-slate-700'}`}
                >
                  Line
                </button>
                <button
                  onClick={() => setShowChartModal(false)}
                  className="text-slate-400 hover:text-slate-600 text-lg px-2"
                >
                  &times;
                </button>
              </div>
            </div>

            <div className="p-6 flex flex-col items-center">
              <div className="w-full h-64 bg-slate-50 dark:bg-slate-900/60 rounded-lg p-4 border border-slate-200 dark:border-slate-700 flex items-end justify-around gap-6">
                {chartPoints.map((pt, i) => {
                  const maxVal = 300000;
                  const revHeight = Math.min(100, (pt.revenue / maxVal) * 100);
                  const profHeight = Math.min(100, (pt.profit / maxVal) * 100);

                  return (
                    <div key={i} className="flex-1 flex flex-col items-center h-full justify-end gap-2">
                      <div className="w-full flex items-end justify-center gap-2 h-44">
                        <div
                          className="w-7 bg-blue-500 rounded-t transition-all hover:bg-blue-600 relative group"
                          style={{ height: `${revHeight}%` }}
                        >
                          <span className="absolute -top-7 left-1/2 -translate-x-1/2 bg-slate-800 text-white text-[10px] px-1 rounded opacity-0 group-hover:opacity-100 transition-opacity">
                            ${pt.revenue.toLocaleString()}
                          </span>
                        </div>
                        <div
                          className="w-7 bg-emerald-500 rounded-t transition-all hover:bg-emerald-600 relative group"
                          style={{ height: `${profHeight}%` }}
                        >
                          <span className="absolute -top-7 left-1/2 -translate-x-1/2 bg-slate-800 text-white text-[10px] px-1 rounded opacity-0 group-hover:opacity-100 transition-opacity">
                            ${pt.profit.toLocaleString()}
                          </span>
                        </div>
                      </div>
                      <div className="text-xs font-medium text-slate-600 dark:text-slate-400">{pt.label}</div>
                    </div>
                  );
                })}
              </div>

              <div className="flex items-center gap-6 mt-4 text-xs">
                <div className="flex items-center gap-2">
                  <span className="w-3 h-3 bg-blue-500 rounded-sm" />
                  <span className="text-slate-600 dark:text-slate-300">Gross Revenue</span>
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-3 h-3 bg-emerald-500 rounded-sm" />
                  <span className="text-slate-600 dark:text-slate-300">Gross Profit</span>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
