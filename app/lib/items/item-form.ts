import { dateToLocalString, toBusinessDay } from '@/lib/utils/formatting';
import type { GermanCategory, HighlightColor, Item, ItemStatus } from '@/types';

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

const numberField = (text: string) =>
  text.trim() === '' || Number.isNaN(Number(text))
    ? ''
    : Number(text).toString();

/**
 * Request body of the item create/update call, as the React form builds it.
 * Optional fields are always appended (even empty) so PATCH can clear them.
 */
export function itemFormData(
  values: ItemFormValues,
  newImages: File[],
  imagesToDelete: string[],
): FormData {
  const formData = new FormData();
  formData.append('iid', Number(values.iid).toString());
  formData.append('name', values.name);
  formData.append('brand', values.brand);
  formData.append('model', values.model);
  formData.append('description', values.description);

  // PocketBase drops empty values from multi-selects, so '' clears the field
  if (values.category.length > 0) {
    values.category.forEach((cat) => formData.append('category', cat));
  } else {
    formData.append('category', '');
  }

  formData.append('deposit', Number(values.deposit).toString());
  formData.append(
    'synonyms',
    values.synonyms
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean)
      .join(', '),
  );
  formData.append('packaging', values.packaging);
  formData.append('manual', values.manual);
  formData.append('parts', numberField(values.parts));
  formData.append('copies', Number(values.copies).toString());
  formData.append('status', values.status);
  formData.append('highlight_color', values.highlight_color);
  formData.append('internal_note', values.internal_note);
  formData.append('added_on', values.added_on);
  formData.append('msrp', numberField(values.msrp));
  formData.append('is_protected', values.is_protected ? 'true' : 'false');

  newImages.forEach((file) => formData.append('images', file));
  // PocketBase removes the files named under the field with a "-" suffix
  imagesToDelete.forEach((name) => formData.append('images-', name));

  return formData;
}
