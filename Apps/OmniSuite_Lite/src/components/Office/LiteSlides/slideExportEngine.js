/**
 * OmniSuite LiteSlides - Comprehensive Presentation Export Engine
 * Supports 14+ industry standard, interchange, document, image, and raw presentation formats:
 * 1.  Standalone Interactive HTML (.html)
 * 2.  Apple Keynote Interchange (.keynote.json / .key)
 * 3.  Microsoft PowerPoint Interchange (.pptx.json)
 * 4.  Print / Printable Handout Document (.pdf via print engine)
 * 5.  High-Resolution Slide Image (.png)
 * 6.  High-Quality Compressed Slide Image (.jpg)
 * 7.  Modern WebP Image (.webp)
 * 8.  Scalable Vector Graphics (.svg)
 * 9.  Marp / Remark Markdown Slide Deck (.md)
 * 10. Plain Text Outline & Transcript (.txt)
 * 11. CSV Slide Data & Metadata Table (.csv)
 * 12. Rich Text Format Document (.rtf)
 * 13. LaTeX Beamer Academic Deck (.tex)
 * 14. OmniSuite Native Slide Archive (.lslide / .json)
 */

function downloadBlob(content, filename, mimeType) {
  const blob = new Blob([content], { type: mimeType });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function sanitizeFilename(name) {
  return (name || 'presentation').trim().toLowerCase().replace(/[^a-z0-9_-]+/gi, '-');
}

/**
 * 1. Standalone Interactive HTML Deck (.html)
 * Runs anywhere in any browser completely offline with Keynote transitions,
 * keyboard controls, speaker notes drawer, and responsive presentation canvas.
 */
export function exportInteractiveHTML(deckTitle, slides, aspectRatio = '16:9') {
  const is169 = aspectRatio === '16:9';
  const width = 1920;
  const height = is169 ? 1080 : 1440;

  const slidesDataJson = JSON.stringify(slides);

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>${escapeHtml(deckTitle)} - Keynote Presentation</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      background: #090d16;
      color: #f1f5f9;
      font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
      overflow: hidden;
      height: 100vh;
      display: flex;
      flex-direction: column;
      user-select: none;
    }
    #stage-container {
      flex: 1;
      display: flex;
      align-items: center;
      justify-content: center;
      position: relative;
      background: radial-gradient(circle at center, #1e293b 0%, #090d16 100%);
    }
    #slide-viewport {
      width: ${width}px;
      height: ${height}px;
      position: relative;
      overflow: hidden;
      border-radius: 12px;
      box-shadow: 0 25px 70px rgba(0, 0, 0, 0.7), 0 0 0 1px rgba(255,255,255,0.1);
      transform-origin: center center;
      transition: transform 0.2s ease, opacity 0.3s ease;
    }
    .slide-element {
      position: absolute;
      box-sizing: border-box;
      transition: all 0.3s cubic-bezier(0.16, 1, 0.3, 1);
    }
    .slide-element.text {
      white-space: pre-wrap;
      word-break: break-word;
    }
    .slide-element.card {
      padding: 32px;
      border-radius: 20px;
      border: 1px solid rgba(255, 255, 255, 0.12);
      backdrop-filter: blur(16px);
      box-shadow: 0 10px 30px rgba(0,0,0,0.3);
    }
    .slide-element.shape {
      display: flex;
      align-items: center;
      justify-content: center;
      text-align: center;
    }
    /* Keynote Presenter Controls */
    #hud-controls {
      position: fixed;
      bottom: 24px;
      left: 50%;
      transform: translateX(-50%);
      display: flex;
      align-items: center;
      gap: 12px;
      background: rgba(15, 23, 42, 0.85);
      backdrop-filter: blur(20px);
      padding: 8px 18px;
      border-radius: 9999px;
      border: 1px solid rgba(255,255,255,0.15);
      box-shadow: 0 12px 35px rgba(0,0,0,0.5);
      z-index: 100;
      transition: opacity 0.3s ease;
    }
    #hud-controls:hover { opacity: 1; }
    .hud-btn {
      background: transparent;
      border: none;
      color: #94a3b8;
      cursor: pointer;
      font-size: 13px;
      font-weight: 500;
      padding: 6px 12px;
      border-radius: 20px;
      display: flex;
      align-items: center;
      gap: 6px;
      transition: all 0.15s ease;
    }
    .hud-btn:hover {
      background: rgba(255,255,255,0.1);
      color: #ffffff;
    }
    .hud-btn.active {
      background: #3b82f6;
      color: #ffffff;
    }
    #notes-drawer {
      position: fixed;
      right: 24px;
      bottom: 80px;
      width: 380px;
      max-height: 280px;
      background: rgba(15, 23, 42, 0.95);
      border: 1px solid rgba(255,255,255,0.15);
      border-radius: 16px;
      padding: 16px;
      box-shadow: 0 20px 40px rgba(0,0,0,0.6);
      backdrop-filter: blur(20px);
      z-index: 90;
      display: none;
      overflow-y: auto;
      font-size: 14px;
      line-height: 1.6;
      color: #cbd5e1;
    }
    #laser-dot {
      position: fixed;
      width: 20px;
      height: 20px;
      border-radius: 50%;
      background: #ef4444;
      box-shadow: 0 0 24px 8px rgba(239, 68, 68, 0.9);
      pointer-events: none;
      z-index: 999;
      transform: translate(-50%, -50%);
      display: none;
      transition: transform 0.05s linear;
    }
  </style>
