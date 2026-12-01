import { dateToLocalString, toBusinessDay } from '@/lib/utils/formatting';
import type {
  GermanCategory,
  HighlightColor,
  Item,
  ItemStatus,
  RentalExpanded,
} from '@/types';

/** Form state of the item sheet; number inputs hold their raw text. */
export interface ItemFormValues {
  iid: string;
  name: string;
  brand: string;
  model: string;
  description: string;
  category: GermanCategory[];
  deposit: string;
  synonyms: string;
  packaging: string;
  manual: string;
  parts: string;
  copies: string;
  status: ItemStatus;
  highlight_color: HighlightColor | '';
  internal_note: string;
  added_on: string;
  msrp: string;
  is_protected: boolean;
}

export type ItemFormErrors = Partial<Record<keyof ItemFormValues, string>>;

const numberText = (value: unknown) =>
  typeof value === 'number' ? String(value) : '';

export function itemFormValues(
  item: Item | null,
  nextIid?: number,
): ItemFormValues {
  if (!item) {
    return {
      iid: numberText(nextIid),
      name: '',
      brand: '',
      model: '',
      description: '',
      category: [],
      deposit: '0',
      synonyms: '',
      packaging: '',
      manual: '',
      parts: '',
      copies: '1',
      status: 'instock' as ItemStatus,
      highlight_color: '',
      internal_note: '',
      added_on: dateToLocalString(new Date()),
      msrp: '',
      is_protected: false,
    };
  }
  const synonyms = item.synonyms as string[] | string | undefined;
  return {
    iid: numberText(item.iid),
    name: item.name,
    brand: item.brand || '',
    model: item.model || '',
    description: item.description || '',
    category: item.category,
    deposit: numberText(item.deposit),
    synonyms:
      typeof synonyms === 'string'
        ? synonyms
        : Array.isArray(synonyms)
          ? synonyms.join(', ')
          : '',
    packaging: item.packaging || '',
    manual: item.manual || '',
    parts: numberText(item.parts),
    copies: numberText(item.copies),
    status: item.status,
    highlight_color: item.highlight_color || '',
    internal_note: item.internal_note || '',
    added_on: toBusinessDay(item.added_on),
    msrp: numberText(item.msrp),
    is_protected: item.is_protected || false,
  };
}

// zod 4.1 default messages, shown by the React form where its schema sets none
const NOT_A_NUMBER = 'Invalid input: expected number, received NaN';
const NOT_AN_INT = 'Invalid input: expected int, received number';

interface NumberRule {
  required?: string | true;
  int?: boolean;
  min: number;
  minMessage: string;
}

function numberError(text: string, rule: NumberRule): string | undefined {
  if (text.trim() === '') {
    if (!rule.required) return undefined;
    return rule.required === true ? NOT_A_NUMBER : rule.required;
  }
  const value = Number(text);
  if (Number.isNaN(value)) {
    if (!rule.required) return undefined;
    return rule.required === true ? NOT_A_NUMBER : rule.required;
  }
  if (rule.int && !Number.isInteger(value)) return NOT_AN_INT;
  if (value < rule.min) return rule.minMessage;
  return undefined;
}

export function validateItemForm(values: ItemFormValues): ItemFormErrors {
  const errors: ItemFormErrors = {
    iid: numberError(values.iid, {
      required: 'ID ist erforderlich',
      int: true,
      min: 1,
      minMessage: 'ID muss mindestens 1 sein',
    }),
    name: values.name.length < 1 ? 'Name ist erforderlich' : undefined,
    deposit: numberError(values.deposit, {
      required: true,
      min: 0,
      minMessage: 'Kaution muss positiv sein',
    }),
    msrp: numberError(values.msrp, {
      min: 0,
      minMessage: 'UVP muss positiv sein',
    }),
    copies: numberError(values.copies, {
      required: true,
      int: true,
      min: 1,
      minMessage: 'Anzahl muss mindestens 1 sein',
    }),
    parts: numberError(values.parts, {
      int: true,
      min: 0,
      minMessage: 'Teile muss positiv sein',
    }),
  };
  for (const key of Object.keys(errors) as (keyof ItemFormValues)[]) {
    if (errors[key] === undefined) delete errors[key];
  }
  return errors;
}

const optionalNumber = (text: string) => {
  const value = text.trim() === '' ? NaN : Number(text);
  // PocketBase stores a cleared number field as 0
  return Number.isNaN(value) ? 0 : value;
};

/** Record values as PocketBase would store them after the React form's save. */
export function itemRecordValues(
  values: ItemFormValues,
  images: string[],
): Partial<Item> {
  return {
    iid: Number(values.iid),
    name: values.name,
    brand: values.brand,
    model: values.model,
    description: values.description,
    category: values.category,
    deposit: Number(values.deposit),
    synonyms: values.synonyms
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean)
      .join(', ') as unknown as string[],
    packaging: values.packaging,
    manual: values.manual,
    parts: optionalNumber(values.parts),
    copies: Number(values.copies),
    status: values.status,
    highlight_color: values.highlight_color,
    internal_note: values.internal_note,
    added_on: values.added_on ? `${values.added_on} 00:00:00.000Z` : '',
    msrp: optionalNumber(values.msrp),
    is_protected: values.is_protected,
    images,
  };
}

/** The 50 most recent rentals that contain the item, newest first. */
export function itemRentalHistory(
  rentals: RentalExpanded[],
  itemId: string,
): RentalExpanded[] {
  return rentals
    .filter((rental) => rental.items.includes(itemId))
    .sort((a, b) => (a.rented_on < b.rented_on ? 1 : -1))
    .slice(0, 50);
}
