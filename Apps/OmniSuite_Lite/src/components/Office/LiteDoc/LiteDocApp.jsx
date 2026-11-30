import React, { useState, useRef, useEffect } from 'react';
import {
  Bold, Italic, Underline, Strikethrough, AlignLeft, AlignCenter,
  AlignRight, AlignJustify, List, ListOrdered, Table, Image,
  Download, Printer, Search, Undo, Redo, FileText, CheckSquare,
  Type, Heading1, Heading2, Heading3, Highlighter, Palette,
  Minus, Plus, ZoomIn, ZoomOut, Save, Share2, Sparkles,
  Sigma, ChevronDown, FileCode
} from 'lucide-react';
import { TEMPLATES, renderLatexHtml } from '../../../utils/storage';
import LatexModal from './LatexModal';

export default function LiteDocApp({ activeProject, onSaveProject }) {
  const [docTitle, setDocTitle] = useState(activeProject?.title || 'Scientific Research Paper (LaTeX)');
  const [zoom, setZoom] = useState(100);
  const [wordCount, setWordCount] = useState(0);
  const [charCount, setCharCount] = useState(0);
  const [readingTime, setReadingTime] = useState(1);
  const [showFindReplace, setShowFindReplace] = useState(false);
  const [findText, setFindText] = useState('');
  const [replaceText, setReplaceText] = useState('');
  const [paperFormat, setPaperFormat] = useState('letter'); // letter or a4
  const [savedNotification, setSavedNotification] = useState(false);

  // LaTeX Modal States
  const [showLatexModal, setShowLatexModal] = useState(false);
  const [editingLatex, setEditingLatex] = useState('');
  const [editingIsBlock, setEditingIsBlock] = useState(true);
  const editingElementRef = useRef(null);

  const editorRef = useRef(null);

  useEffect(() => {
    if (editorRef.current) {
      if (activeProject?.data?.html) {
        editorRef.current.innerHTML = activeProject.data.html;
      } else {
        // Default to the rich Scientific Research Paper with LaTeX
        editorRef.current.innerHTML = TEMPLATES.word[0].content;
      }
      updateStats();
    }
  }, [activeProject]);

  const updateStats = () => {
    if (!editorRef.current) return;
    const text = editorRef.current.innerText || '';
    const words = text.trim() ? text.trim().split(/\s+/).length : 0;
    setWordCount(words);
    setCharCount(text.length);
    setReadingTime(Math.max(1, Math.ceil(words / 200)));
  };

  const executeCommand = (command, value = null) => {
    document.execCommand(command, false, value);
    if (editorRef.current) {
      editorRef.current.focus();
      updateStats();
    }
  };

  const insertTable = () => {
    const tableHtml = `
      <table style="width:100%; border-collapse:collapse; margin:14px 0; border:1px solid #cbd5e1;">
        <thead>
          <tr style="background:#f8fafc;">
            <th style="border:1px solid #cbd5e1; padding:8px 12px; text-align:left;">Parameter</th>
            <th style="border:1px solid #cbd5e1; padding:8px 12px; text-align:left;">Empirical Value</th>
            <th style="border:1px solid #cbd5e1; padding:8px 12px; text-align:left;">Confidence Interval</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td style="border:1px solid #cbd5e1; padding:8px 12px;">Step Size (&alpha;)</td>
            <td style="border:1px solid #cbd5e1; padding:8px 12px;">0.0124</td>
            <td style="border:1px solid #cbd5e1; padding:8px 12px;">99.4%</td>
          </tr>
          <tr>
            <td style="border:1px solid #cbd5e1; padding:8px 12px;">Decay Rate (&lambda;)</td>
            <td style="border:1px solid #cbd5e1; padding:8px 12px;">0.985</td>
            <td style="border:1px solid #cbd5e1; padding:8px 12px;">98.9%</td>
          </tr>
        </tbody>
      </table>
      <p></p>
    `;
    executeCommand('insertHTML', tableHtml);
  };

  const insertImage = () => {
    const url = prompt('Enter image URL (or paste image directly into document):', 'https://images.unsplash.com/photo-1635070041078-e363dbe005cb?w=800&auto=format&fit=crop&q=80');
    if (url) {
      executeCommand('insertImage', url);
    }
  };

  // Open LaTeX Modal for a fresh formula
  const openNewLatexModal = () => {
    editingElementRef.current = null;
    setEditingLatex('\\int_{-\\infty}^{\\infty} e^{-x^2} dx = \\sqrt{\\pi}');
    setEditingIsBlock(true);
    setShowLatexModal(true);
  };

  // Handle clicking on an existing equation inside the document to edit it
  const handleEditorClick = (e) => {
    const equationTarget = e.target.closest('.latex-equation');
    if (equationTarget) {
      e.preventDefault();
      e.stopPropagation();
      const rawCode = decodeURIComponent(equationTarget.getAttribute('data-latex') || '');
      const isBlockVal = equationTarget.getAttribute('data-block') !== 'false';
      editingElementRef.current = equationTarget;
      setEditingLatex(rawCode);
      setEditingIsBlock(isBlockVal);
      setShowLatexModal(true);
    }
  };

  // Apply or update LaTeX in document
  const handleInsertLatex = (latexCode, isBlock) => {
    const compiledHtml = renderLatexHtml(latexCode, isBlock);

    if (editingElementRef.current) {
      // Replace existing equation in place
      const tempDiv = document.createElement('div');
      tempDiv.innerHTML = compiledHtml;
      const newEl = tempDiv.firstChild;
      if (editingElementRef.current.parentNode) {
        editingElementRef.current.parentNode.replaceChild(newEl, editingElementRef.current);
      }
      editingElementRef.current = null;
    } else {
      // Insert new at cursor
      executeCommand('insertHTML', `${compiledHtml}&nbsp;`);
    }
    updateStats();
  };

  const handleApplyTemplate = (template) => {
    if (!editorRef.current) return;
    editorRef.current.innerHTML = template.content;
    setDocTitle(template.title);
    updateStats();
  };

  const handleSave = () => {
    if (!editorRef.current) return;
    const html = editorRef.current.innerHTML;
    const project = {
      id: activeProject?.id || `doc-${Date.now()}`,
      title: docTitle,
      appId: 'word',
      data: { html }
    };
    if (onSaveProject) {
      onSaveProject(project);
    }
    setSavedNotification(true);
    setTimeout(() => setSavedNotification(false), 2000);
  };

  const handlePrintPDF = () => {
    window.print();
  };

  const handleExportMarkdown = () => {
    if (!editorRef.current) return;
    let content = editorRef.current.innerHTML
      // Handle equations in markdown
      .replace(/<span[^>]*class="[^"]*latex-equation[^"]*"[^>]*data-latex="([^"]*)"[^>]*data-block="true"[^>]*>.*?<\/span>/gi, (_, code) => `\n$$\n${decodeURIComponent(code)}\n$$\n`)
      .replace(/<span[^>]*class="[^"]*latex-equation[^"]*"[^>]*data-latex="([^"]*)"[^>]*data-block="false"[^>]*>.*?<\/span>/gi, (_, code) => `$${decodeURIComponent(code)}$`)
      .replace(/<h1[^>]*>(.*?)<\/h1>/gi, '# $1\n\n')
      .replace(/<h2[^>]*>(.*?)<\/h2>/gi, '## $1\n\n')
      .replace(/<h3[^>]*>(.*?)<\/h3>/gi, '### $1\n\n')
      .replace(/<p[^>]*>(.*?)<\/p>/gi, '$1\n\n')
      .replace(/<strong[^>]*>(.*?)<\/strong>/gi, '**$1**')
      .replace(/<em[^>]*>(.*?)<\/em>/gi, '*$1*')
      .replace(/<li[^>]*>(.*?)<\/li>/gi, '- $1\n')
      .replace(/<br\s*[\/]?>/gi, '\n')
      .replace(/<[^>]+>/g, '');

    const blob = new Blob([content], { type: 'text/markdown;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `${docTitle.toLowerCase().replace(/\s+/g, '-')}.md`;
    a.click();
    URL.revokeObjectURL(url);
  };

  const handleExportHTML = () => {
    if (!editorRef.current) return;
    const fullHtml = `<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <title>${docTitle}</title>
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/katex@0.16.8/dist/katex.min.css">
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; line-height: 1.6; max-width: 820px; margin: 40px auto; padding: 20px; color: #1e293b; }
    table { width: 100%; border-collapse: collapse; margin: 16px 0; }
    th, td { border: 1px solid #cbd5e1; padding: 8px 12px; }
    th { background: #f8fafc; }
    img { max-width: 100%; height: auto; border-radius: 6px; }
    .latex-equation { display: inline-block; }
    .latex-block { display: block; text-align: center; margin: 16px 0; }
  </style>
</head>
<body>
${editorRef.current.innerHTML}
</body>
</html>`;
    const blob = new Blob([fullHtml], { type: 'text/html;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `${docTitle.toLowerCase().replace(/\s+/g, '-')}.html`;
    a.click();
    URL.revokeObjectURL(url);
  };

  const handleFindReplace = () => {
    if (!editorRef.current || !findText) return;
    const currentHtml = editorRef.current.innerHTML;
    const regex = new RegExp(findText, 'gi');
    const updated = currentHtml.replace(regex, replaceText);
    editorRef.current.innerHTML = updated;
    updateStats();
  };

  return (
    <div className="flex flex-col h-full bg-slate-100 dark:bg-slate-900 text-slate-800 dark:text-slate-100">
      {/* Top Application Bar */}
      <div className="flex items-center justify-between px-4 py-2 bg-white dark:bg-slate-800 border-b border-slate-200 dark:border-slate-700 shadow-sm print:hidden">
        <div className="flex items-center gap-3">
          <div className="w-9 h-9 rounded-lg bg-blue-600 flex items-center justify-center text-white shadow-sm shadow-blue-500/30">
            <FileText className="w-5 h-5" />
          </div>
          <div>
            <input
              type="text"
              value={docTitle}
              onChange={(e) => setDocTitle(e.target.value)}
              className="font-semibold text-slate-800 dark:text-slate-100 bg-transparent hover:bg-slate-100 dark:hover:bg-slate-700 px-2 py-0.5 rounded outline-none border border-transparent focus:border-blue-500 transition-colors"
            />
            <div className="text-xs text-slate-500 px-2 flex items-center gap-1.5">
              <span>LiteDoc</span>
              <span>•</span>
              <span className="text-blue-600 dark:text-blue-400 font-medium">LaTeX Math Enabled</span>
            </div>
          </div>
        </div>

        <div className="flex items-center gap-2">
          {/* Template Quick Switcher */}
          <select
            onChange={(e) => {
              const tmpl = TEMPLATES.word.find(t => t.id === e.target.value);
              if (tmpl) handleApplyTemplate(tmpl);
            }}
            className="bg-slate-100 dark:bg-slate-700 text-slate-700 dark:text-slate-200 border border-slate-200 dark:border-slate-600 rounded-md px-2 py-1.5 text-xs outline-none"
            defaultValue="doc-latex"
          >
            {TEMPLATES.word.map(t => (
              <option key={t.id} value={t.id}>{t.title}</option>
            ))}
          </select>

          {savedNotification && (
            <span className="text-xs text-emerald-600 dark:text-emerald-400 font-medium px-2 py-1 bg-emerald-50 dark:bg-emerald-950/40 rounded border border-emerald-200 dark:border-emerald-800 animate-fade-in">
              Saved!
            </span>
          )}

          <button
            onClick={handleSave}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-blue-600 hover:bg-blue-700 text-white rounded-md text-sm font-medium shadow-sm transition-colors"
          >
            <Save className="w-4 h-4" /> Save
          </button>

          <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

          <button
            onClick={handlePrintPDF}
            title="Print or Save as PDF"
            className="flex items-center gap-1.5 px-2.5 py-1.5 bg-slate-100 hover:bg-slate-200 dark:bg-slate-700 dark:hover:bg-slate-600 rounded-md text-sm text-slate-700 dark:text-slate-200 transition-colors"
          >
            <Printer className="w-4 h-4" /> PDF / Print
          </button>
          <button
            onClick={handleExportMarkdown}
            title="Export as Markdown with LaTeX math"
            className="flex items-center gap-1.5 px-2.5 py-1.5 bg-slate-100 hover:bg-slate-200 dark:bg-slate-700 dark:hover:bg-slate-600 rounded-md text-sm text-slate-700 dark:text-slate-200 transition-colors"
          >
            <Download className="w-4 h-4" /> .MD
          </button>
          <button
            onClick={handleExportHTML}
            title="Export as HTML"
            className="flex items-center gap-1.5 px-2.5 py-1.5 bg-slate-100 hover:bg-slate-200 dark:bg-slate-700 dark:hover:bg-slate-600 rounded-md text-sm text-slate-700 dark:text-slate-200 transition-colors"
          >
            <Download className="w-4 h-4" /> .HTML
          </button>
        </div>
      </div>

      {/* Ribbon Formatting Toolbar */}
      <div className="flex flex-wrap items-center gap-1 px-4 py-1.5 bg-slate-50 dark:bg-slate-800/90 border-b border-slate-200 dark:border-slate-700 text-slate-700 dark:text-slate-300 print:hidden text-xs">
        {/* Undo / Redo */}
        <button
          onClick={() => executeCommand('undo')}
          title="Undo (Ctrl+Z)"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <Undo className="w-4 h-4" />
        </button>
        <button
          onClick={() => executeCommand('redo')}
          title="Redo (Ctrl+Y)"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <Redo className="w-4 h-4" />
        </button>
        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        {/* Font Family */}
        <select
          onChange={(e) => executeCommand('fontName', e.target.value)}
          className="bg-white dark:bg-slate-700 border border-slate-300 dark:border-slate-600 rounded px-2 py-1 outline-none text-xs"
          defaultValue="Inter"
        >
          <option value="Inter">Inter (Sans)</option>
          <option value="Georgia">Georgia (Serif)</option>
          <option value="Courier New">Courier (Mono)</option>
          <option value="Arial">Arial</option>
          <option value="Playfair Display">Playfair</option>
        </select>

        {/* Font Size */}
        <select
          onChange={(e) => executeCommand('fontSize', e.target.value)}
          className="bg-white dark:bg-slate-700 border border-slate-300 dark:border-slate-600 rounded px-2 py-1 outline-none text-xs"
          defaultValue="3"
        >
          <option value="1">10 pt</option>
          <option value="2">12 pt</option>
          <option value="3">14 pt</option>
          <option value="4">18 pt</option>
          <option value="5">24 pt</option>
          <option value="6">32 pt</option>
        </select>
        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        {/* Headings */}
        <button
          onClick={() => executeCommand('formatBlock', '<h1>')}
          title="Heading 1"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700 font-bold"
        >
          H1
        </button>
        <button
          onClick={() => executeCommand('formatBlock', '<h2>')}
          title="Heading 2"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700 font-bold"
        >
          H2
        </button>
        <button
          onClick={() => executeCommand('formatBlock', '<p>')}
          title="Body Text"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          P
        </button>
        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        {/* Styles: Bold, Italic, Underline, Strike */}
        <button
          onClick={() => executeCommand('bold')}
          title="Bold (Ctrl+B)"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <Bold className="w-4 h-4" />
        </button>
        <button
          onClick={() => executeCommand('italic')}
          title="Italic (Ctrl+I)"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <Italic className="w-4 h-4" />
        </button>
        <button
          onClick={() => executeCommand('underline')}
          title="Underline (Ctrl+U)"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <Underline className="w-4 h-4" />
        </button>
        <button
          onClick={() => executeCommand('strikeThrough')}
          title="Strikethrough"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <Strikethrough className="w-4 h-4" />
        </button>
        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        {/* Color pickers */}
        <label className="flex items-center gap-1 cursor-pointer p-1 rounded hover:bg-slate-200 dark:hover:bg-slate-700" title="Text Color">
          <Palette className="w-3.5 h-3.5 text-blue-600" />
          <input
            type="color"
            onChange={(e) => executeCommand('foreColor', e.target.value)}
            className="w-4 h-4 opacity-0 absolute pointer-events-none"
          />
        </label>
        <label className="flex items-center gap-1 cursor-pointer p-1 rounded hover:bg-slate-200 dark:hover:bg-slate-700" title="Highlight Color">
          <Highlighter className="w-3.5 h-3.5 text-amber-500" />
          <input
            type="color"
            onChange={(e) => executeCommand('hiliteColor', e.target.value)}
            className="w-4 h-4 opacity-0 absolute pointer-events-none"
          />
        </label>
        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        {/* Alignment */}
        <button
          onClick={() => executeCommand('justifyLeft')}
          title="Align Left"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <AlignLeft className="w-4 h-4" />
        </button>
        <button
          onClick={() => executeCommand('justifyCenter')}
          title="Align Center"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <AlignCenter className="w-4 h-4" />
        </button>
        <button
          onClick={() => executeCommand('justifyRight')}
          title="Align Right"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <AlignRight className="w-4 h-4" />
        </button>
        <button
          onClick={() => executeCommand('justifyFull')}
          title="Justify"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <AlignJustify className="w-4 h-4" />
        </button>
        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        {/* Lists & Table & Image */}
        <button
          onClick={() => executeCommand('insertUnorderedList')}
          title="Bullet List"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <List className="w-4 h-4" />
        </button>
        <button
          onClick={() => executeCommand('insertOrderedList')}
          title="Numbered List"
          className="p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <ListOrdered className="w-4 h-4" />
        </button>
        <button
          onClick={insertTable}
          title="Insert Table"
          className="flex items-center gap-1 p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <Table className="w-4 h-4 text-emerald-600" />
        </button>
        <button
          onClick={insertImage}
          title="Insert Image"
          className="flex items-center gap-1 p-1.5 rounded hover:bg-slate-200 dark:hover:bg-slate-700"
        >
          <Image className="w-4 h-4 text-sky-600" />
        </button>
        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        {/* PROMINENT LATEX EQUATION BUTTON */}
        <button
          onClick={openNewLatexModal}
          title="Insert LaTeX Equation (KaTeX)"
          className="flex items-center gap-1.5 px-2.5 py-1 rounded bg-blue-50 text-blue-700 hover:bg-blue-100 dark:bg-blue-950/60 dark:text-blue-300 font-semibold border border-blue-200 dark:border-blue-800 transition-colors shadow-xs"
        >
          <Sigma className="w-4 h-4 text-blue-600 dark:text-blue-400" />
          <span>LaTeX Equation</span>
        </button>

        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        {/* Find & Replace Toggle */}
        <button
          onClick={() => setShowFindReplace(!showFindReplace)}
          title="Find & Replace"
          className={`flex items-center gap-1 px-2 py-1 rounded transition-colors ${showFindReplace ? 'bg-blue-100 text-blue-700 dark:bg-blue-900/60 dark:text-blue-200' : 'hover:bg-slate-200 dark:hover:bg-slate-700'}`}
        >
          <Search className="w-3.5 h-3.5" /> Find
        </button>
      </div>

      {/* Find & Replace Bar */}
      {showFindReplace && (
        <div className="flex items-center gap-2 px-4 py-2 bg-blue-50 dark:bg-slate-800 border-b border-blue-200 dark:border-slate-700 text-xs">
          <input
            type="text"
            placeholder="Find text..."
            value={findText}
            onChange={(e) => setFindText(e.target.value)}
            className="px-2 py-1 border border-slate-300 dark:border-slate-600 rounded bg-white dark:bg-slate-700 outline-none"
          />
          <input
            type="text"
            placeholder="Replace with..."
            value={replaceText}
            onChange={(e) => setReplaceText(e.target.value)}
            className="px-2 py-1 border border-slate-300 dark:border-slate-600 rounded bg-white dark:bg-slate-700 outline-none"
          />
          <button
            onClick={handleFindReplace}
            className="px-2.5 py-1 bg-blue-600 text-white rounded hover:bg-blue-700 font-medium"
          >
            Replace All
          </button>
          <button
            onClick={() => setShowFindReplace(false)}
            className="px-2 py-1 text-slate-500 hover:text-slate-800 dark:hover:text-slate-200"
          >
            Close
          </button>
        </div>
      )}

      {/* Main Document Canvas Viewport */}
      <div className="flex-1 overflow-auto p-8 flex justify-center bg-slate-200/70 dark:bg-slate-950/70">
        <div
          className="relative transition-all duration-150"
          style={{ transform: `scale(${zoom / 100})`, transformOrigin: 'top center' }}
        >
          {/* Printable Document Sheet */}
          <div
            ref={editorRef}
            contentEditable
            onInput={updateStats}
            onClick={handleEditorClick}
            suppressContentEditableWarning
            className={`doc-page bg-white dark:bg-slate-900 text-slate-900 dark:text-slate-100 outline-none p-16 rounded-sm min-h-[1056px] ${
              paperFormat === 'letter' ? 'w-[816px]' : 'w-[794px]'
            } prose prose-slate dark:prose-invert max-w-none shadow-2xl`}
            style={{
              fontFamily: 'Inter, system-ui, sans-serif',
              lineHeight: 1.7,
              fontSize: '15px'
            }}
          />
        </div>
      </div>

      {/* Bottom Status Bar */}
      <div className="flex items-center justify-between px-4 py-1.5 bg-white dark:bg-slate-800 border-t border-slate-200 dark:border-slate-700 text-xs text-slate-500 dark:text-slate-400 print:hidden">
        <div className="flex items-center gap-4">
          <span><strong>{wordCount}</strong> words</span>
          <span><strong>{charCount}</strong> characters</span>
          <span>~{readingTime} min read</span>
          <span className="hidden sm:inline">Page 1 of 1</span>
          <span className="text-blue-600 dark:text-blue-400 flex items-center gap-1 font-mono text-[11px]">
            <Sigma className="w-3 h-3" /> KaTeX Engine Ready (Click any equation to edit)
          </span>
        </div>

        <div className="flex items-center gap-3">
          <div className="flex items-center gap-1 border border-slate-200 dark:border-slate-700 rounded px-1.5 py-0.5">
            <button
              onClick={() => setPaperFormat(paperFormat === 'letter' ? 'a4' : 'letter')}
              className="text-xs uppercase hover:text-blue-600 font-mono"
            >
              Format: {paperFormat}
            </button>
          </div>

          <div className="flex items-center gap-1">
            <button
              onClick={() => setZoom(Math.max(50, zoom - 10))}
              className="p-1 hover:bg-slate-100 dark:hover:bg-slate-700 rounded"
              title="Zoom Out"
            >
              <ZoomOut className="w-3.5 h-3.5" />
            </button>
            <span className="w-10 text-center font-mono text-xs">{zoom}%</span>
            <button
              onClick={() => setZoom(Math.min(200, zoom + 10))}
              className="p-1 hover:bg-slate-100 dark:hover:bg-slate-700 rounded"
              title="Zoom In"
            >
              <ZoomIn className="w-3.5 h-3.5" />
            </button>
          </div>
        </div>
      </div>

      {/* LaTeX Equation Modal */}
      <LatexModal
        isOpen={showLatexModal}
        onClose={() => setShowLatexModal(false)}
        onInsert={handleInsertLatex}
        initialLatex={editingLatex}
        initialIsBlock={editingIsBlock}
      />
    </div>
  );
}