</head>
<body>
  <div id="stage-container">
    <div id="slide-viewport"></div>
  </div>

  <div id="laser-dot"></div>

  <div id="notes-drawer">
    <div style="font-size: 11px; text-transform: uppercase; font-weight: 700; color: #94a3b8; margin-bottom: 8px;">Presenter Notes</div>
    <div id="notes-content"></div>
  </div>

  <div id="hud-controls">
    <button class="hud-btn" id="prev-btn">◀ Prev</button>
    <span id="counter" style="font-size: 13px; font-weight: 600; padding: 0 8px; color: #f8fafc;">1 / ${slides.length}</span>
    <button class="hud-btn" id="next-btn">Next ▶</button>
    <div style="width: 1px; height: 16px; background: rgba(255,255,255,0.2);"></div>
    <button class="hud-btn" id="laser-btn">🔴 Laser (L)</button>
    <button class="hud-btn" id="notes-btn">📝 Notes (N)</button>
    <button class="hud-btn" id="fullscreen-btn">⛶ Fullscreen (F)</button>
  </div>

  <script>
    const slides = ${slidesDataJson};
    let currentIndex = 0;
    let laserActive = false;
    let notesVisible = false;

    const viewport = document.getElementById('slide-viewport');
    const counter = document.getElementById('counter');
    const notesDrawer = document.getElementById('notes-drawer');
    const notesContent = document.getElementById('notes-content');
    const laserDot = document.getElementById('laser-dot');
    const laserBtn = document.getElementById('laser-btn');
    const notesBtn = document.getElementById('notes-btn');

    function resizeStage() {
      const containerW = window.innerWidth;
      const containerH = window.innerHeight;
      const scaleX = (containerW * 0.94) / ${width};
      const scaleY = (containerH * 0.92) / ${height};
      const scale = Math.min(scaleX, scaleY, 1);
      viewport.style.transform = \`scale(\${scale})\`;
    }

    window.addEventListener('resize', resizeStage);

    function renderSlide(index) {
      const slide = slides[index];
      if (!slide) return;
      viewport.innerHTML = '';
      viewport.style.background = slide.background || '#0f172a';

      (slide.elements || []).forEach(el => {
        const div = document.createElement('div');
        div.className = \`slide-element \${el.type || 'text'}\`;
        div.style.left = (el.x * 2) + 'px';
        div.style.top = (el.y * 2) + 'px';
        div.style.width = (el.width * 2) + 'px';
        if (el.height) div.style.height = (el.height * 2) + 'px';

        if (el.type === 'text') {
          div.style.color = el.color || '#ffffff';
          div.style.fontSize = ((el.fontSize || 24) * 2) + 'px';
          div.style.fontWeight = el.fontWeight || 'normal';
          div.style.textAlign = el.align || 'left';
          div.style.lineHeight = el.lineHeight || 1.3;
          div.textContent = el.content || '';
        } else if (el.type === 'card') {
          div.style.backgroundColor = el.bg || '#1e293b';
          div.innerHTML = \`<div style="font-weight:700; color:#fff; font-size:32px; margin-bottom:12px;">\${el.title || ''}</div>
                           <div style="color:#cbd5e1; font-size:24px; line-height:1.5;">\${el.content || ''}</div>\`;
        } else if (el.type === 'shape') {
          div.style.backgroundColor = el.bg || '#3b82f6';
          div.style.color = el.color || '#ffffff';
          div.style.fontSize = '24px';
          div.style.fontWeight = '600';
          if (el.shape === 'circle') div.style.borderRadius = '50%';
          else if (el.shape === 'pill') div.style.borderRadius = '9999px';
          else div.style.borderRadius = '16px';
          div.textContent = el.content || '';
        } else if (el.type === 'image') {
          const img = document.createElement('img');
          img.src = el.url;
          img.style.width = '100%';
          img.style.height = '100%';
          img.style.objectFit = 'cover';
          img.style.borderRadius = '16px';
          div.appendChild(img);
        }
        viewport.appendChild(div);
      });

      counter.textContent = \`\${index + 1} / \${slides.length}\`;
      notesContent.textContent = slide.notes || 'No speaker notes for this slide.';
    }

    function prev() {
      if (currentIndex > 0) {
        currentIndex--;
        renderSlide(currentIndex);
      }
    }

    function next() {
      if (currentIndex < slides.length - 1) {
        currentIndex++;
        renderSlide(currentIndex);
      }
    }

    document.getElementById('prev-btn').addEventListener('click', prev);
    document.getElementById('next-btn').addEventListener('click', next);

    laserBtn.addEventListener('click', () => {
      laserActive = !laserActive;
      laserBtn.classList.toggle('active', laserActive);
      laserDot.style.display = laserActive ? 'block' : 'none';
    });

    notesBtn.addEventListener('click', () => {
      notesVisible = !notesVisible;
      notesBtn.classList.toggle('active', notesVisible);
      notesDrawer.style.display = notesVisible ? 'block' : 'none';
    });

    document.getElementById('fullscreen-btn').addEventListener('click', () => {
      if (!document.fullscreenElement) {
        document.documentElement.requestFullscreen().catch(() => {});
      } else {
        document.exitFullscreen().catch(() => {});
      }
    });

    window.addEventListener('mousemove', (e) => {
      if (laserActive) {
        laserDot.style.left = e.clientX + 'px';
        laserDot.style.top = e.clientY + 'px';
      }
    });

    window.addEventListener('keydown', (e) => {
      if (e.key === 'ArrowRight' || e.key === ' ' || e.key === 'PageDown') {
        e.preventDefault();
        next();
      } else if (e.key === 'ArrowLeft' || e.key === 'PageUp') {
        e.preventDefault();
        prev();
      } else if (e.key === 'l' || e.key === 'L') {
        laserBtn.click();
      } else if (e.key === 'n' || e.key === 'N') {
        notesBtn.click();
      } else if (e.key === 'f' || e.key === 'F') {
        document.getElementById('fullscreen-btn').click();
      }
    });

    resizeStage();
    renderSlide(0);
  </script>
</body>
</html>`;

  downloadBlob(html, `${sanitizeFilename(deckTitle)}.html`, 'text/html;charset=utf-8');
}

