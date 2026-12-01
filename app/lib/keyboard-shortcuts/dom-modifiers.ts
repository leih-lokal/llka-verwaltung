import { modifier } from 'ember-modifier';

/** Focuses the element when it is inserted (unless `enabled` is false). */
export const autofocus = modifier(
  (element: HTMLElement, [enabled = true]: [boolean?]) => {
    if (enabled) element.focus();
  },
);

/** Scrolls the element into view while `selected` is true. */
export const scrollIntoViewWhen = modifier(
  (element: HTMLElement, [selected]: [boolean]) => {
    if (selected) {
      element.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
    }
  },
);

/** Document-level keydown listener for as long as the element is rendered. */
export const onDocumentKeydown = modifier(
  (_element: Element, [handler]: [(event: KeyboardEvent) => void]) => {
    document.addEventListener('keydown', handler);
    return () => document.removeEventListener('keydown', handler);
  },
);

const TABBABLE =
  'a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])';

/**
 * Keeps Tab inside the enclosing dialog, as Radix does for the React
 * dialogs; ui/dialog.gts has no focus trap of its own.
 */
export const trapFocus = modifier((element: HTMLElement) => {
  const container =
    element.closest<HTMLElement>('[data-slot="dialog-content"]') ?? element;

  const handler = (event: KeyboardEvent) => {
    if (event.key !== 'Tab' || event.defaultPrevented) return;
    const tabbable = [...container.querySelectorAll<HTMLElement>(TABBABLE)];
    const first = tabbable[0];
    const last = tabbable[tabbable.length - 1];
    if (!first || !last) return;

    const active = document.activeElement;
    const outside = !active || !container.contains(active);
    if (event.shiftKey && (outside || active === first)) {
      event.preventDefault();
      last.focus();
    } else if (
      !event.shiftKey &&
      (outside || active === last || active === container)
    ) {
      event.preventDefault();
      first.focus();
    }
  };

  document.addEventListener('keydown', handler);
  return () => document.removeEventListener('keydown', handler);
});
