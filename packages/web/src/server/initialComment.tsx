import { renderToStaticMarkup } from 'react-dom/server';
import { StaticRouter } from 'react-router-dom';
import { StaticCommentMarkdown } from '../utils/markdown';
import { memoDetailTitle } from '../utils/memoDetailTitle';
import { FRAME_WIDTH } from '../utils/pageWidth';

const frameClass = `${FRAME_WIDTH} mx-auto px-4 sm:px-6 lg:px-8`;
const bodyColumnClass = 'lg:pr-[21.5rem]';

export function renderInitialComment(bodyMd: string): string {
  return renderToStaticMarkup(
    <StaticRouter location="/">
      <div className={`${frameClass} pb-4`}>
        <div className={bodyColumnClass}>
          <div className="rounded-lg border border-gray-200 bg-white p-4 prose prose-sm max-w-none [overflow-wrap:anywhere]">
            <StaticCommentMarkdown content={bodyMd} />
          </div>
        </div>
      </div>
    </StaticRouter>,
  );
}

export function renderInitialCommentHeader({
  title,
  issueBodyMd,
  issueType,
  issueId,
  commentCount,
}: {
  title: string | null;
  issueBodyMd: string;
  issueType: 'task' | 'memo' | 'article';
  issueId: number;
  commentCount: number;
}): string {
  const itemTitle = issueType === 'memo' ? memoDetailTitle(issueBodyMd) : title;
  return renderToStaticMarkup(
    <header className={`${frameClass} pt-4`}>
      <div className={bodyColumnClass}>
        <h1 className="mb-4 text-2xl font-bold text-gray-900 [overflow-wrap:anywhere]">
          {itemTitle || (issueType === 'article' ? 'Article' : 'Task')}
          <span className="ml-2 font-normal text-gray-500">#{issueId}</span>
        </h1>
        <h2 className="mb-4 text-xl font-bold text-gray-900">Comments ({commentCount})</h2>
      </div>
    </header>,
  );
}