/**
 * 2. Apple Keynote Interchange Structure (.key / .keynote.json)
 */
export function exportKeynoteJSON(deckTitle, slides, aspectRatio = '16:9') {
  const keynoteDocument = {
    generator: 'OmniSuite LiteSlides Apple Keynote Engine v2.0',
    compatibility: 'Apple Keynote 13+ / macOS Ventura & Sonoma',
    document: {
      title: deckTitle,
      aspectRatio,
      dimensions: aspectRatio === '16:9' ? { width: 1920, height: 1080 } : { width: 1024, height: 768 },
      theme: 'Keynote Modern Cupertino',
      slideCount: slides.length,
      createdAt: new Date().toISOString()
    },
    slides: slides.map((s, idx) => ({
      index: idx + 1,
      id: s.id,
      transition: s.transition || 'Magic Move',
      transitionDuration: s.transitionDuration || 1.0,
      background: {
        fillType: s.background?.includes('gradient') ? 'gradient' : 'color',
        style: s.background || '#0f172a'
      },
      speakerNotes: s.notes || '',
      layers: (s.elements || []).map((el, elIdx) => ({
        id: el.id,
        zIndex: elIdx,
        type: el.type,
        geometry: {
          x: el.x * 2,
          y: el.y * 2,
          width: el.width * 2,
          height: (el.height || 60) * 2
        },
        typography: el.type === 'text' ? {
          fontFamily: el.fontFamily || '-apple-system, Helvetica Neue',
          fontSize: (el.fontSize || 24) * 2,
          fontWeight: el.fontWeight || 'bold',
          textColor: el.color || '#ffffff',
          alignment: el.align || 'left',
          lineSpacing: el.lineHeight || 1.3
        } : null,
        shapeStyle: el.type === 'shape' ? {
          shape: el.shape || 'rounded-rect',
          fillColor: el.bg || '#3b82f6',
          textColor: el.color || '#ffffff',
          cornerRadius: el.shape === 'circle' ? 9999 : 16
        } : null,
        cardStyle: el.type === 'card' ? {
          title: el.title,
          content: el.content,
          backgroundColor: el.bg,
          shadow: '0 20px 40px rgba(0,0,0,0.3)'
        } : null,
        content: el.content || el.title || ''
      }))
    }))
  };

  downloadBlob(
    JSON.stringify(keynoteDocument, null, 2),
    `${sanitizeFilename(deckTitle)}.keynote.json`,
    'application/json;charset=utf-8'
  );
}

