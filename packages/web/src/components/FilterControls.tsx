import { useEffect, useId, useRef, useState, type KeyboardEvent, type ReactNode } from 'react';
import { useOutsideClick } from '../hooks/useOutsideClick';

interface ToggleFilterButtonProps {
  active: boolean;
  onToggle: () => void;
  children: ReactNode;
}

export function ToggleFilterButton({ active, onToggle, children }: ToggleFilterButtonProps) {
  const stateClass = active ? 'bg-github-green-600 text-white' : 'bg-gray-100 text-gray-700 hover:bg-gray-200';
  return (
    <button
      type="button"
      onClick={onToggle}
      className={`px-3 py-1 rounded-md text-sm font-medium transition-colors ${stateClass}`}
    >
      {children}
    </button>
  );
}

/** Shared multi-select row for filter popovers. */
export function FilterOption({ selected, onToggle, children }: { selected: boolean; onToggle: () => void; children: ReactNode }) {
  return <button type="button" role="menuitemcheckbox" aria-checked={selected} onClick={onToggle} className="w-full text-left px-3 py-2 text-sm hover:bg-gray-50 flex items-center gap-2">
    <svg className="w-4 h-4 shrink-0" viewBox="0 0 20 20" fill={selected ? 'currentColor' : 'none'}>
      {selected
        ? <Checkmark />
        : <rect x="3" y="3" width="14" height="14" rx="2" stroke="currentColor" strokeWidth="1.5" className="text-gray-300" />}
    </svg>
    {children}
  </button>;
}

interface FilterDropdownProps {
  label: ReactNode;
  active: boolean;
  onClear: () => void;
  children: ReactNode | ((close: () => void) => ReactNode);
  panelClassName?: string;
}

/** Shared trigger, outside-dismiss, clear action and popover shell for list filters. */
export function FilterDropdown({ label, active, onClear, children, panelClassName = 'min-w-[280px]' }: FilterDropdownProps) {
  const [open, setOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);
  useOutsideClick(rootRef, open, () => setOpen(false));

  return <div className="relative" ref={rootRef}>
    <button type="button" onClick={() => setOpen((value) => !value)} className={`${dropdownTriggerClass} ${active ? 'bg-github-green-600 text-white' : inactiveTriggerClass}`}>
      {label}<DropdownChevron />
    </button>
    {open && <div className={`${dropdownPanelClass} top-full left-0 mt-1 ${panelClassName}`}>
      {active && <button type="button" onClick={() => { onClear(); setOpen(false); }} className="w-full text-left px-3 py-2 text-sm text-gray-500 hover:bg-gray-50 border-b border-gray-100">Clear</button>}
      {typeof children === 'function' ? children(() => setOpen(false)) : children}
    </div>}
  </div>;
}

const dropdownTriggerClass = 'px-3 py-1 rounded-md text-sm font-medium transition-colors inline-flex items-center gap-1';
const inactiveTriggerClass = 'bg-gray-100 text-gray-700 hover:bg-gray-200';
const dropdownPanelClass = 'absolute bg-white border border-gray-200 rounded-md shadow-lg z-10';
const menuFocusClass = 'focus:outline-hidden focus-visible:outline-solid focus-visible:outline-2 focus-visible:outline-github-green-600';

function DropdownChevron() {
  return <svg aria-hidden="true" className="w-3 h-3" fill="none" stroke="currentColor" viewBox="0 0 24 24">
    <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M19 9l-7 7-7-7" />
  </svg>;
}

function Checkmark() {
  return <path className="text-github-green-600" fillRule="evenodd" d="M16.707 5.293a1 1 0 010 1.414l-8 8a1 1 0 01-1.414 0l-4-4a1 1 0 011.414-1.414L8 12.586l7.293-7.293a1 1 0 011.414 0z" clipRule="evenodd" />;
}

interface ItemsPerPageMenuProps<Size extends number> {
  sizes: readonly Size[];
  size: Size;
  onChange: (size: Size) => void;
}

export function ItemsPerPageMenu<Size extends number>({ sizes, size, onChange }: ItemsPerPageMenuProps<Size>) {
  const labelId = useId();
  const valueId = useId();
  const menuId = useId();
  const [open, setOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);
  const triggerRef = useRef<HTMLButtonElement>(null);
  const optionsRef = useRef<Array<HTMLButtonElement | null>>([]);
  const openingIndex = useRef(0);
  useOutsideClick(rootRef, open, () => setOpen(false));

  useEffect(() => {
    if (open) optionsRef.current[openingIndex.current]?.focus({ preventScroll: true });
  }, [open]);

  const openMenu = (index: number) => {
    openingIndex.current = index;
    setOpen(true);
  };

  const closeMenu = () => {
    setOpen(false);
    triggerRef.current?.focus({ preventScroll: true });
  };

  const handleOptionKeyDown = (event: KeyboardEvent<HTMLButtonElement>, index: number) => {
    switch (event.key) {
      case 'ArrowUp':
        event.preventDefault();
        optionsRef.current[(index - 1 + sizes.length) % sizes.length]?.focus({ preventScroll: true });
        break;
      case 'ArrowDown':
        event.preventDefault();
        optionsRef.current[(index + 1) % sizes.length]?.focus({ preventScroll: true });
        break;
      case 'Escape':
        event.preventDefault();
        closeMenu();
        break;
      case 'Tab':
        closeMenu();
        break;
    }
  };

  return (
    <div
      className="relative flex shrink-0 items-center gap-2"
      ref={rootRef}
      onBlur={(event) => {
        if (event.relatedTarget && !event.currentTarget.contains(event.relatedTarget)) setOpen(false);
      }}
    >
      <span id={labelId} className="text-sm text-gray-500">Items per page</span>
      <button
        type="button"
        ref={triggerRef}
        aria-labelledby={`${labelId} ${valueId}`}
        aria-haspopup="menu"
        aria-expanded={open}
        aria-controls={open ? menuId : undefined}
        onClick={() => {
          if (open) closeMenu();
          else openMenu(sizes.indexOf(size));
        }}
        onKeyDown={(event) => {
          if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
            event.preventDefault();
            openMenu(event.key === 'ArrowDown' ? 0 : sizes.length - 1);
          } else if (event.key === 'Escape' && open) {
            event.preventDefault();
            closeMenu();
          }
        }}
        className={`${dropdownTriggerClass} ${inactiveTriggerClass} ${menuFocusClass} focus-visible:outline-offset-2`}
      >
        <span id={valueId}>{size}</span><DropdownChevron />
      </button>
      {open && <div role="menu" id={menuId} aria-labelledby={labelId} className={`${dropdownPanelClass} bottom-full right-0 mb-1 w-[120px] overflow-hidden`}>
        {sizes.map((option, index) => (
          <button
            key={option}
            type="button"
            role="menuitemradio"
            tabIndex={-1}
            aria-checked={option === size}
            ref={(element) => { optionsRef.current[index] = element; }}
            onClick={() => {
              closeMenu();
              onChange(option);
            }}
            onKeyDown={(event) => handleOptionKeyDown(event, index)}
            className={`flex w-full items-center gap-2 px-3 py-2 text-left text-sm hover:bg-gray-50 ${menuFocusClass} focus-visible:-outline-offset-2`}
          >
            <svg aria-hidden="true" className="w-4 h-4 shrink-0" viewBox="0 0 20 20" fill="currentColor">
              {option === size && <Checkmark />}
            </svg>
            {option}
          </button>
        ))}
      </div>}
    </div>
  );
}
