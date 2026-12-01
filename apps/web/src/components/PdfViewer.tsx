import * as pdfjsLib from 'pdfjs-dist';
// Import worker correctly for Vite
import pdfWorker from 'pdfjs-dist/build/pdf.worker.min.mjs?url';
import type { CSSProperties, RefObject } from 'react';
import { useEffect, useRef, useState } from 'react';
import { useEditorStore } from '@/stores/editorStore';

// Set worker to local bundled file
pdfjsLib.GlobalWorkerOptions.workerSrc = pdfWorker;

// Track loaded fonts globally
const loadedFontFaces = new Set<string>();

// Keep the backing canvas within 64 MiB of RGBA pixels at large zoom levels.
const MAX_CANVAS_PIXELS = 2 ** 24;
const MAX_CANVAS_DIMENSION = 32767;

interface EditableTextLayerProps {
  pageWidth: number;
  pageHeight: number;
  scale: number;
}

export function EditableTextLayer({ pageWidth, pageHeight, scale }: EditableTextLayerProps) {
  const { document, currentPage, editingItemId, setEditingItemId, updateTextItem } =
    useEditorStore();

  const inputRef = useRef<HTMLInputElement>(null);

  const page = document?.pages[currentPage];

  useEffect(() => {
    if (editingItemId && inputRef.current) {
      inputRef.current.focus();
      inputRef.current.select();
    }
  }, [editingItemId]);

  const finishEditing = (id: string, value: string) => {
    updateTextItem(id, value);
    setEditingItemId(null);
  };

  const handleInputKeyDown = (event: React.KeyboardEvent<HTMLInputElement>, id: string) => {
    if (event.key !== 'Enter' && event.key !== 'Escape') return;
    event.preventDefault();
    if (event.key === 'Enter') {
      finishEditing(id, event.currentTarget.value);
    } else {
      setEditingItemId(null);
    }
    requestAnimationFrame(() => window.document.getElementById(`pdf-text-${id}`)?.focus());
  };

  if (!page) return null;

  return (
    <div
      className="text-overlay"
      style={{
        width: pageWidth * scale,
        height: pageHeight * scale,
      }}
    >
      {/* biome-ignore lint/complexity/noExcessiveCognitiveComplexity: Legacy complexity for rendering text items */}
      {page.textItems.map((item) => {
        const isEditing = editingItemId === item.id;
        const scaledX = item.x * scale;
        const scaledY = item.y * scale;
        const scaledFontSize = item.fontSize * scale;

        // Original width from backend (stable)
        const originalScaledWidth = item.width * scale;

        // Dynamic width based on current text (for non-numeric display)
        const dynamicScaledWidth = Math.max(
          originalScaledWidth,
          scaledFontSize * item.text.length * 0.6,
        );

        const scaledHeight = item.height * scale + 4;

        // Check if ORIGINAL text is numeric (for right alignment)
        // Use originalText if available, otherwise current text
        const textToCheck = item.originalText || item.text;
        const isNumeric = /^[\d.,\s]+$/.test(textToCheck.trim()) && textToCheck.trim().length > 0;

        // Calculate right position using ORIGINAL width (stable anchor point)
        const rightPos = pageWidth * scale - (scaledX + originalScaledWidth);

        // For numeric items, use original width to keep right edge stable
        const displayWidth = isNumeric ? originalScaledWidth : dynamicScaledWidth;

        const className = `text-item ${item.isModified ? 'modified' : ''}`;
        const style: CSSProperties = {
          // Conditional positioning: Right align for numbers, Left for others
          ...(isNumeric
            ? {
                right: rightPos,
                left: 'auto',
                textAlign: 'right',
              }
            : {
                left: scaledX,
                right: 'auto',
                textAlign: 'left',
              }),
          top: scaledY - scaledFontSize,
          fontSize: scaledFontSize,
          // For numeric items: auto width lets content determine size (grows left)
          // Add extra padding-left for modified items to cover original text
          width: isNumeric ? 'auto' : displayWidth,
          minWidth: isNumeric ? originalScaledWidth : displayWidth,
          // For modified numeric items, add left padding to cover original text when new text is longer
          paddingLeft:
            isNumeric &&
            item.isModified &&
            item.text.length > (item.originalText?.length || item.text.length)
              ? `${
                  (item.text.length - (item.originalText?.length || item.text.length)) *
                  scaledFontSize *
                  0.55
                }px`
              : 0,
          height: scaledHeight,
          lineHeight: `${scaledHeight}px`,
          backgroundColor: item.isModified || isEditing ? 'white' : 'transparent',

          color: item.isModified ? '#000000' : 'transparent',

          fontFamily: loadedFontFaces.has(item.fontName)
            ? `"${item.fontName}", Arial, sans-serif`
            : 'Arial, Helvetica, sans-serif',

          // Revert weight/spacing to normal
          fontWeight: item.fontName.toLowerCase().includes('bold') ? 'bold' : 'normal',

          letterSpacing: 'normal',

          borderRadius: '2px',
          display: 'flex',
          alignItems: 'center',
          justifyContent: isNumeric ? 'flex-end' : 'flex-start',
        };
        return isEditing ? (
          <div key={item.id} className={`${className} editing`} style={style}>
            <input
              ref={inputRef}
              type="text"
              aria-label="Teks PDF"
              defaultValue={item.text}
              onBlur={(event) => finishEditing(item.id, event.currentTarget.value)}
              onKeyDown={(event) => handleInputKeyDown(event, item.id)}
              className="edit-input"
              style={{
                fontSize: 'inherit',
                lineHeight: 'inherit',
                fontFamily: 'inherit',
                fontWeight: 'inherit',
                letterSpacing: 'inherit',
                // Tweak: Use slightly softer black to match PDF antialiasing look
                color: '#1a1a1a',
                // Transparent background - original PDF shows through
                backgroundColor: 'transparent',
                border: 'none',
                borderRadius: '2px',
                outline: 'none',
                width: isNumeric ? 'auto' : '100%',
                minWidth: '100%',
                textAlign: isNumeric ? 'right' : 'left',
                padding: 0,
                margin: 0,
              }}
            />
          </div>
        ) : (
          <button
            key={item.id}
            id={`pdf-text-${item.id}`}
            type="button"
            className={className}
            style={style}
            onClick={() => setEditingItemId(item.id)}
          >
            <span style={{ width: '100%', textAlign: isNumeric ? 'right' : 'left' }}>
              {item.text}
            </span>
          </button>
        );
      })}
    </div>
  );
}

