/**
 * Centralized keyboard shortcut registry
 * Defines all Linear-style sequential shortcuts
 */
import { translate } from '@/lib/i18n';

/** Stand-in for the Next.js router: push() goes to a path of the Ember router. */
interface ShortcutRouter {
	push: (path: string) => void;
}

export type ShortcutCategory = 'create' | 'open' | 'goto' | 'view';

export interface ShortcutDefinition {
	sequence: [string, string]; // First key, second key
	description: string;
	category: ShortcutCategory;
	handler: (context: ShortcutContext) => void;
}

export interface ShortcutContext {
	router: ShortcutRouter;
	setCommandMenuOpen: (open: boolean) => void;
	setQuickFindOpen: (open: boolean) => void;
	setSequentialModeOpen: (open: boolean) => void;
	setIdentityPickerOpen: (open: boolean) => void;
}

/**
 * Shortcut registry organized by first key for O(1) lookup
 *
 * Total: 19 shortcuts
 * - N: 4 (create)
 * - O: 3 (open)
 * - G: 6 (goto)
 * - V: 5 (view)
 */
export const SHORTCUT_REGISTRY: Record<string, ShortcutDefinition[]> = {
	// N - New/Create shortcuts (4)
	n: [
		{
			sequence: ['n', 'n'],
			get description() {
				return translate('shortcuts.action.nn');
			},
			category: 'create',
			handler: ({ router }) =>
				router.push('/customers?action=new'),
		},
		{
			sequence: ['n', 'g'],
			get description() {
				return translate('shortcuts.action.ng');
			},
			category: 'create',
			handler: ({ router }) =>
				router.push('/items?action=new'),
		},
		{
			sequence: ['n', 'l'],
			get description() {
				return translate('shortcuts.action.nl');
			},
			category: 'create',
			handler: ({ router }) =>
				router.push('/rentals?action=new'),
		},
		{
			sequence: ['n', 'r'],
			get description() {
				return translate('shortcuts.action.nr');
			},
			category: 'create',
			handler: ({ router }) =>
				router.push('/reservations?action=new'),
		},
	],

	// O - Open modals (3)
	o: [
		{
			sequence: ['o', 's'],
			get description() {
				return translate('shortcuts.action.os');
			},
			category: 'open',
			handler: ({ setCommandMenuOpen }) =>
				setCommandMenuOpen(true),
		},
		{
			sequence: ['o', 'f'],
			get description() {
				return translate('shortcuts.action.of');
			},
			category: 'open',
			handler: ({ setQuickFindOpen }) =>
				setQuickFindOpen(true),
		},
		{
			sequence: ['o', 'o'],
			get description() {
				return translate('shortcuts.action.oo');
			},
			category: 'open',
			handler: ({ setSequentialModeOpen }) =>
				setSequentialModeOpen(true),
		},
	],

	// G - Go to features (6)
	g: [
		{
			sequence: ['g', 'o'],
			get description() {
				return translate('shortcuts.action.go');
			},
			category: 'goto',
			handler: ({ router }) => router.push('/overdue'),
		},
		{
			sequence: ['g', 'i'],
			get description() {
				return translate('shortcuts.action.gi');
			},
			category: 'goto',
			handler: ({ router }) =>
				router.push('/items/analytics'),
		},
		{
			sequence: ['g', 's'],
			get description() {
				return translate('shortcuts.action.gs');
			},
			category: 'goto',
			handler: ({ router }) => router.push('/system-check'),
		},
		{
			sequence: ['g', 'p'],
			get description() {
				return translate('shortcuts.action.gp');
			},
			category: 'goto',
			handler: ({ router }) => router.push('/label-designer'),
		},
		{
			sequence: ['g', 'l'],
			get description() {
				return translate('shortcuts.action.gl');
			},
			category: 'goto',
			handler: ({ router }) => router.push('/logs'),
		},
		{
			sequence: ['g', 'w'],
			get description() {
				return translate('shortcuts.action.gw');
			},
			category: 'goto',
			handler: ({ setIdentityPickerOpen }) =>
				setIdentityPickerOpen(true),
		},
	],

	// V - View/Navigate pages (5)
	v: [
		{
			sequence: ['v', 'd'],
			get description() {
				return translate('shortcuts.action.vd');
			},
			category: 'view',
			handler: ({ router }) => router.push('/dashboard'),
		},
		{
			sequence: ['v', 'n'],
			get description() {
				return translate('shortcuts.action.vn');
			},
			category: 'view',
			handler: ({ router }) => router.push('/customers'),
		},
		{
			sequence: ['v', 'g'],
			get description() {
				return translate('shortcuts.action.vg');
			},
			category: 'view',
			handler: ({ router }) => router.push('/items'),
		},
		{
			sequence: ['v', 'l'],
			get description() {
				return translate('shortcuts.action.vl');
			},
			category: 'view',
			handler: ({ router }) => router.push('/rentals'),
		},
		{
			sequence: ['v', 'r'],
			get description() {
				return translate('shortcuts.action.vr');
			},
			category: 'view',
			handler: ({ router }) => router.push('/reservations'),
		},
	],
};

/**
 * Get shortcuts for a specific first key
 */
export function getShortcutsForKey(firstKey: string): ShortcutDefinition[] {
	return SHORTCUT_REGISTRY[firstKey.toLowerCase()] || [];
}