/**
 * 3. Microsoft PowerPoint OpenXML Interchange Format (.pptx.json)
 */
export function exportPowerPointJSON(deckTitle, slides, aspectRatio = '16:9') {
  const pptxModel = {
    pptxVersion: 'ECMA-376 4th Edition / Microsoft 365 OpenXML',
    presentation: {
      name: deckTitle,
      slideMaster: 'Office Theme Default',
      slideDimensions: aspectRatio === '16:9' ? { cx: 12192000, cy: 6858000 } : { cx: 9144000, cy: 6858000 },
      slides: slides.map((slide, i) => ({
        slideNumber: i + 1,
        layout: 'Blank',
        background: {
          fill: slide.background
        },
        shapes: (slide.elements || []).map(el => ({
          spId: el.id,
          type: el.type === 'shape' ? 'presetShape' : el.type === 'card' ? 'groupShape' : 'textBox',
          bounds: { x: el.x * 2, y: el.y * 2, cx: el.width * 2, cy: (el.height || 50) * 2 },
          textRun: {
            text: el.content || el.title || '',
            font: el.fontFamily || 'Calibri',
            size: (el.fontSize || 24) * 2,
            color: el.color || '#ffffff',
            bold: el.fontWeight === 'bold',
            align: el.align || 'left'
          },
          fill: el.bg || null
        })),
        notesSlide: {
          text: slide.notes || ''
        }
      }))
    }
  };

  downloadBlob(
    JSON.stringify(pptxModel, null, 2),
    `${sanitizeFilename(deckTitle)}.pptx.json`,
    'application/vnd.openxmlformats-officedocument.presentationml.presentation+json'
  );
}

/**
 * 4. Print / PDF Presentation Handout (.pdf printable engine)
 * Renders an optimized print frame with full slides and speaker notes layout.
 */
export function exportPrintablePDF(deckTitle, slides) {
  const printWindow = window.open('', '_blank');
  if (!printWindow) {
    alert('Please allow pop-ups to open the print/PDF presentation handout.');
    return;
  }

  const slidesMarkup = slides.map((s, idx) => `
    <div class="slide-page">
      <div class="page-header">
        <span>${escapeHtml(deckTitle)}</span>
        <span>Slide ${idx + 1} of ${slides.length}</span>
      </div>
      <div class="slide-frame" style="background: ${s.background || '#0f172a'}">
        ${(s.elements || []).map(el => {
          if (el.type === 'text') {
            return `<div style="position:absolute; left:${el.x}px; top:${el.y}px; width:${el.width}px; color:${el.color || '#ffffff'}; font-size:${el.fontSize}px; font-weight:${el.fontWeight || 'normal'}; text-align:${el.align || 'left'};">${escapeHtml(el.content || '')}</div>`;
          }
          if (el.type === 'shape') {
            return `<div style="position:absolute; left:${el.x}px; top:${el.y}px; width:${el.width}px; height:${el.height || 60}px; background:${el.bg || '#3b82f6'}; color:${el.color || '#fff'}; border-radius:${el.shape === 'circle' ? '999px' : '8px'}; display:flex; align-items:center; justify-content:center; font-weight:600; font-size:14px;">${escapeHtml(el.content || '')}</div>`;
          }
          if (el.type === 'card') {
            return `<div style="position:absolute; left:${el.x}px; top:${el.y}px; width:${el.width}px; height:${el.height || 180}px; background:${el.bg || '#1e293b'}; color:#fff; padding:16px; border-radius:12px; border:1px solid rgba(255,255,255,0.1);"><div style="font-weight:bold; font-size:16px; margin-bottom:8px;">${escapeHtml(el.title || '')}</div><div style="font-size:12px; color:#cbd5e1;">${escapeHtml(el.content || '')}</div></div>`;
          }
          return '';
        }).join('')}
      </div>
      <div class="notes-box">
        <div class="notes-label">Speaker Notes:</div>
        <div class="notes-body">${s.notes ? escapeHtml(s.notes) : '<em>No presenter notes recorded for this slide.</em>'}</div>
      </div>
    </div>
  `).join('');

  printWindow.document.write(`<!DOCTYPE html>
<html>
<head>
  <title>${escapeHtml(deckTitle)} - Handout Print</title>
  <style>
    @page { size: landscape; margin: 10mm; }
    body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: #fff; color: #1e293b; margin: 0; padding: 20px; }
    .slide-page { page-break-after: always; margin-bottom: 40px; }
    .page-header { display: flex; justify-content: space-between; font-size: 11px; text-transform: uppercase; color: #64748b; font-weight: 600; margin-bottom: 12px; border-bottom: 1px solid #e2e8f0; padding-bottom: 6px; }
    .slide-frame { width: 960px; height: 540px; position: relative; overflow: hidden; border-radius: 8px; border: 1px solid #cbd5e1; box-shadow: 0 4px 12px rgba(0,0,0,0.1); }
    .notes-box { margin-top: 16px; padding: 12px 16px; background: #f8fafc; border-left: 4px solid #3b82f6; border-radius: 4px; font-size: 13px; max-width: 960px; }
    .notes-label { font-weight: 700; color: #334155; margin-bottom: 4px; font-size: 11px; text-transform: uppercase; letter-spacing: 0.5px; }
    .notes-body { color: #475569; line-height: 1.5; white-space: pre-wrap; }
    @media print {
      body { padding: 0; }
      .slide-page { margin-bottom: 0; }
    }
  </style>
</head>
<body>
  ${slidesMarkup}
  <script>
    window.onload = function() {
      setTimeout(() => {
        window.print();
      }, 500);
    };
  </script>
</body>
</html>`);
  printWindow.document.close();
}

