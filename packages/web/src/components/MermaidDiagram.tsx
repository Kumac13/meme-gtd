import { useEffect, useState } from 'react';
import mermaid from 'mermaid';
import { MermaidDiagramOverlay, MermaidDiagramViewer } from './MermaidDiagramViewer';
import { diagramSize } from '../utils/mermaidExport';

let mermaidInitialized = false;
let nextDiagramId = 0;

function initializeMermaid() {
  if (mermaidInitialized) return;
  mermaid.initialize({
    startOnLoad: false,
    securityLevel: 'strict',
    theme: 'default',
    suppressErrorRendering: true,
  });
  mermaidInitialized = true;
}

interface RenderedMermaidDiagramProps {
  chart: string;
  onOpen?: (button: HTMLButtonElement) => void;
}

function RenderedMermaidDiagram({ chart, onOpen }: RenderedMermaidDiagramProps) {
  const [error, setError] = useState<string | null>(null);
  const [diagram, setDiagram] = useState<{ markup: string; width: number; height: number } | null>(null);

  useEffect(() => {
    initializeMermaid();
    let active = true;

    async function renderDiagram() {
      try {
        const { svg: markup } = await mermaid.render(`mermaid-${++nextDiagramId}`, chart);
        if (!active) return;
        const svg = new DOMParser().parseFromString(markup, 'text/html').querySelector('svg');
        if (!svg) throw new Error('Missing diagram SVG');
        setDiagram({ markup, ...diagramSize(svg) });
      } catch (err) {
        if (!active) return;
        console.error('Mermaid rendering error:', err);
        setError(err instanceof Error ? err.message : 'Failed to render diagram');
      }
    }

    void renderDiagram();
    return () => { active = false; };
  }, [chart]);

  if (error) {
    return (
      <div className="mb-4">
        <pre className="bg-gray-900 text-gray-100 py-3 px-4 rounded-lg overflow-x-auto text-sm font-mono">
          <code>{chart}</code>
        </pre>
        <div className="mt-2 p-2 bg-red-50 border border-red-200 rounded text-xs text-red-700 font-mono overflow-x-auto">
          <span className="font-bold">Invalid Mermaid:</span> {error}
        </div>
      </div>
    );
  }

  if (!diagram) return <p role="status">Loading diagram…</p>;
  return <MermaidDiagramViewer {...diagram} onOpen={onOpen} />;
}

function MermaidDiagramBlock({ chart }: { chart: string }) {
  const [opener, setOpener] = useState<HTMLButtonElement | null>(null);
  return (
    <>
      <RenderedMermaidDiagram chart={chart} onOpen={setOpener} />
      {opener && (
        <MermaidDiagramOverlay opener={opener} onClose={() => setOpener(null)}>
          <RenderedMermaidDiagram chart={chart} />
        </MermaidDiagramOverlay>
      )}
    </>
  );
}

export function MermaidDiagram({ chart }: { chart: string }) {
  return <MermaidDiagramBlock key={chart} chart={chart} />;
}
