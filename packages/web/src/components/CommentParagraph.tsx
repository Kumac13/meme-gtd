import { isValidElement, type ReactNode } from 'react';

const GROUP_LINES = 32;
const MIN_LINES = 8;
const FONT_MEASUREMENT_SIZE = 100;
// CSS は 40em から有効にする。字形の丸めやカーニング差に余白を取る。
const MAX_MEASURED_WIDTH = 37 * FONT_MEASUREMENT_SIZE;
const JAPANESE_TEXT = /[\u3000-\u30ff\u3400-\u9fff]/;
const PLAIN_LINE = /^[\x20-\x7e\u3000-\u30ff\u3400-\u9fff\uff01-\uffef]{1,64}$/;
let measuringContext: CanvasRenderingContext2D | null | undefined;

function getMeasuringContext() {
  if (measuringContext === undefined) {
    measuringContext = document.createElement('canvas').getContext('2d');
    if (measuringContext) {
      // コメント本文は一貫してページ既定のフォントファミリを継承する。
      measuringContext.font = `${FONT_MEASUREMENT_SIZE}px ${getComputedStyle(document.documentElement).fontFamily}`;
    }
  }
  return measuringContext;
}

function groupPlainLines(children: ReactNode) {
  if (!Array.isArray(children) || children.length < MIN_LINES * 2 - 1) return;
  if (typeof document === 'undefined' || !globalThis.CSS?.supports('content-visibility', 'auto')) return;
  // モバイル表示から開く場合は、幅計測や行のグループ化も省く。
  if (!window.matchMedia('(min-width: 40rem)').matches) return;
  // remark-breaks のテキストと素の <br> が交互に並ぶ段落だけ扱う。
  if (children.length % 2 === 0) return;

  const lines = new Set<string>();
  for (let i = 0; i < children.length; i += 2) {
    const child = children[i];
    if (typeof child !== 'string') return;
    // 全角スペースは通常の空白と違ってレイアウトに残る。
    const line = child.replace(/^[ \t\r\n]+|[ \t\r\n]+$/g, '');
    if (!PLAIN_LINE.test(line) || !JAPANESE_TEXT.test(line)) return;
    if (i + 1 < children.length) {
      const br = children[i + 1];
      if (!isValidElement<Record<string, unknown>>(br) || br.type !== 'br' || Object.keys(br.props).length) return;
    }
    lines.add(line);
  }

  const context = getMeasuringContext();
  if (!context) return;
  for (const line of lines) {
    if (context.measureText(line).width > MAX_MEASURED_WIDTH) return;
  }

  const groups: ReactNode[] = [];
  for (let i = 0; i < children.length; i += GROUP_LINES * 2) {
    const group = children.slice(i, i + GROUP_LINES * 2);
    const lineCount = Math.ceil(group.length / 2);
    groups.push(
      <span key={i} className="comment-paragraph-lines" style={{ containIntrinsicBlockSize: `auto ${lineCount}lh` }}>
        {group}
      </span>,
    );
  }
  return groups;
}

export function CommentParagraph({ children }: { children?: ReactNode }) {
  const groups = groupPlainLines(children);
  return (
    <p className={`mb-2 text-gray-700 leading-relaxed${groups ? ' comment-paragraph' : ''}`}>
      {groups ?? children}
    </p>
  );
}
