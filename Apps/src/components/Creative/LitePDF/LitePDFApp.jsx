import React, { useState, useRef } from 'react';
import {
  FileCheck, Highlighter, PenTool, Edit3, CheckCircle,
  RotateCw, ZoomIn, ZoomOut, Download, Printer, Save,
  Trash2, ShieldCheck, FileText, Stamp
} from 'lucide-react';

export default function LitePDFApp({ activeProject, onSaveProject }) {
  const [docTitle, setDocTitle] = useState(activeProject?.title || 'Master Services Agreement & NDA');
  const [activeTool, setActiveTool] = useState('select'); // select, highlight, pen, signature, stamp
  const [zoom, setZoom] = useState(100);
  const [pageRotation, setPageRotation] = useState(0);
  const [signatures, setSignatures] = useState([
    { id: 'sig-1', text: 'Tyler C.', title: 'Authorized Signatory', date: 'Oct 16, 2026', x: 120, y: 780 }
  ]);
  const [stamps, setStamps] = useState([
    { id: 'stamp-1', text: 'APPROVED', color: '#16a34a', x: 540, y: 140 }
  ]);
  const [showSigModal, setShowSigModal] = useState(false);
  const [sigName, setSigName] = useState('Tyler Celotta');
  const [savedNotification, setSavedNotification] = useState(false);

  const addStamp = (text, color) => {
    setStamps([...stamps, { id: `stamp-${Date.now()}`, text, color, x: 300, y: 300 }]);
  };

  const handleApplySignature = () => {
    setSignatures([
      ...signatures,
      {
        id: `sig-${Date.now()}`,
        text: sigName,
        title: 'Authorized Officer',
        date: new Date().toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' }),
        x: 120,
        y: 830
      }
    ]);
    setShowSigModal(false);
  };

  const handlePrint = () => {
    window.print();
  };

  const handleSave = () => {
    const project = {
      id: activeProject?.id || `pdf-${Date.now()}`,
      title: docTitle,
      appId: 'acrobat',
      data: { signatures, stamps, pageRotation }
    };
    if (onSaveProject) onSaveProject(project);
    setSavedNotification(true);
    setTimeout(() => setSavedNotification(false), 2000);
  };

  return (
    <div className="flex flex-col h-full bg-slate-100 dark:bg-slate-900 text-slate-800 dark:text-slate-100 select-none">
      {/* Top Application Bar */}
      <div className="flex items-center justify-between px-4 py-2 bg-white dark:bg-slate-800 border-b border-slate-200 dark:border-slate-700 shadow-sm print:hidden">
        <div className="flex items-center gap-3">
          <div className="w-9 h-9 rounded-lg bg-red-600 flex items-center justify-center text-white shadow-sm shadow-red-500/30">
            <FileCheck className="w-5 h-5" />
          </div>
          <div>
            <input
              type="text"
              value={docTitle}
              onChange={(e) => setDocTitle(e.target.value)}
              className="font-semibold text-slate-800 dark:text-slate-100 bg-transparent hover:bg-slate-100 dark:hover:bg-slate-700 px-2 py-0.5 rounded outline-none border border-transparent focus:border-red-500 transition-colors"
            />
            <div className="text-xs text-slate-500 px-2">LitePDF • Adobe Acrobat Equivalent</div>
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
            className="flex items-center gap-1.5 px-3 py-1.5 bg-red-600 hover:bg-red-700 text-white rounded-md text-sm font-medium shadow-sm transition-colors"
          >
            <Save className="w-4 h-4" /> Save
          </button>

          <button
            onClick={handlePrint}
            className="flex items-center gap-1.5 px-3 py-1.5 bg-slate-800 dark:bg-slate-700 hover:bg-slate-900 text-white rounded-md text-sm font-medium shadow-sm transition-colors"
          >
            <Printer className="w-4 h-4" /> Export / Print PDF
          </button>
        </div>
      </div>

      {/* PDF Annotation Ribbon */}
      <div className="flex items-center gap-2 px-4 py-1.5 bg-slate-50 dark:bg-slate-800/90 border-b border-slate-200 dark:border-slate-700 text-xs print:hidden">
        <button
          onClick={() => setShowSigModal(true)}
          className="flex items-center gap-1.5 px-3 py-1 bg-white dark:bg-slate-700 border border-slate-300 dark:border-slate-600 rounded text-slate-700 dark:text-slate-200 font-medium shadow-sm hover:bg-slate-100"
        >
          <Edit3 className="w-3.5 h-3.5 text-blue-600" /> Sign Document
        </button>

        <button
          onClick={() => addStamp('APPROVED', '#16a34a')}
          className="flex items-center gap-1 px-2.5 py-1 bg-white dark:bg-slate-700 border border-slate-300 dark:border-slate-600 rounded text-emerald-600 font-medium shadow-sm hover:bg-emerald-50"
        >
          <Stamp className="w-3.5 h-3.5" /> Stamp: Approved
        </button>

        <button
          onClick={() => addStamp('CONFIDENTIAL', '#dc2626')}
          className="flex items-center gap-1 px-2.5 py-1 bg-white dark:bg-slate-700 border border-slate-300 dark:border-slate-600 rounded text-red-600 font-medium shadow-sm hover:bg-red-50"
        >
          <Stamp className="w-3.5 h-3.5" /> Stamp: Confidential
        </button>

        <div className="h-4 w-px bg-slate-300 dark:bg-slate-700 mx-1" />

        <button
          onClick={() => setPageRotation((pageRotation + 90) % 360)}
          className="flex items-center gap-1 p-1.5 hover:bg-slate-200 dark:hover:bg-slate-700 rounded text-slate-600 dark:text-slate-300"
          title="Rotate Page"
        >
          <RotateCw className="w-4 h-4" /> Rotate
        </button>

        <div className="ml-auto flex items-center gap-2">
          <button onClick={() => setZoom(Math.max(50, zoom - 10))} className="p-1 hover:bg-slate-200 dark:hover:bg-slate-700 rounded">
            <ZoomOut className="w-3.5 h-3.5" />
          </button>
          <span className="font-mono text-xs">{zoom}%</span>
          <button onClick={() => setZoom(Math.min(150, zoom + 10))} className="p-1 hover:bg-slate-200 dark:hover:bg-slate-700 rounded">
            <ZoomIn className="w-3.5 h-3.5" />
          </button>
        </div>
      </div>

      {/* Main Document Viewport */}
      <div className="flex-1 overflow-auto p-8 flex justify-center bg-slate-300/70 dark:bg-slate-950">
        <div
          className="transition-transform duration-150 relative"
          style={{
            transform: `scale(${zoom / 100}) rotate(${pageRotation}deg)`,
            transformOrigin: 'top center'
          }}
        >
          {/* Printable Formal Agreement Page */}
          <div className="doc-page bg-white text-slate-900 w-[816px] min-h-[1056px] p-16 rounded-sm shadow-2xl relative">
            {/* Stamps on page */}
            {stamps.map(s => (
              <div
                key={s.id}
                className="absolute border-4 font-black uppercase text-2xl tracking-widest px-4 py-1.5 rounded -rotate-12 select-none shadow-sm cursor-move pointer-events-auto"
                style={{
                  left: `${s.x}px`,
                  top: `${s.y}px`,
                  color: s.color,
                  borderColor: s.color
                }}
              >
                {s.text}
              </div>
            ))}

            {/* Document Header */}
            <div className="border-b-2 border-slate-900 pb-4 mb-8 flex justify-between items-end">
              <div>
                <h1 className="text-2xl font-serif font-bold text-slate-900">MUTUAL NON-DISCLOSURE AGREEMENT</h1>
                <p className="text-xs text-slate-500 uppercase tracking-widest mt-1">Legally Binding Contract • Document Ref: OM-2026-X9</p>
              </div>
              <div className="text-right text-xs text-slate-500">
                <div>Page 1 of 1</div>
                <div>Status: Certified Final</div>
              </div>
            </div>

            {/* Document Legal Content */}
            <div className="text-xs space-y-4 text-slate-700 leading-relaxed font-serif">
              <p>
                This Mutual Non-Disclosure Agreement (the <strong>"Agreement"</strong>) is entered into as of October 16, 2026 by and between the participating corporate parties regarding the disclosure and mutual protection of confidential source materials, system architectures, and proprietary algorithms.
              </p>

              <h2 className="text-sm font-bold text-slate-900 uppercase font-sans pt-2">1. Proprietary Information</h2>
              <p>
                <mark className="bg-yellow-200 text-slate-900 px-1 py-0.5 rounded">
                  "Confidential Information" shall encompass all technical data, software binaries, trade secrets, roadmaps, customer statistics, and intellectual asset specifications
                </mark> disclosed by one party to the other, whether orally, electronically, or in writing.
              </p>

              <h2 className="text-sm font-bold text-slate-900 uppercase font-sans pt-2">2. Standards of Non-Disclosure</h2>
              <p>
                Each party agrees to hold all Confidential Information in strict confidence and to take all reasonable precautions to safeguard such proprietary information against unauthorized transmission or duplication, employing at least the degree of care customary within high-security enterprise environments.
              </p>

              <h2 className="text-sm font-bold text-slate-900 uppercase font-sans pt-2">3. Term and Enforceability</h2>
              <p>
                The non-disclosure obligations outlined in this instrument shall remain in full force and effect in perpetuity for all proprietary architectures and source algorithms developed under this collaboration.
              </p>
            </div>

            {/* Signature Block */}
            <div className="mt-20 pt-8 border-t border-slate-300 grid grid-cols-2 gap-12">
              <div>
                <div className="text-xs font-bold text-slate-800 uppercase mb-4">Disclosing Entity</div>
                <div className="h-16 border-b border-slate-400 flex items-end pb-2">
                  <span className="font-serif italic text-lg text-slate-700">OmniSuite Enterprise Inc.</span>
                </div>
                <div className="text-[11px] text-slate-500 mt-1">Authorized Representative</div>
                <div className="text-[11px] text-slate-400">Date: Oct 16, 2026</div>
              </div>

              <div>
                <div className="text-xs font-bold text-slate-800 uppercase mb-4">Receiving Entity / Signatory</div>
                <div className="h-16 border-b border-slate-400 flex items-end pb-2 relative">
                  {signatures.map(sig => (
                    <div key={sig.id} className="flex flex-col">
                      <span className="font-serif italic text-2xl text-blue-900 font-bold select-none">
                        {sig.text}
                      </span>
                    </div>
                  ))}
                </div>
                <div className="text-[11px] text-slate-500 mt-1">Digital Signature Verified (256-bit SHA)</div>
                <div className="text-[11px] text-emerald-600 flex items-center gap-1 font-medium mt-0.5">
                  <CheckCircle className="w-3 h-3" /> Certified Authenticated
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>

      {/* Signature Modal */}
      {showSigModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-sm p-4">
          <div className="bg-white dark:bg-slate-800 rounded-xl max-w-md w-full p-6 shadow-2xl border border-slate-200 dark:border-slate-700 text-xs">
            <h3 className="text-base font-bold text-slate-900 dark:text-slate-100 mb-2">Digital Signature Certificate</h3>
            <p className="text-slate-500 mb-4">Type your full legal name to generate an authenticated cryptographic signature.</p>

            <div className="space-y-4">
              <div>
                <label className="text-slate-600 dark:text-slate-400 font-medium block mb-1">Signer Legal Name</label>
                <input
                  type="text"
                  value={sigName}
                  onChange={(e) => setSigName(e.target.value)}
                  className="w-full px-3 py-2 border border-slate-300 dark:border-slate-600 rounded bg-slate-50 dark:bg-slate-700 outline-none text-sm font-semibold"
                />
              </div>

              <div className="p-4 bg-slate-50 dark:bg-slate-900/60 rounded-lg border border-slate-200 dark:border-slate-700 text-center">
                <span className="font-serif italic text-3xl text-blue-800 dark:text-blue-400 block mb-1">
                  {sigName || 'Your Signature'}
                </span>
                <span className="text-[10px] text-slate-400 font-mono">Digital Signature Preview</span>
              </div>

              <div className="flex justify-end gap-2 pt-2">
                <button
                  onClick={() => setShowSigModal(false)}
                  className="px-3 py-1.5 rounded hover:bg-slate-100 dark:hover:bg-slate-700 text-slate-600"
                >
                  Cancel
                </button>
                <button
                  onClick={handleApplySignature}
                  className="px-4 py-1.5 bg-red-600 hover:bg-red-700 text-white font-medium rounded shadow-sm"
                >
                  Apply Signature
                </button>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
