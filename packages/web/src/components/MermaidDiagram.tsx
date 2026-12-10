import { useEffect, useState } from 'react';
import mermaid from 'mermaid';
import { MermaidDiagramViewer } from './MermaidDiagramViewer';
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

interface MermaidDiagramProps {
  chart: string;
  page?: boolean;
}

function RenderedMermaidDiagram({ chart, page = false }: MermaidDiagramProps) {
  const [error, setError] = useState<string | null>(null);
  const [diagram, setDiagram] = useState<{ markup: string; width: number; height: number } | null>(null);

  useEffect(() => {
    initializeMermaid();
    let active = true;

    async function renderDiagram() {
      try {
        const id = `mermaid-${++nextDiagramId}`;
        const { svg: markup } = await mermaid.render(id, chart);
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

  if (!diagram) return <p role="status" className="mb-4 text-sm text-gray-600">Loading diagram…</p>;
  return <MermaidDiagramViewer chart={chart} page={page} {...diagram} />;
}

export function MermaidDiagram(props: MermaidDiagramProps) {
  return <RenderedMermaidDiagram key={props.chart} {...props} />;
}