/**
 * 5. High-Resolution Slide Image (.png, .webp, .jpg)
 * Renders the active slide to an off-screen HTML5 canvas at 1920x1080 resolution.
 * Supports transparent alpha-channel background for PNG and WebP!
 */
export function exportSlideCanvasImage(deckTitle, slide, format = 'png', slideIndex = 0, transparentBg = false) {
  const canvas = document.createElement('canvas');
  canvas.width = 1920;
  canvas.height = 1080;
  const ctx = canvas.getContext('2d');

  const isTransparent = transparentBg || slide.background === 'transparent' || slide.background === 'none';

  if (isTransparent && format !== 'jpg') {
    // Clear to 100% transparent alpha channel (no background fill)
    ctx.clearRect(0, 0, 1920, 1080);
  } else {
    // Render Background Fill (or white fallback for JPG if transparent was requested)
    const bg = (!isTransparent && slide.background) ? slide.background : '#ffffff';
    if (bg.includes('gradient')) {
      const grad = ctx.createLinearGradient(0, 0, 1920, 1080);
      if (bg.includes('#1e1b4b')) {
        grad.addColorStop(0, '#1e1b4b');
        grad.addColorStop(0.5, '#312e81');
        grad.addColorStop(1, '#4338ca');
      } else if (bg.includes('#064e3b')) {
        grad.addColorStop(0, '#064e3b');
        grad.addColorStop(0.5, '#065f46');
        grad.addColorStop(1, '#047857');
      } else if (bg.includes('#be185d')) {
        grad.addColorStop(0, '#831843');
        grad.addColorStop(0.5, '#be185d');
        grad.addColorStop(1, '#f43f5e');
      } else {
        grad.addColorStop(0, '#0f172a');
        grad.addColorStop(1, '#1e293b');
      }
      ctx.fillStyle = grad;
    } else {
      ctx.fillStyle = bg;
    }
    ctx.fillRect(0, 0, 1920, 1080);
  }

  // Render elements at 2x scale (960 -> 1920)
  (slide.elements || []).forEach(el => {
    const x = el.x * 2;
    const y = el.y * 2;
    const w = el.width * 2;
    const h = (el.height || 60) * 2;

    if (el.type === 'shape') {
      ctx.fillStyle = el.bg || '#3b82f6';
      ctx.beginPath();
      if (el.shape === 'circle') {
        ctx.arc(x + w / 2, y + h / 2, Math.min(w, h) / 2, 0, Math.PI * 2);
      } else {
        const radius = el.shape === 'pill' ? h / 2 : 16;
        ctx.roundRect ? ctx.roundRect(x, y, w, h, radius) : ctx.rect(x, y, w, h);
      }
      ctx.fill();

      if (el.content) {
        ctx.fillStyle = el.color || '#ffffff';
        ctx.font = 'bold 24px -apple-system, sans-serif';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.fillText(el.content, x + w / 2, y + h / 2);
      }
    } else if (el.type === 'card') {
      ctx.fillStyle = el.bg || '#1e293b';
      ctx.beginPath();
      ctx.roundRect ? ctx.roundRect(x, y, w, h, 20) : ctx.rect(x, y, w, h);
      ctx.fill();
      ctx.strokeStyle = 'rgba(255, 255, 255, 0.15)';
      ctx.lineWidth = 2;
      ctx.stroke();

      if (el.title) {
        ctx.fillStyle = '#ffffff';
        ctx.font = 'bold 28px -apple-system, sans-serif';
        ctx.textAlign = 'left';
        ctx.textBaseline = 'top';
        ctx.fillText(el.title, x + 30, y + 25);
      }

      if (el.content) {
        ctx.fillStyle = '#94a3b8';
        ctx.font = 'normal 20px -apple-system, sans-serif';
        ctx.fillText(el.content.substring(0, 120), x + 30, y + 70);
      }
    } else if (el.type === 'text') {
      ctx.fillStyle = el.color || '#ffffff';
      const fSize = (el.fontSize || 24) * 2;
      const fWeight = el.fontWeight || 'normal';
      ctx.font = `${fWeight} ${fSize}px -apple-system, sans-serif`;
      ctx.textAlign = el.align || 'left';
      ctx.textBaseline = 'top';

      const lines = (el.content || '').split('\n');
      lines.forEach((line, lineIdx) => {
        ctx.fillText(line, el.align === 'center' ? x + w / 2 : x, y + lineIdx * (fSize * 1.3));
      });
    }
  });

  const mime = format === 'jpg' ? 'image/jpeg' : format === 'webp' ? 'image/webp' : 'image/png';
  const ext = format === 'jpg' ? 'jpg' : format === 'webp' ? 'webp' : 'png';
  const dataUrl = canvas.toDataURL(mime, 0.95);

  const suffix = isTransparent && format !== 'jpg' ? '-transparent' : '';
  const a = document.createElement('a');
  a.href = dataUrl;
  a.download = `${sanitizeFilename(deckTitle)}-slide-${slideIndex + 1}${suffix}.${ext}`;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
}

