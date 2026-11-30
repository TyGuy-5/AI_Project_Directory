// OmniSuite Local Storage & Template Manager
import katex from 'katex';

const STORAGE_KEY = 'omnisuite_projects_v1';

export function renderLatexHtml(code, isBlock = true) {
  try {
    const inner = katex.renderToString(code, { displayMode: isBlock, throwOnError: false });
    return `<span class="latex-equation ${isBlock ? 'latex-block' : 'latex-inline'}" data-latex="${encodeURIComponent(code)}" data-block="${isBlock}" contenteditable="false" style="display:${isBlock ? 'block' : 'inline-block'}; text-align:center; margin:${isBlock ? '16px 0' : '0 4px'}; padding:6px 12px; background:rgba(0,0,0,0.02); border-radius:8px; cursor:pointer;" title="Click to edit equation">${inner}</span>`;
  } catch (e) {
    return `<code>${code}</code>`;
  }
}

export const APP_METADATA = {
  hub: {
    id: 'hub',
    name: 'Home',
    category: 'suite',
    icon: 'LayoutGrid',
    color: '#6366f1',
    description: 'Suite Hub & Launcher'
  },
  word: {
    id: 'word',
    name: 'LiteDoc',
    suite: 'office',
    label: 'Word Alternative',
    icon: 'FileText',
    color: '#2563eb',
    accent: 'bg-blue-600',
    description: 'Rich-text word processor with formatting, tables, images, and export',
    extension: '.ldoc'
  },
  excel: {
    id: 'excel',
    name: 'LiteSheet',
    suite: 'office',
    label: 'Excel Alternative',
    icon: 'Sheet',
    color: '#107c41',
    accent: 'bg-emerald-600',
    description: 'Spreadsheet engine with formula calculations, charting, and multi-sheets',
    extension: '.lsheet'
  },
  powerpoint: {
    id: 'powerpoint',
    name: 'LiteSlides',
    suite: 'office',
    label: 'Keynote & PowerPoint',
    icon: 'Presentation',
    color: '#0284c7',
    accent: 'bg-sky-600',
    description: 'Apple Keynote-inspired slide presentation engine with dual presenter display, 3-tab inspector, and 14+ export formats',
    extension: '.lslide'
  },
  notes: {
    id: 'notes',
    name: 'LiteNotes',
    suite: 'office',
    label: 'OneNote Alternative',
    icon: 'BookOpen',
    color: '#7c3aed',
    accent: 'bg-violet-600',
    description: 'Hierarchical notebook, fast markdown scratchpad, task checklists, and quick capture',
    extension: '.lnote'
  },
  photoshop: {
    id: 'photoshop',
    name: 'LitePhoto',
    suite: 'creative',
    label: 'Photoshop Alternative',
    icon: 'Image',
    color: '#0284c7',
    accent: 'bg-sky-600',
    description: 'Layered raster image editor with brushes, filters, selections, and blend modes',
    extension: '.lphoto'
  },
  illustrator: {
    id: 'illustrator',
    name: 'LiteVector',
    suite: 'creative',
    label: 'Illustrator Alternative',
    icon: 'PenTool',
    color: '#ea580c',
    accent: 'bg-amber-600',
    description: 'Bézier vector graphics creator, paths, shapes, SVG editor and exporter',
    extension: '.lvector'
  },
  premiere: {
    id: 'premiere',
    name: 'LiteCut',
    suite: 'creative',
    label: 'Premiere Alternative',
    icon: 'Film',
    color: '#9333ea',
    accent: 'bg-purple-600',
    description: 'Timeline video editor with clip trimming, text overlays, and audio control',
    extension: '.lcut'
  },
  acrobat: {
    id: 'acrobat',
    name: 'LitePDF',
    suite: 'creative',
    label: 'Acrobat Alternative',
    icon: 'FileCheck',
    color: '#dc2626',
    accent: 'bg-red-600',
    description: 'PDF reader, highlighter, digital signature pad, and document annotator',
    extension: '.lpdf'
  },
  audio: {
    id: 'audio',
    name: 'LiteAudio',
    suite: 'creative',
    label: 'Audition Alternative',
    icon: 'Mic',
    color: '#059669',
    accent: 'bg-emerald-600',
    description: 'Real-time audio waveform visualizer, mic recording, sound effects, and WAV export',
    extension: '.laudio'
  }
};

export function getSavedProjects() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    return raw ? JSON.parse(raw) : [];
  } catch (e) {
    console.error('Failed to load projects', e);
    return [];
  }
}

export function saveProject(project) {
  try {
    const projects = getSavedProjects();
    const existingIndex = projects.findIndex(p => p.id === project.id);
    const updated = {
      ...project,
      updatedAt: new Date().toISOString()
    };
    if (existingIndex >= 0) {
      projects[existingIndex] = updated;
    } else {
      projects.unshift(updated);
    }
    localStorage.setItem(STORAGE_KEY, JSON.stringify(projects.slice(0, 50)));
    return updated;
  } catch (e) {
    console.error('Failed to save project', e);
    return project;
  }
}

export function deleteProject(id) {
  try {
    const projects = getSavedProjects().filter(p => p.id !== id);
    localStorage.setItem(STORAGE_KEY, JSON.stringify(projects));
    return true;
  } catch (e) {
    return false;
  }
}

