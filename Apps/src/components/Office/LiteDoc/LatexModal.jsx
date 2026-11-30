import React, { useState, useEffect, useMemo } from 'react';
import katex from 'katex';
import { Sigma, X, Check, Copy, Sparkles, BookOpen, HelpCircle } from 'lucide-react';

const PRESETS = [
  { name: 'Quadratic Formula', code: 'x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}' },
  { name: 'Gaussian Normal', code: 'f(x) = \\frac{1}{\\sigma \\sqrt{2\\pi}} e^{-\\frac{1}{2}\\left(\\frac{x - \\mu}{\\sigma}\\right)^2}' },
  { name: 'Euler\'s Identity', code: 'e^{i\\pi} + 1 = 0' },
  { name: 'Schrödinger Eq.', code: 'i\\hbar \\frac{\\partial}{\\partial t}\\Psi(\\mathbf{r}, t) = \\hat{H}\\Psi(\\mathbf{r}, t)' },
  { name: 'Fourier Transform', code: '\\hat{f}(\\xi) = \\int_{-\\infty}^{\\infty} f(x) e^{-2\\pi i x \\xi} dx' },
  { name: 'Einstein Energy', code: 'E = \\sqrt{(pc)^2 + (m_0 c^2)^2}' },
  { name: '2x2 Matrix', code: '\\begin{pmatrix} a_{11} & a_{12} \\\\ a_{21} & a_{22} \\end{pmatrix}' }
];

const SYMBOLS = [
  { label: 'Fraction', code: '\\frac{a}{b}' },
  { label: 'Square Root', code: '\\sqrt{x}' },
  { label: 'Nth Root', code: '\\sqrt[n]{x}' },
  { label: 'Superscript', code: 'x^{2}' },
  { label: 'Subscript', code: 'x_{i}' },
  { label: 'Integral', code: '\\int_{a}^{b} f(x) dx' },
  { label: 'Summation', code: '\\sum_{i=1}^{n} a_i' },
  { label: 'Product', code: '\\prod_{k=1}^{n} x_k' },
  { label: 'Limit', code: '\\lim_{x \\to \\infty} f(x)' },
  { label: 'Partial Deriv', code: '\\frac{\\partial f}{\\partial x}' },
  { label: 'Vector', code: '\\vec{v}' },
  { label: 'Infinity', code: '\\infty' },
  { label: 'Plus/Minus', code: '\\pm' },
  { label: 'Approx', code: '\\approx' },
  { label: 'Alpha', code: '\\alpha' },
  { label: 'Beta', code: '\\beta' },
  { label: 'Gamma', code: '\\gamma' },
  { label: 'Theta', code: '\\theta' },
  { label: 'Lambda', code: '\\lambda' },
  { label: 'Pi', code: '\\pi' },
  { label: 'Sigma', code: '\\sigma' },
  { label: 'Omega', code: '\\omega' },
  { label: 'Delta', code: '\\Delta' }
];