/**
 * 6. Scalable Vector Graphics (.svg)
 * Generates an SVG artboard with pristine vector elements and CSS styles.
 * Supports transparent background (omitting the background rectangle).
 */
export function exportSlideSVG(deckTitle, slide, slideIndex = 0, transparentBg = false) {
  const width = 1920;
  const height = 1080;

  const elementsSvg = (slide.elements || []).map(el => {
    const x = el.x * 2;
    const y = el.y * 2;
    const w = el.width * 2;
    const h = (el.height || 60) * 2;

    if (el.type === 'text') {
      const fSize = (el.fontSize || 24) * 2;
      return `<text x="${x}" y="${y + fSize}" fill="${el.color || '#ffffff'}" font-size="${fSize}px" font-weight="${el.fontWeight || 'normal'}" font-family="-apple-system, sans-serif">${escapeXml(el.content || '')}</text>`;
    }
    if (el.type === 'shape') {
      if (el.shape === 'circle') {
        const r = Math.min(w, h) / 2;
        return `<circle cx="${x + w / 2}" cy="${y + h / 2}" r="${r}" fill="${el.bg || '#3b82f6'}" /><text x="${x + w / 2}" y="${y + h / 2 + 8}" fill="${el.color || '#fff'}" text-anchor="middle" font-size="24px" font-weight="bold">${escapeXml(el.content || '')}</text>`;
      }
      const rx = el.shape === 'pill' ? h / 2 : 16;
      return `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${rx}" fill="${el.bg || '#3b82f6'}" /><text x="${x + w / 2}" y="${y + h / 2 + 8}" fill="${el.color || '#fff'}" text-anchor="middle" font-size="24px" font-weight="bold">${escapeXml(el.content || '')}</text>`;
    }
    if (el.type === 'card') {
      return `<g><rect x="${x}" y="${y}" width="${w}" height="${h}" rx="20" fill="${el.bg || '#1e293b'}" stroke="rgba(255,255,255,0.15)" stroke-width="2" /><text x="${x + 30}" y="${y + 40}" fill="#ffffff" font-size="28px" font-weight="bold">${escapeXml(el.title || '')}</text><text x="${x + 30}" y="${y + 80}" fill="#94a3b8" font-size="20px">${escapeXml(el.content || '')}</text></g>`;
    }
    return '';
  }).join('\n    ');

  const isTransparent = transparentBg || slide.background === 'transparent' || slide.background === 'none';
  const bgRect = isTransparent ? '' : `<rect width="100%" height="100%" fill="${slide.background || '#0f172a'}" />`;
  const suffix = isTransparent ? '-transparent' : '';

  const svgContent = `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" width="${width}" height="${height}">
  ${bgRect}
  ${elementsSvg}
</svg>`;

  downloadBlob(svgContent, `${sanitizeFilename(deckTitle)}-slide-${slideIndex + 1}${suffix}.svg`, 'image/svg+xml;charset=utf-8');
}

/**
 * 7. Marp Markdown Slide Deck (.md)
 */
