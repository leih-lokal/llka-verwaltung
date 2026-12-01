/**
 * Per-browser preference for single-key keyboard shortcuts.
 *
 * Every global shortcut in the app is an unmodified key (letter sequences,
 * "/", double Shift). WCAG 2.1.4 asks for a way to turn such shortcuts off,
 * since speech input or stray key presses can trigger them by accident.
 */

const STORAGE_KEY = 'keyboard_shortcuts_single_key_enabled';

/** Last known value; null = not read from storage yet. */
let cachedEnabled: boolean | null = null;

function readStored(): boolean {
  try {
    return localStorage.getItem(STORAGE_KEY) !== 'false';
  } catch {
    return true;
  }
}

/**
 * Whether single-key shortcuts are enabled (default: true).
 */
export function areSingleKeyShortcutsEnabled(): boolean {
  if (cachedEnabled === null) {
    cachedEnabled = readStored();
  }
  return cachedEnabled;
}

/**
 * Enable or disable single-key shortcuts. Persisted in localStorage when
 * available; otherwise the choice holds for the rest of the session.
 */
export function setSingleKeyShortcutsEnabled(enabled: boolean): void {
  cachedEnabled = enabled;
  try {
    if (enabled) {
      localStorage.removeItem(STORAGE_KEY);
    } else {
      localStorage.setItem(STORAGE_KEY, 'false');
    }
  } catch {
    // storage unavailable: the in-memory value stays
  }
}
