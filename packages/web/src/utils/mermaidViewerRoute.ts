import type { Location } from 'react-router-dom';

export const mermaidViewerPath = '/mermaid';

export interface MermaidViewerLocationState {
  chart: string;
  source: Location;
  openerId: string;
  scrollX: number;
  scrollY: number;
}
