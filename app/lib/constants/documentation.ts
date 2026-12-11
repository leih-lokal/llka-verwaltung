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

	reservationForm: `
  
## Abholcode

Der Abholcode (intern OTP) wird dem Nutzer in der Email zur Reservierung mitgeteilt. Hiermit könnt ihr einfach Reservierungen selbst mit ähnlichen Gegenständen zuordnen.

### Neunutzer ("Townie")

Person, die noch nicht im System registriert ist. Ist dieses Feld aktiv, kann direkt aus den Daten ein neuer Nutzer erstellt werden. Dafür muss aber zumindest ein Name eingetragen werden, nur eine Email ist nicht genug.

### Artikelsuche
Suche nach Artikel-ID, Name oder Kategorie. **Mehrfachauswahl**: Mehrere Artikel können reserviert werden. **Instanzen werden hier ignoriert und sind nur im Leihvorgang verfügbar.**

### Abholdatum

Das geplante Datum der Abholung. **Muss in der Zukunft und während den Öffnungszeiten liegen.**
`,

	// Translated (docs.item-form); a getter so it follows the UI locale
	get itemForm() {
		return translate('docs.item-form', {
			colors: highlightMeaningList(ITEM_HIGHLIGHT_MEANINGS),
		});
	},
} as const;

export type DocumentationKey = keyof typeof DOCUMENTATION;
