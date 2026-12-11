/**
 * Documentation content for help modals
 * Content is written in markdown format
 */

import {
	CUSTOMER_HIGHLIGHT_MEANINGS,
	HIGHLIGHT_COLORS,
	HIGHLIGHT_COLOR_LABELS,
	ITEM_HIGHLIGHT_MEANINGS,
} from './colors';
import type { HighlightColor } from '@/types';
import { translate } from '@/lib/i18n';

/** Markdown list of the colours that have a meaning */
function highlightMeaningList(
	meanings: Partial<Record<HighlightColor, string>>,
): string {
	return HIGHLIGHT_COLORS.filter((color) => meanings[color])
		.map(
			(color) =>
				`- **${HIGHLIGHT_COLOR_LABELS[color]}**: ${meanings[color]}`,
		)
		.join('\n');
}

export const DOCUMENTATION = {
	// Translated (docs.customer-form); a getter so it follows the UI locale
	get customerForm() {
		return translate('docs.customer-form', {
			colors: highlightMeaningList(
				CUSTOMER_HIGHLIGHT_MEANINGS,
			),
		});
	},

	// Translated (docs.rental-form); a getter so it follows the UI locale
	get rentalForm() {
		return translate('docs.rental-form');
	},

	// Translated (docs.reservation-form); a getter so it follows the UI locale
	get reservationForm() {
		return translate('docs.reservation-form');
	},

	// Translated (docs.item-form); a getter so it follows the UI locale
	get itemForm() {
		return translate('docs.item-form', {
			colors: highlightMeaningList(ITEM_HIGHLIGHT_MEANINGS),
		});
	},
} as const;

export type DocumentationKey = keyof typeof DOCUMENTATION;
