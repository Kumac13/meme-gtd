import type { ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { WIDE_PAGE_WIDTH } from '../utils/pageWidth';

interface ListPageLayoutProps {
  search: ReactNode;
  createTo?: string;
  createLabel?: string;
  onCreate?: () => void;
  filters?: ReactNode;
  secondaryFilters?: ReactNode;
  summary?: ReactNode;
  empty: boolean;
  emptyState: ReactNode;
  children: ReactNode;
  footer?: ReactNode;
  className?: string;
}

const createClass = 'inline-flex items-center px-4 py-2 border border-transparent rounded-md shadow-sm text-sm font-medium text-white bg-github-green-600 hover:bg-github-green-700 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-github-green-500 whitespace-nowrap';

/** Shared search/filter/result/pagination chrome for resource list pages. */
export function ListPageLayout({ search, createTo, createLabel, onCreate, filters, secondaryFilters, summary, empty, emptyState, children, footer, className = '' }: ListPageLayoutProps) {
  return <div className={`${WIDE_PAGE_WIDTH} mx-auto py-2 ${className}`.trim()}>
    <div className="flex items-center gap-2 mb-4">
      {search}
      {createLabel && (createTo
        ? <Link to={createTo} className={createClass}>{createLabel}</Link>
        : onCreate && <button type="button" onClick={onCreate} className={createClass}>{createLabel}</button>)}
    </div>
    {filters && <div className="mb-4 flex flex-wrap gap-2 items-center">{filters}</div>}
    {secondaryFilters}
    {summary && <div className="text-sm text-gray-500 mb-2">{summary}</div>}
    {empty ? emptyState : children}
    {footer}
  </div>;
}
