import { useId, useMemo, useRef, useState, type PointerEvent } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import { FiMaximize2, FiMinus, FiPlus } from 'react-icons/fi';
import { saveMermaidDiagram } from '../utils/mermaidExport';
import { mermaidViewerPath, type MermaidViewerLocationState } from '../utils/mermaidViewerRoute';

const zoomLevels = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4, 6, 8];
const fitLevel = zoomLevels.indexOf(1);
const controlClass = 'inline-flex min-h-8 items-center gap-1 rounded px-2 text-xs font-medium text-gray-700 hover:bg-gray-100 disabled:opacity-40 focus-visible:outline-2 focus-visible:outline-blue-600';

interface MermaidDiagramViewerProps {
  chart: string;
  markup: string;
  width: number;
  height: number;
  page: boolean;
}

export function MermaidDiagramViewer({ chart, markup, width, height, page }: MermaidDiagramViewerProps) {
  const location = useLocation();
  const navigate = useNavigate();
  const openerId = useId();
  const viewportRef = useRef<HTMLDivElement>(null);
  const svgRef = useRef<HTMLDivElement>(null);
  const drag = useRef<{ pointerId: number; x: number; y: number; left: number; top: number } | null>(null);
  const [dragging, setDragging] = useState(false);
  const [level, setLevel] = useState(fitLevel);
  const [exporting, setExporting] = useState(false);
  const [error, setError] = useState('');
  const scale = zoomLevels[level];
  const diagramHtml = useMemo(() => ({ __html: markup }), [markup]);

  function openDiagram() {
    const state: MermaidViewerLocationState = {
      chart,
      source: location,
      openerId,
      scrollX: window.scrollX,
      scrollY: window.scrollY,
    };
    navigate(mermaidViewerPath, { state });
  }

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
    <div className={`mermaid-diagram flex min-w-0 flex-col overflow-hidden rounded-lg border border-gray-200 bg-white ${page ? 'min-h-0 flex-1' : 'mb-4'}`}>
      <div role="group" aria-label="Diagram controls" className="flex flex-wrap items-center gap-x-1 border-b border-gray-200 px-2 py-1">
        <button className={controlClass} type="button" aria-label="Zoom out" disabled={level === 0} onClick={() => setLevel(level - 1)}>
          <FiMinus aria-hidden="true" />
        </button>
        <output aria-label="Diagram zoom" className="min-w-10 text-center text-xs tabular-nums text-gray-600">
          {Math.round(scale * 100)}%
        </output>
        <button className={controlClass} type="button" aria-label="Zoom in" disabled={level === zoomLevels.length - 1} onClick={() => setLevel(level + 1)}>
          <FiPlus aria-hidden="true" />
        </button>
        <button className={controlClass} type="button" onClick={fitDiagram}>Fit</button>
        <div className="ml-auto flex flex-wrap gap-x-1">
          <button className={controlClass} type="button" disabled={exporting} onClick={() => void download('png')}>Save PNG</button>
          <button className={controlClass} type="button" disabled={exporting} onClick={() => void download('svg')}>Save SVG</button>
          {!page && (
            <button id={openerId} type="button" onClick={openDiagram} className={controlClass}>
              <FiMaximize2 aria-hidden="true" /> Open diagram
            </button>
          )}
        </div>
        {error && <p role="alert" className="w-full px-2 py-1 text-xs text-red-700">{error}</p>}
      </div>
      <div
        ref={viewportRef}
        role="region"
        aria-label="Diagram viewport"
        tabIndex={0}
        onPointerDown={startPan}
        onPointerMove={movePan}
        onLostPointerCapture={finishPan}
        className={`overflow-auto focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-blue-600 ${dragging ? 'cursor-grabbing select-none' : ''} ${page ? 'flex-1 [container-type:size]' : 'p-4 [container-type:inline-size]'}`}
        style={page || scale <= 1 ? undefined : { maxHeight: '70dvh' }}
      >
        <div
          ref={svgRef}
          className={`${page ? 'mx-auto' : ''} [&>svg]:block [&>svg]:h-auto! [&>svg]:w-full! [&>svg]:max-w-none! ${scale > 1 && !dragging ? 'cursor-grab' : ''}`}
          style={{ width: page ? `min(${scale * 100}cqw, ${scale * 100 * width / height}cqh)` : `min(${scale * 100}cqw, ${scale * width}px)` }}
          dangerouslySetInnerHTML={diagramHtml}
        />
      </div>
    </div>
  );
}