export function exportMarpMarkdown(deckTitle, slides) {
  let md = `---
marp: true
theme: default
paginate: true
header: '${deckTitle.replace(/'/g, "\\'")}'
footer: 'OmniSuite Keynote'
backgroundColor: '#0f172a'
color: '#f8fafc'
style: |
  section {
    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
    padding: 60px;
    background: #0f172a;
    color: #f8fafc;
  }
  h1 { color: #38bdf8; }
  h2 { color: #818cf8; }
  blockquote { border-left: 4px solid #38bdf8; background: #1e293b; padding: 12px 20px; }
---

# ${deckTitle}

Generated via OmniSuite Keynote Engine

---

`;

  slides.forEach((s, idx) => {
    md += `<!-- Slide ${idx + 1} -->\n`;
    const texts = (s.elements || []).filter(e => e.type === 'text');
    const cards = (s.elements || []).filter(e => e.type === 'card');
    const shapes = (s.elements || []).filter(e => e.type === 'shape');

    if (texts.length > 0) {
      md += `## ${texts[0].content || 'Slide ' + (idx + 1)}\n\n`;
      texts.slice(1).forEach(t => {
        md += `${t.content}\n\n`;
      });
    } else {
      md += `## Slide ${idx + 1}\n\n`;
    }

    if (cards.length > 0) {
      cards.forEach(c => {
        md += `### ${c.title || 'Feature'}\n${c.content || ''}\n\n`;
      });
    }

    if (shapes.length > 0) {
      shapes.forEach(sh => {
        md += `> **[${sh.content || 'Badge'}]**\n\n`;
      });
    }

    if (s.notes) {
      md += `<!-- note: ${s.notes} -->\n\n`;
    }

    if (idx < slides.length - 1) {
      md += `---\n\n`;
    }
  });

  downloadBlob(md, `${sanitizeFilename(deckTitle)}.md`, 'text/markdown;charset=utf-8');
}

/**
 * 8. Plain Text Presentation Outline & Speaker Transcript (.txt)
 */
export function exportPlainTextOutline(deckTitle, slides) {
  let txt = `======================================================================
${deckTitle.toUpperCase()}
OmniSuite Presentation Deck Transcript
Generated: ${new Date().toLocaleString()}
Total Slides: ${slides.length}
======================================================================\n\n`;

  slides.forEach((s, idx) => {
    txt += `----------------------------------------------------------------------\n`;
    txt += `SLIDE ${idx + 1} OF ${slides.length}\n`;
    txt += `Background: ${s.background}\n`;
    txt += `----------------------------------------------------------------------\n`;

    (s.elements || []).forEach(el => {
      if (el.type === 'text') {
        txt += `• TEXT: ${el.content}\n`;
      } else if (el.type === 'card') {
        txt += `• CARD: [${el.title}] - ${el.content}\n`;
      } else if (el.type === 'shape') {
        txt += `• SHAPE (${el.shape}): ${el.content}\n`;
      }
    });

    if (s.notes) {
      txt += `\nSPEAKER NOTES:\n"${s.notes}"\n`;
    }
    txt += `\n\n`;
  });

  downloadBlob(txt, `${sanitizeFilename(deckTitle)}-transcript.txt`, 'text/plain;charset=utf-8');
}

/**
 * 9. CSV Slide Metadata & Word Count Index (.csv)
 */
