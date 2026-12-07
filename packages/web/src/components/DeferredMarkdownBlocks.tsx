import { useEffect, useState, type ComponentType, type ReactNode } from 'react';

function deferBlock<Props extends object>(load: () => Promise<ComponentType<Props>>) {
  let loaded: ComponentType<Props> | undefined;
  let pending: Promise<ComponentType<Props>> | undefined;

  return function DeferredBlock({ fallback, block }: { fallback: ReactNode; block: Props }) {
    const [Component, setComponent] = useState(() => loaded);

    useEffect(() => {
      if (Component) return;
      let active = true;
      pending ??= load().then(result => {
        loaded = result;
        return result;
      }).catch(error => {
        pending = undefined;
        throw error;
      });
      void pending.then(result => {
        if (active) setComponent(() => result);
      }).catch(error => {
        if (active) console.error('Failed to load Markdown block:', error);
      });
      return () => { active = false; };
    }, [Component]);

    return Component ? <Component {...block} /> : fallback;
  };
}

// Plain code is visible immediately and is replaced as soon as the chunk is ready.
export const DeferredSyntaxBlock = deferBlock(() =>
  import('./SyntaxHighlightedBlock').then(module => module.default),
);
export const DeferredMermaidBlock = deferBlock<{ chart: string }>(() =>
  import('./MermaidDiagram').then(module => module.MermaidDiagram),
);