export default function LatexModal({ isOpen, onClose, onInsert, initialLatex = '', initialIsBlock = true }) {
  const [latexInput, setLatexInput] = useState(initialLatex || '\\int_{-\\infty}^{\\infty} e^{-x^2} dx = \\sqrt{\\pi}');
  const [isBlock, setIsBlock] = useState(initialIsBlock);

  useEffect(() => {
    if (initialLatex) {
      setLatexInput(initialLatex);
    }
    setIsBlock(initialIsBlock);
  }, [initialLatex, initialIsBlock, isOpen]);

  // Render preview using KaTeX
  const renderedHtml = useMemo(() => {
    try {
      return {
        html: katex.renderToString(latexInput || '\\text{Enter equation}', {
          displayMode: isBlock,
          throwOnError: false
        }),
        error: null
      };
    } catch (err) {
      return { html: '', error: err.message };
    }
  }, [latexInput, isBlock]);

  if (!isOpen) return null;

  const insertSymbol = (code) => {
    setLatexInput(prev => prev + (prev.endsWith(' ') || prev === '' ? '' : ' ') + code);
  };

  const handleApply = () => {
    onInsert(latexInput, isBlock);
    onClose();
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-sm p-4 animate-fade-in select-none">
      <div className="bg-white dark:bg-slate-800 rounded-2xl max-w-2xl w-full shadow-2xl border border-slate-200 dark:border-slate-700 overflow-hidden flex flex-col text-slate-800 dark:text-slate-100">
        {/* Header */}
        <div className="flex items-center justify-between px-6 py-4 border-b border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800/80">
          <div className="flex items-center gap-2.5">
            <div className="w-8 h-8 rounded-lg bg-blue-600 flex items-center justify-center text-white shadow-sm font-serif font-black text-sm">
              ∑
            </div>
            <div>
              <h3 className="font-bold text-slate-900 dark:text-slate-100 text-base">
                LaTeX Equation Editor
              </h3>
              <p className="text-xs text-slate-500">Insert scientific, mathematical, and algorithmic notation</p>
            </div>
          </div>
          <button
            onClick={onClose}
            className="text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 p-1 rounded-lg"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Body Content */}
        <div className="p-6 space-y-5 overflow-y-auto max-h-[75vh]">
          {/* Display Mode Toggle */}
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold text-slate-500 uppercase tracking-wider">Equation Style:</span>
            <div className="flex bg-slate-100 dark:bg-slate-700 p-0.5 rounded-lg text-xs">
              <button
                type="button"
                onClick={() => setIsBlock(true)}
                className={`px-3 py-1.5 rounded-md font-medium transition-colors ${
                  isBlock ? 'bg-white dark:bg-slate-800 text-blue-600 dark:text-blue-400 shadow-sm' : 'text-slate-600 dark:text-slate-300'
                }`}
              >
                Block (Display Math)
              </button>
              <button
                type="button"
                onClick={() => setIsBlock(false)}
                className={`px-3 py-1.5 rounded-md font-medium transition-colors ${
                  !isBlock ? 'bg-white dark:bg-slate-800 text-blue-600 dark:text-blue-400 shadow-sm' : 'text-slate-600 dark:text-slate-300'
                }`}
              >
                Inline Math
              </button>
            </div>
          </div>

          {/* Real-time Math Preview Box */}
          <div>
            <label className="text-xs font-semibold text-slate-500 uppercase tracking-wider block mb-1.5">
              Live KaTeX Preview:
            </label>
            <div className="w-full min-h-[90px] bg-slate-50 dark:bg-slate-900/80 border border-slate-200 dark:border-slate-700 rounded-xl p-4 flex items-center justify-center overflow-x-auto shadow-inner">
              {renderedHtml.error ? (
                <div className="text-red-500 text-xs font-mono">{renderedHtml.error}</div>
              ) : (
                <div
                  className="text-slate-900 dark:text-slate-100 text-lg transition-all"
                  dangerouslySetBackdrop="true"
                  dangerouslySetInnerHTML={{ __html: renderedHtml.html }}
                />
              )}
            </div>
          </div>

          {/* LaTeX Input Code Textarea */}
          <div>
            <div className="flex items-center justify-between mb-1.5">
              <label className="text-xs font-semibold text-slate-500 uppercase tracking-wider">
                LaTeX Source:
              </label>
              <button
                type="button"
                onClick={() => setLatexInput('')}
                className="text-xs text-slate-400 hover:text-slate-600"
              >
                Clear
              </button>
            </div>
            <textarea
              rows={3}
              value={latexInput}
              onChange={(e) => setLatexInput(e.target.value)}
              placeholder="e.g. \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}"
              className="w-full bg-slate-50 dark:bg-slate-900 border border-slate-200 dark:border-slate-700 rounded-xl p-3 font-mono text-xs outline-none focus:border-blue-500 transition-colors"
            />
          </div>

          {/* Quick Insert Symbols Palette */}
          <div>
            <span className="text-xs font-semibold text-slate-500 uppercase tracking-wider block mb-2">
              Symbols & Operators:
            </span>
            <div className="flex flex-wrap gap-1.5 max-h-24 overflow-y-auto p-1 border border-slate-100 dark:border-slate-700/60 rounded-lg">
              {SYMBOLS.map(s => (
                <button
                  key={s.code}
                  type="button"
                  onClick={() => insertSymbol(s.code)}
                  title={s.code}
                  className="px-2 py-1 bg-slate-100 hover:bg-slate-200 dark:bg-slate-700 dark:hover:bg-slate-600 text-[11px] rounded transition-colors font-mono"
                >
                  {s.label}
                </button>
              ))}
            </div>
          </div>

          {/* Equation Presets */}
          <div>
            <span className="text-xs font-semibold text-slate-500 uppercase tracking-wider block mb-2">
              Standard Formula Presets:
            </span>
            <div className="flex flex-wrap gap-1.5">
              {PRESETS.map(p => (
                <button
                  key={p.name}
                  type="button"
                  onClick={() => setLatexInput(p.code)}
                  className="px-2.5 py-1 bg-blue-50 hover:bg-blue-100 dark:bg-blue-950/40 dark:hover:bg-blue-900/50 text-blue-700 dark:text-blue-300 text-xs rounded-md transition-colors font-medium border border-blue-200/60 dark:border-blue-800/40"
                >
                  {p.name}
                </button>
              ))}
            </div>
          </div>
        </div>

        {/* Modal Footer */}
        <div className="flex items-center justify-between px-6 py-4 bg-slate-50 dark:bg-slate-800/80 border-t border-slate-200 dark:border-slate-700">
          <div className="text-[11px] text-slate-400">
            Powered by <strong>KaTeX</strong> • Sub-millisecond mathematical rendering
          </div>
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={onClose}
              className="px-4 py-2 rounded-lg text-xs font-medium text-slate-600 dark:text-slate-300 hover:bg-slate-200 dark:hover:bg-slate-700 transition-colors"
            >
              Cancel
            </button>
            <button
              type="button"
              onClick={handleApply}
              className="px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white rounded-lg text-xs font-semibold shadow-sm transition-colors flex items-center gap-1.5"
            >
              <Check className="w-4 h-4" /> Insert into Document
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
