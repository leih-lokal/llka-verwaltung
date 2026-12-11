/**
 * Text helpers shared by the dashboard widgets
 */
import { translate } from '@/lib/i18n';
import type { Item } from '@/types';

/** "0042 Name +2", or the item count if the first item is not expanded */
export function itemsSummary(
	firstItem: Pick<Item, 'iid' | 'name'> | undefined,
	itemCount: number,
): string {
	return firstItem
		? `${String(firstItem.iid).padStart(4, '0')} ${firstItem.name}${itemCount > 1 ? ` +${itemCount - 1}` : ''}`
		: translate('dashboard.item-count', { count: itemCount });
}