interface PdfViewerProps {
  file: File;
  password?: string | null;
  readOnly?: boolean;
  fitTo?: RefObject<HTMLElement | null>;
  standalonePage?: number;
}

export function PdfViewer({
  file,
  password,
  readOnly = false,
  fitTo,
  standalonePage,
}: PdfViewerProps) {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const [pdfDoc, setPdfDoc] = useState<pdfjsLib.PDFDocumentProxy>();
  const [loadFailed, setLoadFailed] = useState(false);
  const [pageSize, setPageSize] = useState({ width: 0, height: 0 });
  const [availableWidth, setAvailableWidth] = useState(0);
  const [pixelRatio, setPixelRatio] = useState(() => pdfjsLib.OutputScale.pixelRatio);

  const currentPage = useEditorStore((state) => standalonePage ?? state.currentPage);
  const zoom = useEditorStore((state) => (standalonePage === undefined ? state.zoom : 1));
  const document = useEditorStore((state) =>
    standalonePage === undefined ? state.document : null,
  );

  useEffect(() => {
    const resolution = window.matchMedia(`(resolution: ${pixelRatio}dppx)`);
    const updateRatio = () => setPixelRatio(pdfjsLib.OutputScale.pixelRatio);
    resolution.addEventListener('change', updateRatio);
    window.addEventListener('resize', updateRatio);
    return () => {
      resolution.removeEventListener('change', updateRatio);
      window.removeEventListener('resize', updateRatio);
    };
  }, [pixelRatio]);

  useEffect(() => {
    if (!fitTo?.current) return;
    const observer = new ResizeObserver(([entry]) => {
      if (entry) setAvailableWidth(Math.floor(entry.contentRect.width));
    });
    observer.observe(fitTo.current);
    return () => observer.disconnect();
  }, [fitTo]);

  // Load PDF document
  useEffect(() => {
    let active = true;
    let loadingTask: ReturnType<typeof pdfjsLib.getDocument> | undefined;

    const loadPdf = async () => {
      try {
        const arrayBuffer = await file.arrayBuffer();
        if (!active) return;
        loadingTask = pdfjsLib.getDocument({
          data: arrayBuffer,
          password: password || undefined,
        });
        const pdfDoc = await loadingTask.promise;
        if (active) setPdfDoc(pdfDoc);
      } catch (err) {
        if (active) {
          setLoadFailed(true);
          console.error('Error loading PDF in viewer:', err);
        }
      }
    };

    loadPdf();
    return () => {
      active = false;
      void loadingTask?.destroy().catch((err: unknown) => {
        console.error('Error closing PDF in viewer:', err);
      });
    };
  }, [file, password]);

  // Render current page
  useEffect(() => {
    if (!pdfDoc || !canvasRef.current) return;

    let renderTask: pdfjsLib.RenderTask | null = null;
    let isCancelled = false;

    // biome-ignore lint/complexity/noExcessiveCognitiveComplexity: Legacy complexity for rendering pages via pdf.js
    const renderPage = async () => {
      try {
        const page = await pdfDoc.getPage(currentPage + 1);

        if (isCancelled) return;

        const width = page.getViewport({ scale: 1 }).width;
        const fit = availableWidth > 0 ? Math.min(1, availableWidth / width) : 1;
        const viewport = page.getViewport({ scale: zoom * fit });

        const canvas = canvasRef.current;
        if (!canvas || isCancelled) return;

        const context = canvas.getContext('2d');
        if (!context) return;

        // The edit overlay uses CSS pixels. Render more pixels without changing its geometry.
        const outputScale = new pdfjsLib.OutputScale();
        outputScale.sx = pixelRatio;
        outputScale.sy = pixelRatio;
        outputScale.limitCanvas(
          viewport.width,
          viewport.height,
          MAX_CANVAS_PIXELS,
          MAX_CANVAS_DIMENSION,
        );
        canvas.width = Math.max(1, Math.floor(viewport.width * outputScale.sx));
        canvas.height = Math.max(1, Math.floor(viewport.height * outputScale.sy));
        canvas.style.width = `${viewport.width}px`;
        canvas.style.height = `${viewport.height}px`;

        setPageSize({
          width: viewport.width / zoom,
          height: viewport.height / zoom,
        });

        if (isCancelled) return;

        renderTask = page.render({
          canvasContext: context,
          viewport,
          canvas: canvas,
          transform: [canvas.width / viewport.width, 0, 0, canvas.height / viewport.height, 0, 0],
        });

        await renderTask.promise;
      } catch (err: unknown) {
        // Ignore cancellation errors
        if (err instanceof Error && err.message.includes('Rendering cancelled')) {
          return;
        }
        // Also ignore the specific canvas conflict error during cleanup
        if (err instanceof Error && err.message.includes('Cannot use the same canvas')) {
          return;
        }
        console.error('Error rendering PDF page:', err);
      }
    };

    renderPage();

    // Cleanup function to cancel any in-progress render
    return () => {
      isCancelled = true;
      if (renderTask) {
        renderTask.cancel();
      }
    };
  }, [pdfDoc, currentPage, zoom, availableWidth, pixelRatio]);

  if (!pdfDoc) {
    return loadFailed ? (
      <p role="alert">Gagal menampilkan PDF.</p>
    ) : (
      <p role="status">Membuka PDF…</p>
    );
  }

  return (
    <div className="pdf-canvas-wrapper">
      <canvas ref={canvasRef} className="block rounded-lg shadow-2xl" />
      {!readOnly && document && pageSize.width > 0 && (
        <EditableTextLayer pageWidth={pageSize.width} pageHeight={pageSize.height} scale={zoom} />
      )}
    </div>
  );
}