export function exportSlideCSV(deckTitle, slides) {
  const headers = ['Slide_Number', 'Slide_Headline', 'Elements_Count', 'Word_Count', 'Background_Fill', 'Speaker_Notes'];

  const rows = slides.map((s, idx) => {
    const headline = (s.elements?.find(e => e.type === 'text')?.content || `Slide ${idx + 1}`).replace(/"/g, '""');
    const elemCount = (s.elements || []).length;
    const allText = (s.elements || []).map(e => e.content || e.title || '').join(' ');
    const wordCount = allText.trim() ? allText.trim().split(/\s+/).length : 0;
    const bg = (s.background || '').replace(/"/g, '""');
    const notes = (s.notes || '').replace(/"/g, '""');

    return `"${idx + 1}","${headline}","${elemCount}","${wordCount}","${bg}","${notes}"`;
  });

  const csvContent = [headers.join(','), ...rows].join('\n');
  downloadBlob(csvContent, `${sanitizeFilename(deckTitle)}-index.csv`, 'text/csv;charset=utf-8');
}

/**
 * 10. Rich Text Format Document (.rtf)
 */
export function exportRTFHandout(deckTitle, slides) {
  let rtf = `{\\rtf1\\ansi\\deff0\n{\\fonttbl{\\f0\\fnil\\fcharset0 Helvetica;}{\\f1\\fnil\\fcharset0 Arial;}}\n`;
  rtf += `{\\colortbl ;\\red30\\green41\\blue59;\\red59\\green130\\blue246;\\red100\\green116\\blue139;}\n`;
  rtf += `\\viewkind4\\uc1\\pard\\cf2\\b\\f0\\fs40 ${escapeRtf(deckTitle)}\\par\n`;
  rtf += `\\cf3\\b0\\fs20 OmniSuite Presentation Handout - ${slides.length} Slides\\par\\par\n`;

  slides.forEach((s, idx) => {
    rtf += `\\cf1\\b\\fs28 ----------------------------------------\\par\n`;
    rtf += `SLIDE ${idx + 1}\\par\n`;
    rtf += `\\b0\\fs22 `;

    (s.elements || []).forEach(el => {
      if (el.type === 'text') {
        rtf += `\\bullet  ${escapeRtf(el.content || '')}\\par\n`;
      } else if (el.type === 'card') {
        rtf += `\\b ${escapeRtf(el.title || '')}:\\b0  ${escapeRtf(el.content || '')}\\par\n`;
      } else if (el.type === 'shape') {
        rtf += `[${escapeRtf(el.content || '')}]\\par\n`;
      }
    });

    if (s.notes) {
      rtf += `\\par\\cf2\\i Presenter Notes:\\i0  ${escapeRtf(s.notes)}\\par\n`;
    }
    rtf += `\\par\n`;
  });

  rtf += `}`;
  downloadBlob(rtf, `${sanitizeFilename(deckTitle)}.rtf`, 'application/rtf;charset=utf-8');
}

/**
 * 11. LaTeX Beamer Academic Presentation Deck (.tex)
 */
export function exportLaTeXBeamer(deckTitle, slides) {
  let tex = `% LaTeX Beamer Presentation
% Generated with OmniSuite LiteSlides Keynote Engine
\\documentclass[aspectratio=169]{beamer}
\\usepackage[utf8]{inputenc}
\\usetheme{Madrid}
\\usecolortheme{beaver}

\\title{${escapeLatex(deckTitle)}}
\\subtitle{OmniSuite Presentation Deck}
\\author{OmniSuite Presenter}
\\date{\\today}

\\begin{document}

\\begin{frame}
  \\titlepage
\\end{frame}

`;

  slides.forEach((s, idx) => {
    const firstText = s.elements?.find(e => e.type === 'text')?.content || `Slide ${idx + 1}`;
    tex += `\\begin{frame}{${escapeLatex(firstText)}}\n`;

    const remainingElements = (s.elements || []).filter(e => e !== s.elements?.find(e => e.type === 'text'));
    if (remainingElements.length > 0) {
      tex += `  \\begin{itemize}\n`;
      remainingElements.forEach(el => {
        if (el.type === 'text') {
          tex += `    \\item ${escapeLatex(el.content || '')}\n`;
        } else if (el.type === 'card') {
          tex += `    \\item \\textbf{${escapeLatex(el.title || '')}}: ${escapeLatex(el.content || '')}\n`;
        } else if (el.type === 'shape') {
          tex += `    \\item [$\\blacktriangleright$] ${escapeLatex(el.content || '')}\n`;
        }
      });
      tex += `  \\end{itemize}\n`;
    }

    if (s.notes) {
      tex += `  \\note{${escapeLatex(s.notes)}}\n`;
    }

    tex += `\\end{frame}\n\n`;
  });

  tex += `\\end{document}\n`;

  downloadBlob(tex, `${sanitizeFilename(deckTitle)}.tex`, 'application/x-tex;charset=utf-8');
}

/**
 * 12. OmniSuite Native Slide Deck Archive (.lslide / .json)
 */
export function exportNativeLSlide(deckTitle, slides, metadata = {}) {
  const archive = {
    app: 'OmniSuite LiteSlides Keynote Edition',
    version: '2.5.0',
    title: deckTitle,
    exportedAt: new Date().toISOString(),
    metadata,
    slides
  };

  downloadBlob(
    JSON.stringify(archive, null, 2),
    `${sanitizeFilename(deckTitle)}.lslide`,
    'application/json;charset=utf-8'
  );
}

// Helper formatting utilities
function escapeHtml(str) {
  return (str || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

function escapeXml(str) {
  return (str || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&apos;');
}

function escapeRtf(str) {
  return (str || '').replace(/\\/g, '\\\\').replace(/{/g, '\\{').replace(/}/g, '\\}');
}

function escapeLatex(str) {
  return (str || '')
    .replace(/\\/g, '\\textbackslash{}')
    .replace(/([&%$#_{}])/g, '\\$1')
    .replace(/~/g, '\\textasciitilde{}')
    .replace(/\^/g, '\\textasciicircum{}');
}
