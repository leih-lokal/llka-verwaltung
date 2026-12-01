import Service from '@ember/service';
import { tracked } from '@glimmer/tracking';

const STORAGE_KEY_CURRENT = 'current_employee_name';
const STORAGE_KEY_HISTORY = 'employee_name_history';
const MAX_HISTORY_SIZE = 5;
const IDENTITY_TTL = 12 * 60 * 60 * 1000;
const EXPIRY_CHECK_INTERVAL = 60 * 1000;

interface IdentityWithTimestamp {
  value: string;
  timestamp: number;
}

function loadIdentityFromStorage(): string | null {
  try {
    const stored = localStorage.getItem(STORAGE_KEY_CURRENT);
    if (!stored) return null;

    try {
      const parsed = JSON.parse(stored) as IdentityWithTimestamp;
      if (typeof parsed === 'object' && parsed.timestamp && parsed.value) {
        if (Date.now() - parsed.timestamp < IDENTITY_TTL) return parsed.value;
        localStorage.removeItem(STORAGE_KEY_CURRENT);
      }
    } catch {
      // the old format (plain string) has no timestamp: expired
      localStorage.removeItem(STORAGE_KEY_CURRENT);
    }
    return null;
  } catch (err) {
    console.error('Error loading identity:', err);
    return null;
  }
}

function loadHistoryFromStorage(): string[] {
  try {
    const stored = localStorage.getItem(STORAGE_KEY_HISTORY);
    return stored ? (JSON.parse(stored) as string[]) : [];
  } catch (err) {
    console.error('Error loading identity history:', err);
    return [];
  }
}

/**
 * Open state of the app-wide dialogs and the staff identity. Stands in for the
 * React context providers of app/(dashboard)/layout.tsx.
 */
export default class UiService extends Service {
  @tracked commandMenuOpen = false;
  @tracked quickFindOpen = false;
  @tracked sequentialModeOpen = false;
  @tracked shortcutsOpen = false;
  /**
   * Staff initials written into new rentals (hooks/use-identity.tsx). Kept in
   * localStorage for 12 hours.
   */
  @tracked currentIdentity: string | null = loadIdentityFromStorage();
  @tracked private history = loadHistoryFromStorage().slice(
    0,
    MAX_HISTORY_SIZE,
  );

  // a tab left open overnight must not keep yesterday's employee
  private recheck = () => {
    if (document.visibilityState === 'hidden') return;
    const identity = loadIdentityFromStorage();
    if (identity !== this.currentIdentity) this.currentIdentity = identity;
  };
  private interval = window.setInterval(this.recheck, EXPIRY_CHECK_INTERVAL);

  constructor(...args: ConstructorParameters<typeof Service>) {
    super(...args);
    window.addEventListener('focus', this.recheck);
    document.addEventListener('visibilitychange', this.recheck);
  }

  /** Recently used identities (max 5), kept in localStorage without expiry */
  get recentIdentities(): string[] {
    return this.history;
  }
  set recentIdentities(history: string[]) {
    this.history = history;
    if (history.length)
      localStorage.setItem(STORAGE_KEY_HISTORY, JSON.stringify(history));
    else localStorage.removeItem(STORAGE_KEY_HISTORY);
  }

  /** Sets the identity and adds it to the history; null clears the identity */
  setIdentity = (identity: string | null) => {
    if (identity === null) {
      this.currentIdentity = null;
      localStorage.removeItem(STORAGE_KEY_CURRENT);
      return;
    }
    const name = identity.trim();
    if (!name) return;

    this.currentIdentity = name;
    localStorage.setItem(
      STORAGE_KEY_CURRENT,
      JSON.stringify({ value: name, timestamp: Date.now() }),
    );
    this.recentIdentities = [
      name,
      ...this.history.filter((each) => each !== name),
    ].slice(0, MAX_HISTORY_SIZE);
  };

  clearIdentity = () => {
    this.setIdentity(null);
    this.recentIdentities = [];
  };

  willDestroy() {
    super.willDestroy();
    window.removeEventListener('focus', this.recheck);
    document.removeEventListener('visibilitychange', this.recheck);
    window.clearInterval(this.interval);
  }
}

declare module '@ember/service' {
  interface Registry {
    ui: UiService;
  }
}
