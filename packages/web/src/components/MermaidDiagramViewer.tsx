import { useId, useLayoutEffect, useMemo, useRef, useState, type KeyboardEvent, type PointerEvent, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { FiMaximize2, FiMinus, FiPlus, FiX } from 'react-icons/fi';
import { saveMermaidDiagram } from '../utils/mermaidExport';
import styles from './MermaidDiagramViewer.module.css';

const zoomLevels = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4, 6, 8];
const fitLevel = zoomLevels.indexOf(1);

interface MermaidDiagramViewerProps {
  markup: string;
  width: number;
  height: number;
  onOpen?: (button: HTMLButtonElement) => void;
}

export function MermaidDiagramViewer({ markup, width, height, onOpen }: MermaidDiagramViewerProps) {
  const viewportRef = useRef<HTMLDivElement>(null);
  const svgRef = useRef<HTMLDivElement>(null);
  const drag = useRef<{ pointerId: number; x: number; y: number; left: number; top: number } | null>(null);
  const [dragging, setDragging] = useState(false);
  const [level, setLevel] = useState(fitLevel);
  const [exporting, setExporting] = useState(false);
  const [error, setError] = useState('');
  const scale = zoomLevels[level];
  const diagramHtml = useMemo(() => ({ __html: markup }), [markup]);
  const inline = onOpen !== undefined;

  function startPan(event: PointerEvent<HTMLDivElement>) {
    const viewport = event.currentTarget;
    if (event.button !== 0 || event.pointerType === 'touch' ||
        (viewport.scrollWidth <= viewport.clientWidth && viewport.scrollHeight <= viewport.clientHeight)) return;
    drag.current = {
      pointerId: event.pointerId, x: event.clientX, y: event.clientY,
      left: viewport.scrollLeft, top: viewport.scrollTop,
    };
    viewport.setPointerCapture(event.pointerId);
    setDragging(true);
  }

  function movePan(event: PointerEvent<HTMLDivElement>) {
    const gesture = drag.current;
    if (gesture?.pointerId !== event.pointerId) return;
    event.currentTarget.scrollLeft = gesture.left - (event.clientX - gesture.x);
    event.currentTarget.scrollTop = gesture.top - (event.clientY - gesture.y);
  }

  function finishPan(event: PointerEvent<HTMLDivElement>) {
    if (drag.current?.pointerId !== event.pointerId) return;
    drag.current = null;
    setDragging(false);
  }

  function fitDiagram() {
    setLevel(fitLevel);
    viewportRef.current?.scrollTo({ left: 0, top: 0 });
  }

  async function download(format: 'svg' | 'png') {
    const svg = svgRef.current?.querySelector('svg');
    if (!svg || exporting) return;
    setExporting(true);
    setError('');
    try {
      await saveMermaidDiagram(svg, format);
    } catch (err) {
      console.error('Mermaid export error:', err);
      setError(`Could not save ${format.toUpperCase()}.`);
    } finally {
      setExporting(false);
    }
  }

  return (
    <div className={`mermaid-diagram ${styles.viewer} ${inline ? styles.inline : styles.full}`}>
      <div role="group" aria-label="Diagram controls" className={styles.toolbar}>
        <button className={styles.control} type="button" aria-label="Zoom out" disabled={level === 0} onClick={() => setLevel(level - 1)}>
          <FiMinus aria-hidden="true" />
        </button>
        <output aria-label="Diagram zoom" className={styles.zoom}>{Math.round(scale * 100)}%</output>
        <button className={styles.control} type="button" aria-label="Zoom in" disabled={level === zoomLevels.length - 1} onClick={() => setLevel(level + 1)}>
          <FiPlus aria-hidden="true" />
        </button>
        <button className={styles.control} type="button" onClick={fitDiagram}>Fit</button>
        <div className={styles.actions}>
          <button className={styles.control} type="button" disabled={exporting} onClick={() => void download('png')}>Save PNG</button>
          <button className={styles.control} type="button" disabled={exporting} onClick={() => void download('svg')}>Save SVG</button>
          {onOpen && (
            <button type="button" onClick={(event) => onOpen(event.currentTarget)} className={styles.control}>
              <FiMaximize2 aria-hidden="true" /> Open diagram
            </button>
          )}
        </div>
        {error && <p role="alert" className={styles.error}>{error}</p>}
      </div>
      <div
        ref={viewportRef}
        role="region"
        aria-label="Diagram viewport"
        tabIndex={0}
        onPointerDown={startPan}
        onPointerMove={movePan}
        onLostPointerCapture={finishPan}
        className={`${styles.viewport} ${dragging ? styles.dragging : ''}`}
        style={inline && scale > 1 ? { maxHeight: '70dvh' } : undefined}
      >
        <div
          ref={svgRef}
          className={`${styles.svg} ${scale > 1 && !dragging ? styles.grab : ''}`}
          style={{ width: inline ? `min(${scale * 100}cqw, ${scale * width}px)` : `min(${scale * 100}cqw, ${scale * 100 * width / height}cqh)` }}
          dangerouslySetInnerHTML={diagramHtml}
        />
      </div>
    </div>
  );
}

interface MermaidDiagramOverlayProps {
  opener: HTMLButtonElement;
  onClose: () => void;
  children: ReactNode;
}

export function MermaidDiagramOverlay({ opener, onClose, children }: MermaidDiagramOverlayProps) {
  const titleId = useId();
  const overlayRef = useRef<HTMLDivElement>(null);
  const closeRef = useRef<HTMLButtonElement>(null);

  useLayoutEffect(() => {
    const overlay = overlayRef.current;
    const root = document.getElementById('root');
    const previousInert = root?.inert;
    overlay?.showPopover?.();
    if (root) root.inert = true;
    closeRef.current?.focus({ preventScroll: true });
    return () => {
      overlay?.hidePopover?.();
      if (root) root.inert = previousInert ?? false;
      opener.focus({ preventScroll: true });
    };
  }, [opener]);

  function handleKeyDown(event: KeyboardEvent<HTMLDivElement>) {
    if (event.key === 'Escape') {
      event.preventDefault();
      event.stopPropagation();
      onClose();
      return;
    }
    if (event.key !== 'Tab') return;
    const focusable = event.currentTarget.querySelectorAll<HTMLElement>('button:not(:disabled), [tabindex="0"]');
    const first = focusable[0];
    const last = focusable[focusable.length - 1];
    if (event.shiftKey && document.activeElement === first) {
      event.preventDefault();
      last?.focus();
    } else if (!event.shiftKey && document.activeElement === last) {
      event.preventDefault();
      first?.focus();
    }
  }

  return createPortal(
    <div
      ref={overlayRef}
      popover="manual"
      role="dialog"
      aria-modal="true"
      aria-labelledby={titleId}
      onKeyDown={handleKeyDown}
      className={styles.overlay}
    >
      <div className={styles.overlayHeader}>
        <h2 id={titleId}>Mermaid diagram</h2>
        <button ref={closeRef} type="button" className={styles.control} onClick={onClose}>
          <FiX aria-hidden="true" /> Close diagram
        </button>
      </div>
      {children}
    </div>,
    document.body,
  );
}
