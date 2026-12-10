import { Link, useLocation, useNavigate } from 'react-router-dom';
import { FiArrowLeft } from 'react-icons/fi';
import { MermaidDiagram } from '../components/MermaidDiagram';
import type { MermaidViewerLocationState } from '../utils/mermaidViewerRoute';

export default function MermaidDiagramPage() {
  const { state } = useLocation();
  const navigate = useNavigate();
  const chart = (state as MermaidViewerLocationState | null)?.chart ?? null;

  return (
    <main className="flex h-dvh min-w-0 flex-col gap-3 bg-gray-50 p-3 sm:p-5">
      <header className="flex flex-wrap items-center gap-4">
        {chart !== null ? (
          <button type="button" autoFocus onClick={() => navigate(-1)} className="inline-flex items-center gap-1 rounded px-2 py-1 text-sm text-gray-700 hover:bg-gray-200">
            <FiArrowLeft aria-hidden="true" /> Back to item
          </button>
        ) : <Link to="/memos" className="text-sm text-gray-700 underline">Back to memos</Link>}
        <h1 className="text-lg font-semibold text-gray-900">Mermaid diagram</h1>
      </header>
      {chart !== null ? <MermaidDiagram chart={chart} page /> : (
        <p className="text-sm text-gray-600">Open a diagram from an item to view it here.</p>
      )}
    </main>
  );
}
