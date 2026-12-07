import { PrismLight as SyntaxHighlighter } from 'react-syntax-highlighter';
import { oneDark } from 'react-syntax-highlighter/dist/esm/styles/prism';
import jsLang from 'react-syntax-highlighter/dist/esm/languages/prism/javascript';
import tsLang from 'react-syntax-highlighter/dist/esm/languages/prism/typescript';
import jsxLang from 'react-syntax-highlighter/dist/esm/languages/prism/jsx';
import tsxLang from 'react-syntax-highlighter/dist/esm/languages/prism/tsx';
import sqlLang from 'react-syntax-highlighter/dist/esm/languages/prism/sql';
import mdLang from 'react-syntax-highlighter/dist/esm/languages/prism/markdown';
import bashLang from 'react-syntax-highlighter/dist/esm/languages/prism/bash';
import jsonLang from 'react-syntax-highlighter/dist/esm/languages/prism/json';
import pythonLang from 'react-syntax-highlighter/dist/esm/languages/prism/python';
import cssLang from 'react-syntax-highlighter/dist/esm/languages/prism/css';
import { CheckIcon, ClipboardIcon } from './CodeCopyIcons';
import { useCopyToClipboard } from '../hooks/useCopyToClipboard';

// Register languages for light Prism build (order matters for dependencies)
SyntaxHighlighter.registerLanguage('javascript', jsLang);
SyntaxHighlighter.registerLanguage('typescript', tsLang);
SyntaxHighlighter.registerLanguage('jsx', jsxLang);
SyntaxHighlighter.registerLanguage('tsx', tsxLang);
SyntaxHighlighter.registerLanguage('sql', sqlLang);
SyntaxHighlighter.registerLanguage('markdown', mdLang);
SyntaxHighlighter.registerLanguage('bash', bashLang);
SyntaxHighlighter.registerLanguage('json', jsonLang);
SyntaxHighlighter.registerLanguage('python', pythonLang);
SyntaxHighlighter.registerLanguage('css', cssLang);

export default function SyntaxHighlightedBlock({ language, code }: { language: string; code: string }) {
  const { copied, copy } = useCopyToClipboard();

  return (
    <div className="relative mb-4">
      <button
        onClick={() => { void copy(code.replace(/\n$/, '')); }}
        className="absolute top-2 right-2 p-1.5 rounded bg-gray-700/80 hover:bg-gray-600 text-gray-300 hover:text-white transition-colors z-10"
        title={copied ? 'Copied!' : 'Copy code'}
        type="button"
      >
        {copied ? <CheckIcon /> : <ClipboardIcon />}
      </button>
      <SyntaxHighlighter
        language={language}
        style={oneDark}
        customStyle={{ margin: 0, borderRadius: '0.5rem', fontSize: '0.875rem', paddingRight: '3rem' }}
      >
        {code.replace(/\n$/, '')}
      </SyntaxHighlighter>
    </div>
  );
}