// Built-in Sample Templates for Instant Productivity
export const TEMPLATES = {
  word: [
    {
      id: 'doc-latex',
      title: 'Scientific Research Paper (LaTeX)',
      description: 'Academic paper featuring formatted LaTeX equations, theorems, and proofs',
      content: `<h1>Convergence Analysis of Normalized Gradient Algorithms</h1>
<p><strong>Authors:</strong> Dr. Tyler C., Advanced Systems Group | <strong>Classification:</strong> Mathematics & Computer Science | <strong>Ref:</strong> arXiv:2610.09842</p>
<hr/>
<h2>Abstract</h2>
<p>We present a formalized convergence bound for high-dimensional stochastic processes under non-convex constraint sets. In particular, we evaluate the distribution function and spectral decomposition governing asymptotic variance.</p>

<h2>1. Fundamental Governing Equation</h2>
<p>Let the probability density function for normalized error residual <em>x</em> with mean <em>&mu;</em> and variance <em>&sigma;<sup>2</sup></em> be characterized by the Gaussian measure:</p>

${renderLatexHtml('f(x) = \\frac{1}{\\sigma \\sqrt{2\\pi}} e^{-\\frac{1}{2}\\left(\\frac{x - \\mu}{\\sigma}\\right)^2}', true)}

<h2>2. Spectral Density & Fourier Representation</h2>
<p>Applying the continuous Fourier transform yields the dual-space spectral characteristic function:</p>

${renderLatexHtml('\\hat{f}(\\xi) = \\int_{-\\infty}^{\\infty} f(x) e^{-2\\pi i x \\xi} dx', true)}

<p>Where the identity satisfies Euler's formulation ${renderLatexHtml('e^{i\\pi} + 1 = 0', false)} across the unit complex circle.</p>

<h2>3. Quadratic Asymptotic Bounds</h2>
<p>Under second-order Taylor expansion, the optimal parameter step <em>x</em> solves:</p>

${renderLatexHtml('x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}', true)}

<p>This bound establishes strict super-linear convergence under Lipschitz continuous gradient conditions.</p>`
    },
    {
      id: 'doc-report',
      title: 'Executive Project Brief',
      description: 'Clean business report with headers & key metrics table',
      content: `<h1>Executive Project Brief</h1>
<p><strong>Date:</strong> October 2026 | <strong>Status:</strong> <span style="background-color:#dcfce7;color:#166534;padding:2px 8px;border-radius:4px;">In Progress</span> | <strong>Lead:</strong> Tyler C.</p>
<hr/>
<h2>1. Executive Summary</h2>
<p>This project introduces a next-generation lightweight office and creative productivity suite designed to operate at 60fps in any browser without bloat or heavy installs.</p>
<h2>2. Strategic Objectives</h2>
<ul>
  <li>Instant load time under 300ms</li>
  <li>Comprehensive document, spreadsheet, and slide presentation engines</li>
  <li>Multi-layer photo, vector, and timeline video manipulation capabilities</li>
  <li>100% client-side privacy with offline resilience</li>
</ul>
<h2>3. Key Milestones & Deliverables</h2>
<table style="width:100%; border-collapse: collapse; margin-top: 10px;">
  <thead>
    <tr style="background:#f1f5f9; text-align:left;">
      <th style="border:1px solid #cbd5e1; padding:8px;">Milestone</th>
      <th style="border:1px solid #cbd5e1; padding:8px;">Target Date</th>
      <th style="border:1px solid #cbd5e1; padding:8px;">Deliverable</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td style="border:1px solid #cbd5e1; padding:8px;">Phase 1</td>
      <td style="border:1px solid #cbd5e1; padding:8px;">Q4 2026</td>
      <td style="border:1px solid #cbd5e1; padding:8px;">Office Core (Doc, Sheet, Slides, Notes)</td>
    </tr>
    <tr>
      <td style="border:1px solid #cbd5e1; padding:8px;">Phase 2</td>
      <td style="border:1px solid #cbd5e1; padding:8px;">Q1 2027</td>
      <td style="border:1px solid #cbd5e1; padding:8px;">Creative Core (Photo, Vector, Cut, Audio)</td>
    </tr>
  </tbody>
</table>`
    },
    {
      id: 'doc-blank',
      title: 'Blank Document',
      description: 'Start with a fresh clean page',
      content: '<p>Welcome to your new document. Begin typing here...</p>'
    }
  ],
  excel: [
    {
      id: 'sheet-blank',
      title: 'Blank Workbook',
      description: 'Standard 26x50 spreadsheet grid'
    },
    {
      id: 'sheet-budget',
      title: 'Quarterly Financial Model',
      description: 'Revenue, expenses, profits & margin formulas pre-calculated'
    }
  ],
  powerpoint: [
    {
      id: 'slide-blank',
      title: 'Blank Presentation',
      description: 'Start with 1 blank title slide'
    },
    {
      id: 'slide-pitch',
      title: 'Modern Startup Pitch',
      description: '5-slide high-impact pitch deck with dark & gradient styles'
    }
  ],
  notes: [
    {
      id: 'note-welcome',
      title: 'Personal Workspace Notebook',
      description: 'Notes, checklists, and project roadmap'
    }
  ],
  photoshop: [
    {
      id: 'photo-blank',
      title: 'New Canvas (1200x800)',
      description: 'Blank transparent or white canvas'
    },
    {
      id: 'photo-banner',
      title: 'Social Banner (1200x630)',
      description: 'Preset canvas with layers and gradient background'
    }
  ],
  illustrator: [
    {
      id: 'vector-blank',
      title: 'Blank Vector Canvas',
      description: 'Infinite SVG artboard'
    },
    {
      id: 'vector-icon',
      title: 'App Icon / Logo Kit',
      description: 'Pre-drawn geometric shield and star shapes'
    }
  ],
  audio: [
    {
      id: 'audio-session',
      title: 'Studio Session 1',
      description: 'Microphone recording & waveform analysis'
    }
  ]
};
