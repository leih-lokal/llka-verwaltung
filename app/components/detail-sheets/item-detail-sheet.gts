import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import { modifier } from 'ember-modifier';
import { eq } from 'ember-truth-helpers';
import {
  Sheet,
  SheetContent,
  SheetHeader,
  SheetTitle,
  SheetFooter,
} from '@/components/ui/sheet';
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import { Calendar } from '@/components/ui/calendar';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { Badge } from '@/components/ui/badge';
import { FormattedId } from '@/components/ui/formatted-id';
import {
  formatDate,
  formatCurrency,
  calculateRentalStatus,
  dateToLocalString,
} from '@/lib/utils/formatting';
import { CATEGORY_OPTIONS, getCategoryLabel } from '@/lib/constants/categories';
import {
  ITEM_STATUS_OPTIONS,
  getItemStatusLabel,
  getRentalStatusLabel,
} from '@/lib/constants/statuses';
import { getHighlightColorClasses } from '@/lib/constants/colors';
import { DOCUMENTATION } from '@/lib/constants/documentation';
import { compressImage } from '@/lib/image/compress';
import {
  itemFormData,
  itemFormValues,
  validateItemForm,
} from '@/lib/items/item-form';
import type { ItemFormErrors, ItemFormValues } from '@/lib/items/item-form';
import { collections, pb } from '@/lib/pocketbase/client';
import { fetchNextIid } from '@/lib/utils/next-iid';
import type {
  GermanCategory,
  ImageCompressionSettings,
  Item,
  RentalExpanded,
} from '@/types';
import { DEFAULT_IMAGE_COMPRESSION, ItemStatus } from '@/types';
import type SettingsService from '@/services/settings';
import type RouterService from '@ember/routing/router-service';
import type ToastService from '@/services/toast';
import { RentalDetailSheet } from './rental-detail-sheet';
import { FormHelpPanel, HelpCollapsed } from './form-help-panel';
import { HighlightColorPicker } from './highlight-color-picker';
import type { HighlightColorValue } from './highlight-color-picker';
import CalendarIcon from '~icons/lucide/calendar';
import ImageIcon from '~icons/lucide/image';
import PencilIcon from '~icons/lucide/pencil';
import PlusCircleIcon from '~icons/lucide/circle-plus';
import SaveIcon from '~icons/lucide/save';
import ShieldAlertIcon from '~icons/lucide/shield-alert';
import Tag from '~icons/lucide/tag';
import Trash2Icon from '~icons/lucide/trash-2';
import UploadIcon from '~icons/lucide/upload';
import XIcon from '~icons/lucide/x';
import { currentLocale } from '@/lib/i18n';

export interface ItemDetailSheetSignature {
  Args: {
    item: Item | null;
    open: boolean;
    onOpenChange: (open: boolean) => void;
    onSave?: (item: Item) => void;
  };
}

interface NewImage {
  file: File;
  url: string;
}

const STATUS_BADGE_VARIANTS: Record<
  ItemStatus,
  'default' | 'secondary' | 'destructive'
> = {
  instock: 'default',
  outofstock: 'secondary',
  reserved: 'secondary',
  onbackorder: 'secondary',
  lost: 'destructive',
  repairing: 'secondary',
  forsale: 'secondary',
  deleted: 'destructive',
};

// order in which the React form registers its validated fields
const VALIDATED_FIELDS = [
  'iid',
  'name',
  'deposit',
  'msrp',
  'copies',
  'parts',
] as const;

const COMPRESS_CONCURRENCY = 4;

async function compressInBatches(
  files: File[],
  cfg: ImageCompressionSettings,
): Promise<File[]> {
  const out: File[] = [];
  for (let i = 0; i < files.length; i += COMPRESS_CONCURRENCY) {
    const batch = files.slice(i, i + COMPRESS_CONCURRENCY);
    out.push(...(await Promise.all(batch.map((f) => compressImage(f, cfg)))));
  }
  return out;
}

const START_MONTH = new Date(2020, 0);
const END_MONTH = new Date(2030, 11);

const customerName = (rental: RentalExpanded) =>
  rental.expand?.customer
    ? `${rental.expand.customer.firstname} ${rental.expand.customer.lastname}`
    : '—';

const formHistoryBadge = (status: string) =>
  status === 'overdue' ? 'destructive' : 'secondary';

const viewHistoryBadge = (status: string) =>
  status === 'returned' || status === 'returned_today'
    ? 'secondary'
    : status === 'overdue'
      ? 'destructive'
      : 'default';

const synonymsText = (item: Item) => {
  const synonyms = item.synonyms as string[] | string;
  return Array.isArray(synonyms) ? synonyms.join(', ') : synonyms;
};

const partsText = (item: Item | null) => item?.parts ?? '—';

const SELECT_CLASS =
  'mt-1 w-full rounded-md border border-input bg-background px-3 py-2 text-sm';
const REMOVE_IMAGE_CLASS =
  'absolute top-2 right-2 p-1.5 rounded-full bg-destructive text-destructive-foreground opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 focus-visible:opacity-100 transition-opacity';
const CARD_LABEL_CLASS =
  'text-xs font-medium text-muted-foreground uppercase tracking-wide mb-2';
const VIEW_TH_CLASS =
  'text-left text-xs font-medium text-muted-foreground uppercase tracking-wide px-4 py-3';

/** Displays and edits item information with rental history. */
class ItemDetailSheet extends Component<ItemDetailSheetSignature> {
  @service declare settings: SettingsService;
  @service declare toast: ToastService;
  @service declare router: RouterService;

  @tracked isEditMode = false;
  @tracked isLoading = false;
  @tracked rentals: RentalExpanded[] = [];
  @tracked isLoadingHistory = false;
  @tracked showCancelDialog = false;
  // true when the cancel dialog was opened by closing the sheet
  @tracked closeOnDiscard = false;
  @tracked showDeleteDialog = false;
  @tracked isRentalSheetOpen = false;
  @tracked addedOnPickerOpen = false;
  help = new HelpCollapsed();

  @tracked values: ItemFormValues = itemFormValues(null);
  @tracked initialValues: ItemFormValues = this.values;
  @tracked submitted = false;

  @tracked existingImages: string[] = [];
  @tracked newImages: NewImage[] = [];
  @tracked imagesToDelete: string[] = [];

  private isSaving = false;
  // Bumped by every load so answers for an earlier item or opening are dropped
  private loadId = 0;
  private objectUrls: string[] = [];
  private loadedItem: Item | null | undefined = undefined;
  private wasOpen = false;
  private sheetElement: HTMLElement | undefined = undefined;

  get isNewItem() {
    return !this.args.item?.id;
  }

  get isDirty() {
    return JSON.stringify(this.values) !== JSON.stringify(this.initialValues);
  }

  get errors(): ItemFormErrors {
    return this.submitted ? validateItemForm(this.values) : {};
  }

  private get isGone() {
    return isDestroying(this) || isDestroyed(this);
  }

  get showViewHistory() {
    return !this.isLoadingHistory && this.rentals.length > 0;
  }

  get activeRentalCount() {
    return this.rentals.filter((rental) => !rental.returned_on).length;
  }

  get recentRentals() {
    return this.rentals.slice(0, 5);
  }

  get hasMoreRentals() {
    return this.rentals.length > 5;
  }

  get statusBadgeVariant() {
    const status = this.args.item?.status;
    return (status && STATUS_BADGE_VARIANTS[status]) ?? 'secondary';
  }

  get highlightSolidClass() {
    return (
      getHighlightColorClasses(this.args.item?.highlight_color)?.solid ?? ''
    );
  }

  get hasImages() {
    return this.existingImages.length > 0 || this.newImages.length > 0;
  }

  get hasFurtherDetails() {
    const item = this.args.item;
    return Boolean(item?.packaging || item?.manual || item?.internal_note);
  }

  get msrpText() {
    const msrp = this.args.item?.msrp;
    return msrp && msrp > 0 ? `${msrp} €` : '—';
  }

  get addedOnDate() {
    return this.values.added_on ? new Date(this.values.added_on) : undefined;
  }

  get addedOnText() {
    return (
      this.addedOnDate?.toLocaleDateString(currentLocale(), {
        day: '2-digit',
        month: 'long',
        year: 'numeric',
      }) ?? ''
    );
  }

  get notInStock() {
    return this.args.item?.status !== ItemStatus.InStock;
  }

  get preloadedItems() {
    return this.args.item ? [this.args.item] : [];
  }

  // Loads the form when the sheet opens or the item changes while it is open.
  syncForm = modifier(
    (element: HTMLElement, [item, open]: [Item | null, boolean]) => {
      // a new element means the sheet was closed and rendered again
      const opening = open && !(this.wasOpen && element === this.sheetElement);
      this.sheetElement = element;
      const changed = item !== this.loadedItem;
      this.wasOpen = open;
      if (!open || !(opening || changed)) return;
      this.loadedItem = item;
      this.load(item);
      if (opening) {
        requestAnimationFrame(() =>
          element
            .querySelector<HTMLElement>('input, select, textarea, button')
            ?.focus(),
        );
      }
    },
  );

  load(item: Item | null) {
    const isNew = !item?.id;
    const loadId = ++this.loadId;
    this.values = itemFormValues(item);
    this.initialValues = this.values;
    this.submitted = false;
    this.existingImages = item?.images || [];
    this.clearNewImages();
    this.imagesToDelete = [];
    this.isEditMode = isNew;

    if (item?.id) {
      void this.loadHistory(item.id, loadId);
      return;
    }
    this.rentals = [];
    // The iid stays empty until the next free one has loaded
    fetchNextIid(collections.items())
      .then((nextIid) => {
        if (this.isGone || loadId !== this.loadId) return;
        this.values = itemFormValues(null, nextIid);
        this.initialValues = this.values;
      })
      .catch((err) => {
        if (this.isGone || loadId !== this.loadId) return;
        // No fallback iid: after a failed request any guess is likely taken
        console.error('Error fetching next IID:', err);
        this.toast.error(
          'Nächste freie ID konnte nicht geladen werden. Bitte ID manuell eintragen.',
        );
      });
  }

  async loadHistory(itemId: string, loadId: number) {
    this.isLoadingHistory = true;
    try {
      const result = await collections
        .rentals()
        .getList<RentalExpanded>(1, 50, {
          filter: pb.filter('items ~ {:id}', { id: itemId }),
          sort: '-rented_on',
          expand: 'customer,items',
        });
      if (this.isGone || loadId !== this.loadId) return;
      this.rentals = result.items;
    } catch (err) {
      console.error('Error loading history:', err);
    } finally {
      if (!this.isGone && loadId === this.loadId) {
        this.isLoadingHistory = false;
      }
    }
  }

  clearNewImages() {
    this.objectUrls.forEach((url) => URL.revokeObjectURL(url));
    this.objectUrls = [];
    this.newImages = [];
  }

  willDestroy() {
    super.willDestroy();
    this.objectUrls.forEach((url) => URL.revokeObjectURL(url));
  }

  imageUrl = (file: string) =>
    this.args.item
      ? pb.files.getURL(this.args.item, file, { thumb: '512x512f' })
      : '';

  setField = (field: keyof ItemFormValues, event: Event) => {
    const target = event.target as HTMLInputElement;
    this.values = {
      ...this.values,
      [field]: target.type === 'checkbox' ? target.checked : target.value,
    };
  };

  hasCategory = (value: string) =>
    this.values.category.includes(value as GermanCategory);

  toggleCategory = (value: string, event: Event) => {
    const category = value as GermanCategory;
    const current = this.values.category;
    this.values = {
      ...this.values,
      category: (event.target as HTMLInputElement).checked
        ? [...current, category]
        : current.filter((c) => c !== category),
    };
  };

  setHighlightColor = (color: HighlightColorValue) => {
    this.values = {
      ...this.values,
      highlight_color: color as ItemFormValues['highlight_color'],
    };
  };

  setAddedOnPickerOpen = (open: boolean) => {
    this.addedOnPickerOpen = open;
  };

  openAddedOnPicker = () => {
    this.addedOnPickerOpen = true;
  };

  selectAddedOn = (date: unknown) => {
    if (date instanceof Date) {
      this.values = { ...this.values, added_on: dateToLocalString(date) };
    }
    this.addedOnPickerOpen = false;
  };

  openFilePicker = (event: Event) => {
    (event.currentTarget as HTMLElement).parentElement
      ?.querySelector<HTMLInputElement>('input[type="file"]')
      ?.click();
  };

  handleFileSelect = async (event: Event) => {
    const input = event.target as HTMLInputElement;
    if (!input.files) return;
    const files = Array.from(input.files);
    // so that selecting the same file again fires "change"
    input.value = '';
    const loadId = this.loadId;
    let compressed = files;
    try {
      compressed = await compressInBatches(
        files,
        // the settings service has no image_compression yet
        (this.settings as { image_compression?: ImageCompressionSettings })
          .image_compression ?? DEFAULT_IMAGE_COMPRESSION,
      );
    } catch (err) {
      console.error('Image compression failed', err);
      this.toast.error(
        'Bildkomprimierung fehlgeschlagen, Bilder werden unverändert übernommen',
      );
    }
    if (this.isGone || loadId !== this.loadId) return;
    const added = compressed.map((file) => ({
      file,
      url: URL.createObjectURL(file),
    }));
    this.objectUrls.push(...added.map((image) => image.url));
    this.newImages = [...this.newImages, ...added];
  };

  removeNewImage = (image: NewImage) => {
    this.newImages = this.newImages.filter((other) => other !== image);
  };

  removeExistingImage = (name: string) => {
    this.imagesToDelete = [...this.imagesToDelete, name];
    this.existingImages = this.existingImages.filter((image) => image !== name);
  };

  handleSheetOpenChange = (open: boolean) => {
    if (!open && this.isDirty) {
      this.closeOnDiscard = true;
      this.showCancelDialog = true;
    } else {
      this.args.onOpenChange(open);
    }
  };

  handleKeydown = (event: KeyboardEvent) => {
    if (event.key !== 'Escape') return;
    if (this.addedOnPickerOpen) {
      this.addedOnPickerOpen = false;
    } else {
      this.handleSheetOpenChange(false);
    }
  };

  handleSave = async (event: Event) => {
    event.preventDefault();
    this.submitted = true;
    const errors = this.errors;
    const firstInvalid = VALIDATED_FIELDS.find((field) => errors[field]);
    if (firstInvalid) {
      document.getElementById(firstInvalid)?.focus();
      return;
    }

    // Enter in a field submits the form even while the save button is disabled
    if (this.isSaving) return;
    this.isSaving = true;
    this.isLoading = true;
    try {
      const formData = itemFormData(
        this.values,
        this.newImages.map((image) => image.file),
        this.imagesToDelete,
      );
      const item = this.args.item;
      if (this.isNewItem) {
        const saved = await collections.items().create<Item>(formData);
        if (this.isGone) return;
        this.toast.success('Artikel erfolgreich erstellt');
        this.existingImages = [];
        this.clearNewImages();
        this.imagesToDelete = [];
        this.initialValues = this.values;
        this.args.onSave?.(saved);
        this.args.onOpenChange(false);
      } else if (item) {
        const saved = await collections.items().update<Item>(item.id, formData);
        if (this.isGone) return;
        this.toast.success('Artikel erfolgreich aktualisiert');
        this.initialValues = this.values;
        this.args.onSave?.(saved);
        this.isEditMode = false;
        this.args.onOpenChange(false);
      }
    } catch (err) {
      console.error('Error saving item:', err);
      this.toast.error('Fehler beim Speichern des Artikels');
    } finally {
      this.isSaving = false;
      if (!this.isGone) this.isLoading = false;
    }
  };

  handleCancel = () => {
    if (this.isDirty) {
      this.closeOnDiscard = false;
      this.showCancelDialog = true;
    } else if (this.isNewItem) {
      this.args.onOpenChange(false);
    } else {
      this.isEditMode = false;
    }
  };

  handleConfirmCancel = () => {
    this.showCancelDialog = false;
    if (this.isNewItem) {
      this.values = this.initialValues;
      this.args.onOpenChange(false);
    } else {
      this.values = this.initialValues;
      this.submitted = false;
      this.isEditMode = false;
      if (this.closeOnDiscard) this.args.onOpenChange(false);
    }
  };

  handleDelete = async () => {
    const item = this.args.item;
    if (!item?.id) return;
    this.isLoading = true;
    try {
      await collections.items().delete(item.id);
      if (this.isGone) return;
      this.toast.success('Artikel erfolgreich gelöscht');
      this.showDeleteDialog = false;
      this.args.onSave?.(item);
      this.args.onOpenChange(false);
    } catch (err) {
      console.error('Error deleting item:', err);
      this.toast.error('Fehler beim Löschen des Artikels');
    } finally {
      if (!this.isGone) this.isLoading = false;
    }
  };

  setShowCancelDialog = (open: boolean) => {
    this.showCancelDialog = open;
  };

  setShowDeleteDialog = (open: boolean) => {
    this.showDeleteDialog = open;
  };

  setRentalSheetOpen = (open: boolean) => {
    this.isRentalSheetOpen = open;
  };

  startEdit = () => {
    this.isEditMode = true;
  };

  close = () => this.args.onOpenChange(false);

  openLabelDesigner = () => {
    void this.router.transitionTo(
      `/label-designer?itemId=${this.args.item?.id}`,
    );
  };

  handleRentalSaved = () => {
    this.isRentalSheetOpen = false;
    this.toast.success('Ausleihe erfolgreich erstellt');
  };

  <template>
    <Sheet @open={{@open}} @onOpenChange={{this.handleSheetOpenChange}}>
      {{! the React sheet has no close button; the last-child rule hides the one shadcn-ember adds }}
      <SheetContent
        @class="group/sheet w-full sm:max-w-4xl flex flex-col overflow-hidden [&>button:last-child]:hidden"
        {{this.syncForm @item @open}}
        {{on "keydown" this.handleKeydown}}
      >
        <SheetHeader @class="border-b pb-6 mb-6 px-6 shrink-0">
          <div class="flex items-start justify-between gap-4">
            <div class="flex-1 min-w-0">
              <div class="flex items-center justify-between gap-4 mb-3">
                <div class="flex items-center gap-3 flex-wrap">
                  {{#unless this.isNewItem}}
                    {{#if @item.iid}}
                      <FormattedId @id={{@item.iid}} @size="xl" />
                    {{/if}}
                  {{/unless}}
                  <SheetTitle @class="text-2xl">
                    {{if this.isNewItem "Neuer Artikel" @item.name}}
                  </SheetTitle>
                </div>
                {{#if @item.id}}
                  <div class="text-2xl shrink-0 flex items-center gap-2">
                    {{#if @item.is_protected}}
                      <Badge @variant="destructive" @class="gap-1">
                        <ShieldAlertIcon class="size-3" />
                        Geschützt
                      </Badge>
                    {{/if}}
                    <Badge @variant={{this.statusBadgeVariant}}>
                      {{getItemStatusLabel @item.status}}
                    </Badge>
                  </div>
                {{/if}}
              </div>
              {{#if @item.id}}
                {{#if @item.highlight_color}}
                  <div class="flex items-center gap-3 mb-2">
                    <span
                      class="inline-block w-4 h-4 rounded
                        {{this.highlightSolidClass}}"
                    ></span>
                    <span>{{@item.internal_note}}</span>
                  </div>
                {{/if}}
                <div class="flex gap-4 text-sm text-muted-foreground">
                  {{#if @item.brand}}<span>{{@item.brand}}</span>{{/if}}
                  {{#if @item.brand}}{{#if @item.model}}<span
                      >•</span>{{/if}}{{/if}}
                  {{#if @item.model}}<span>{{@item.model}}</span>{{/if}}
                </div>
              {{/if}}
            </div>
          </div>
        </SheetHeader>

        <div class="flex-1 overflow-y-auto">
          {{#unless this.isNewItem}}
            {{#unless this.isEditMode}}
              <div class="grid grid-cols-3 gap-4 mb-6 px-6">
                <div class="border rounded-lg p-4 bg-muted/50">
                  <div
                    class="text-sm font-medium text-muted-foreground mb-1"
                  >Ausleihungen</div>
                  <div class="text-2xl font-bold">
                    {{this.rentals.length}}
                  </div>
                </div>
                <div class="border rounded-lg p-4 bg-muted/50">
                  <div
                    class="text-sm font-medium text-muted-foreground mb-1"
                  >Aktuell ausgeliehen</div>
                  <div class="text-2xl font-bold">
                    {{this.activeRentalCount}}
                  </div>
                </div>
                <div class="border rounded-lg p-4 bg-muted/50">
                  <div
                    class="text-sm font-medium text-muted-foreground mb-1"
                  >Kaution</div>
                  <div class="text-2xl font-bold">
                    {{formatCurrency (if @item.deposit @item.deposit 0)}}
                  </div>
                </div>
              </div>
            {{/unless}}
          {{/unless}}

          {{#if this.isEditMode}}
            <form class="space-y-8 px-6" {{on "submit" this.handleSave}}>
              <section class="space-y-4">
                <div class="border-b pb-2 mb-4">
                  <h3 class="font-semibold text-lg">Basisdaten</h3>
                </div>
                <div class="space-y-4">
                  <div>
                    <Label @for="iid">ID *</Label>
                    <Input
                      id="iid"
                      @type="number"
                      @class="mt-1"
                      value={{this.values.iid}}
                      aria-invalid={{if this.errors.iid "true"}}
                      aria-describedby={{if this.errors.iid "item-iid-error"}}
                      {{on "input" (fn this.setField "iid")}}
                    />
                    {{#if this.errors.iid}}
                      <p
                        id="item-iid-error"
                        class="text-sm text-destructive mt-1"
                      >
                        {{this.errors.iid}}
                      </p>
                    {{/if}}
                  </div>

                  <div>
                    <Label @for="name">Name *</Label>
                    <Input
                      id="name"
                      @class="mt-1"
                      value={{this.values.name}}
                      aria-invalid={{if this.errors.name "true"}}
                      aria-describedby={{if this.errors.name "item-name-error"}}
                      {{on "input" (fn this.setField "name")}}
                    />
                    {{#if this.errors.name}}
                      <p
                        id="item-name-error"
                        class="text-sm text-destructive mt-1"
                      >
                        {{this.errors.name}}
                      </p>
                    {{/if}}
                  </div>

                  <div class="grid grid-cols-2 gap-4">
                    <div>
                      <Label @for="brand">Marke</Label>
                      <Input
                        id="brand"
                        @class="mt-1"
                        value={{this.values.brand}}
                        {{on "input" (fn this.setField "brand")}}
                      />
                    </div>

                    <div>
                      <Label @for="model">Modell</Label>
                      <Input
                        id="model"
                        @class="mt-1"
                        value={{this.values.model}}
                        {{on "input" (fn this.setField "model")}}
                      />
                    </div>
                  </div>

                  <div>
                    <Label @for="description">Beschreibung</Label>
                    <Textarea
                      id="description"
                      @class="mt-1"
                      rows="3"
                      value={{this.values.description}}
                      {{on "input" (fn this.setField "description")}}
                    />
                  </div>

                  <div>
                    <Label id="item-category-label">Kategorien *</Label>
                    <div
                      role="group"
                      aria-labelledby="item-category-label"
                      class="mt-2 grid grid-cols-2 gap-2"
                    >
                      {{#each CATEGORY_OPTIONS as |category|}}
                        <label
                          class="flex items-center gap-2 cursor-pointer p-2 border rounded hover:bg-muted/50 transition-colors"
                        >
                          <input
                            type="checkbox"
                            checked={{this.hasCategory category.value}}
                            class="h-4 w-4"
                            {{on
                              "change"
                              (fn this.toggleCategory category.value)
                            }}
                          />
                          <span class="text-sm">{{category.label}}</span>
                        </label>
                      {{/each}}
                    </div>
                  </div>

                  <div class="grid grid-cols-2 gap-4">
                    <div>
                      <Label @for="deposit">Kaution (€) *</Label>
                      <Input
                        id="deposit"
                        @type="number"
                        @class="mt-1"
                        step="0.01"
                        value={{this.values.deposit}}
                        aria-invalid={{if this.errors.deposit "true"}}
                        aria-describedby={{if
                          this.errors.deposit
                          "item-deposit-error"
                        }}
                        {{on "input" (fn this.setField "deposit")}}
                      />
                      {{#if this.errors.deposit}}
                        <p
                          id="item-deposit-error"
                          class="text-sm text-destructive mt-1"
                        >
                          {{this.errors.deposit}}
                        </p>
                      {{/if}}
                    </div>

                    <div>
                      <Label @for="msrp">UVP (€)</Label>
                      <Input
                        id="msrp"
                        @type="number"
                        @class="mt-1"
                        step="0.01"
                        value={{this.values.msrp}}
                        aria-invalid={{if this.errors.msrp "true"}}
                        aria-describedby={{if
                          this.errors.msrp
                          "item-msrp-error"
                        }}
                        {{on "input" (fn this.setField "msrp")}}
                      />
                      {{#if this.errors.msrp}}
                        <p
                          id="item-msrp-error"
                          class="text-sm text-destructive mt-1"
                        >
                          {{this.errors.msrp}}
                        </p>
                      {{/if}}
                    </div>
                  </div>

                  <div class="grid grid-cols-2 gap-4">
                    <div>
                      <Label @for="copies">Anzahl *</Label>
                      <Input
                        id="copies"
                        @type="number"
                        @class="mt-1"
                        value={{this.values.copies}}
                        aria-invalid={{if this.errors.copies "true"}}
                        aria-describedby={{if
                          this.errors.copies
                          "item-copies-error"
                        }}
                        {{on "input" (fn this.setField "copies")}}
                      />
                      {{#if this.errors.copies}}
                        <p
                          id="item-copies-error"
                          class="text-sm text-destructive mt-1"
                        >
                          {{this.errors.copies}}
                        </p>
                      {{/if}}
                    </div>

                    <div>
                      <Label @for="parts">Teile</Label>
                      <Input
                        id="parts"
                        @type="number"
                        @class="mt-1"
                        value={{this.values.parts}}
                        aria-invalid={{if this.errors.parts "true"}}
                        aria-describedby={{if
                          this.errors.parts
                          "item-parts-error"
                        }}
                        {{on "input" (fn this.setField "parts")}}
                      />
                      {{#if this.errors.parts}}
                        <p
                          id="item-parts-error"
                          class="text-sm text-destructive mt-1"
                        >
                          {{this.errors.parts}}
                        </p>
                      {{/if}}
                    </div>
                  </div>

                  <div>
                    <Label @for="status">Status *</Label>
                    <select
                      id="status"
                      class={{SELECT_CLASS}}
                      {{on "change" (fn this.setField "status")}}
                    >
                      {{#each ITEM_STATUS_OPTIONS as |status|}}
                        <option
                          value={{status.value}}
                          selected={{eq status.value this.values.status}}
                        >{{status.label}}</option>
                      {{/each}}
                    </select>
                  </div>
                </div>
              </section>

              <section class="space-y-4">
                <div class="border-b pb-2 mb-4">
                  <h3 class="font-semibold text-lg">Bilder</h3>
                </div>

                <div class="space-y-4">
                  {{#if this.hasImages}}
                    <div
                      class="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-4"
                    >
                      {{#each this.existingImages as |imageName|}}
                        <div class="relative group">
                          <div
                            class="aspect-square rounded-lg border border-border overflow-hidden bg-muted"
                          >
                            <img
                              src={{this.imageUrl imageName}}
                              alt={{@item.name}}
                              class="w-full h-full object-cover"
                              loading="lazy"
                              decoding="async"
                              width="200"
                              height="200"
                            />
                          </div>
                          <button
                            type="button"
                            class={{REMOVE_IMAGE_CLASS}}
                            aria-label="Bild entfernen"
                            {{on
                              "click"
                              (fn this.removeExistingImage imageName)
                            }}
                          >
                            <Trash2Icon class="size-4" />
                          </button>
                        </div>
                      {{/each}}

                      {{#each this.newImages as |image|}}
                        <div class="relative group">
                          <div
                            class="aspect-square rounded-lg border border-border overflow-hidden bg-muted"
                          >
                            <img
                              src={{image.url}}
                              alt="Neues Bild"
                              class="w-full h-full object-cover"
                            />
                          </div>
                          <button
                            type="button"
                            class={{REMOVE_IMAGE_CLASS}}
                            aria-label="Bild entfernen"
                            {{on "click" (fn this.removeNewImage image)}}
                          >
                            <Trash2Icon class="size-4" />
                          </button>
                          <div
                            class="absolute bottom-2 left-2 px-2 py-1 rounded bg-primary text-primary-foreground text-xs font-medium"
                          >
                            Neu
                          </div>
                        </div>
                      {{/each}}
                    </div>
                  {{else}}
                    <div
                      class="flex flex-col items-center justify-center py-8 border-2 border-dashed border-border rounded-lg bg-muted/20"
                    >
                      <ImageIcon class="size-12 text-muted-foreground mb-2" />
                      <p class="text-sm text-muted-foreground">Keine Bilder</p>
                    </div>
                  {{/if}}

                  <div>
                    <input
                      type="file"
                      accept="image/*"
                      multiple
                      class="hidden"
                      {{on "change" this.handleFileSelect}}
                    />
                    <Button
                      @variant="outline"
                      @class="w-full"
                      {{on "click" this.openFilePicker}}
                    >
                      <UploadIcon class="size-4 mr-2" />
                      Bilder hochladen
                    </Button>
                    <p class="text-xs text-muted-foreground mt-2">
                      Sie können mehrere Bilder gleichzeitig auswählen
                    </p>
                  </div>
                </div>
              </section>

              <section class="space-y-4">
                <div class="border-b pb-2 mb-4">
                  <h3 class="font-semibold text-lg">Details</h3>
                </div>
                <div class="grid grid-cols-2 gap-4">
                  <div class="col-span-2">
                    <Label @for="synonyms">Synonyme</Label>
                    <Input
                      id="synonyms"
                      @class="mt-1"
                      placeholder="Komma-getrennt"
                      value={{this.values.synonyms}}
                      {{on "input" (fn this.setField "synonyms")}}
                    />
                  </div>

                  <div>
                    <Label @for="packaging">Verpackung</Label>
                    <Textarea
                      id="packaging"
                      @class="mt-1"
                      rows="2"
                      value={{this.values.packaging}}
                      {{on "input" (fn this.setField "packaging")}}
                    />
                  </div>

                  <div>
                    <Label @for="manual">Anleitung</Label>
                    <Textarea
                      id="manual"
                      @class="mt-1"
                      rows="2"
                      value={{this.values.manual}}
                      {{on "input" (fn this.setField "manual")}}
                    />
                  </div>
                </div>
              </section>

              <section class="space-y-4">
                <div class="border-b pb-2 mb-4">
                  <h3 class="font-semibold text-lg">Zusätzliche Informationen</h3>
                </div>
                <div class="grid grid-cols-2 gap-4">
                  <div>
                    <Label @for="added_on">Hinzugefügt am</Label>
                    <div class="relative mt-1">
                      <Input
                        id="added_on"
                        @class="bg-background pr-10 cursor-pointer"
                        value={{this.addedOnText}}
                        placeholder="Datum auswählen..."
                        readonly
                        {{on "click" this.openAddedOnPicker}}
                      />
                      <Popover
                        @open={{this.addedOnPickerOpen}}
                        @onOpenChange={{this.setAddedOnPickerOpen}}
                      >
                        <PopoverTrigger @asChild={{true}} as |trigger|>
                          <Button
                            @variant="ghost"
                            @class="absolute top-1/2 right-2 size-6 -translate-y-1/2"
                            {{trigger.modifiers}}
                          >
                            <CalendarIcon class="size-3.5" />
                            <span class="sr-only">Datum auswählen</span>
                          </Button>
                        </PopoverTrigger>
                        <PopoverContent
                          @class="w-auto overflow-hidden p-0"
                          @align="end"
                          @sideOffset={{10}}
                        >
                          <Calendar
                            @mode="single"
                            @selected={{this.addedOnDate}}
                            @captionLayout="dropdown"
                            @startMonth={{START_MONTH}}
                            @endMonth={{END_MONTH}}
                            @onSelect={{this.selectAddedOn}}
                          />
                        </PopoverContent>
                      </Popover>
                    </div>
                  </div>

                  <div class="col-span-2">
                    <div class="flex items-center gap-2">
                      <input
                        id="is_protected"
                        type="checkbox"
                        checked={{this.values.is_protected}}
                        class="h-4 w-4"
                        {{on "change" (fn this.setField "is_protected")}}
                      />
                      <Label
                        @for="is_protected"
                        @class="cursor-pointer flex items-center gap-1.5"
                      >
                        <ShieldAlertIcon class="size-4 text-destructive" />
                        Geschützter Artikel (keine Reservierung möglich)
                      </Label>
                    </div>
                    <p class="text-xs text-muted-foreground mt-1 ml-6">
                      Geschützte Artikel können nicht über das
                      Reservierungssystem reserviert werden.
                    </p>
                  </div>

                  <div class="col-span-2">
                    <Label
                      id="item-highlight-color-label"
                      @class="mb-2 block"
                    >Markierungsfarbe</Label>
                    <HighlightColorPicker
                      @value={{this.values.highlight_color}}
                      @onChange={{this.setHighlightColor}}
                      @labelledBy="item-highlight-color-label"
                      @swatchClass="w-10 h-10"
                      @class="flex-wrap"
                    />
                  </div>

                  <div class="col-span-2">
                    <Label @for="internal_note">Interne Notiz</Label>
                    <Textarea
                      id="internal_note"
                      @class="mt-1"
                      rows="3"
                      value={{this.values.internal_note}}
                      {{on "input" (fn this.setField "internal_note")}}
                    />
                  </div>
                </div>
              </section>

              {{#unless this.isNewItem}}
                <section class="space-y-4">
                  <div class="border-b pb-2 mb-4">
                    <h3 class="font-semibold text-lg">Leihverlauf</h3>
                  </div>
                  {{#if this.isLoadingHistory}}
                    <div class="flex justify-center py-4">
                      <div
                        class="h-6 w-6 animate-spin border-4 border-primary border-t-transparent rounded-full"
                      ></div>
                    </div>
                  {{else if this.rentals.length}}
                    <div class="border rounded-lg overflow-hidden shadow-sm">
                      <table class="w-full text-sm">
                        <thead class="bg-muted/70">
                          <tr class="border-b">
                            <th
                              class="px-4 py-3 text-left font-semibold"
                            >Nutzer</th>
                            <th
                              class="px-4 py-3 text-left font-semibold"
                            >Ausgeliehen</th>
                            <th
                              class="px-4 py-3 text-left font-semibold"
                            >Erwartet</th>
                            <th
                              class="px-4 py-3 text-left font-semibold"
                            >Zurückgegeben</th>
                            <th
                              class="px-4 py-3 text-left font-semibold"
                            >Status</th>
                          </tr>
                        </thead>
                        <tbody class="bg-background">
                          {{#each this.rentals key="id" as |rental|}}
                            {{#let
                              (calculateRentalStatus rental)
                              as |rentalStatus|
                            }}
                              <tr
                                class="border-b last:border-0 hover:bg-muted/30 transition-colors"
                              >
                                <td class="px-4 py-3 font-medium">
                                  {{customerName rental}}
                                </td>
                                <td
                                  class="px-4 py-3 text-muted-foreground"
                                >{{formatDate rental.rented_on}}</td>
                                <td
                                  class="px-4 py-3 text-muted-foreground"
                                >{{formatDate rental.expected_on}}</td>
                                <td class="px-4 py-3 text-muted-foreground">
                                  {{if
                                    rental.returned_on
                                    (formatDate rental.returned_on)
                                    "—"
                                  }}
                                </td>
                                <td class="px-4 py-3">
                                  <Badge
                                    @variant={{formHistoryBadge rentalStatus}}
                                  >
                                    {{getRentalStatusLabel rentalStatus}}
                                  </Badge>
                                </td>
                              </tr>
                            {{/let}}
                          {{/each}}
                        </tbody>
                      </table>
                    </div>
                  {{else}}
                    <p
                      class="text-sm text-muted-foreground py-4 text-center bg-muted/30 rounded-md"
                    >
                      Keine Leihvorgänge
                    </p>
                  {{/if}}
                </section>
              {{/unless}}
            </form>
          {{else}}
            <div class="space-y-6 px-6">
              {{#if @item.description}}
                <section>
                  <div class="border rounded-lg p-4 bg-muted/30">
                    <div class={{CARD_LABEL_CLASS}}>
                      Beschreibung
                    </div>
                    <p
                      class="text-base whitespace-pre-wrap"
                    >{{@item.description}}</p>
                  </div>
                </section>
              {{/if}}

              <section class="grid grid-cols-2 gap-4">
                <div class="border rounded-lg p-4 bg-muted/30">
                  <div class={{CARD_LABEL_CLASS}}>
                    Kategorien
                  </div>
                  <div class="flex flex-wrap gap-1.5">
                    {{#each @item.category as |cat|}}
                      <Badge @variant="secondary" @class="text-sm">
                        {{getCategoryLabel cat}}
                      </Badge>
                    {{else}}
                      <span class="text-base text-muted-foreground">Keine</span>
                    {{/each}}
                  </div>
                </div>

                <div class="border rounded-lg p-4 bg-muted/30">
                  <div class={{CARD_LABEL_CLASS}}>
                    Anzahl Exemplare
                  </div>
                  <p class="text-2xl font-bold">{{if
                      @item.copies
                      @item.copies
                      0
                    }}</p>
                </div>

                <div class="border rounded-lg p-4 bg-muted/30">
                  <div class={{CARD_LABEL_CLASS}}>
                    Teile
                  </div>
                  <p class="text-2xl font-bold">{{partsText @item}}</p>
                </div>

                <div class="border rounded-lg p-4 bg-muted/30">
                  <div class={{CARD_LABEL_CLASS}}>
                    Hinzugefügt am
                  </div>
                  <p class="text-base font-semibold">
                    {{if @item (formatDate @item.added_on) "—"}}
                  </p>
                </div>

                <div class="border rounded-lg p-4 bg-muted/30">
                  <div class={{CARD_LABEL_CLASS}}>
                    UVP
                  </div>
                  <p class="text-base font-semibold">
                    {{this.msrpText}}
                  </p>
                </div>

                {{#if @item.synonyms.length}}
                  <div class="border rounded-lg p-4 bg-muted/30">
                    <div class={{CARD_LABEL_CLASS}}>
                      Synonyme
                    </div>
                    <p class="text-base">
                      {{synonymsText @item}}
                    </p>
                  </div>
                {{/if}}
              </section>

              {{#if this.hasFurtherDetails}}
                <section>
                  <div class="border rounded-lg p-4 bg-muted/30 space-y-4">
                    <div
                      class="text-xs font-medium text-muted-foreground uppercase tracking-wide"
                    >
                      Weitere Details
                    </div>

                    {{#if @item.packaging}}
                      <div>
                        <div
                          class="text-xs font-medium text-muted-foreground mb-1"
                        >
                          Verpackung
                        </div>
                        <p
                          class="text-base whitespace-pre-wrap"
                        >{{@item.packaging}}</p>
                      </div>
                    {{/if}}

                    {{#if @item.manual}}
                      <div>
                        <div
                          class="text-xs font-medium text-muted-foreground mb-1"
                        >
                          Anleitung
                        </div>
                        <p
                          class="text-base whitespace-pre-wrap"
                        >{{@item.manual}}</p>
                      </div>
                    {{/if}}

                    {{#if @item.internal_note}}
                      <div>
                        <div
                          class="text-xs font-medium text-muted-foreground mb-1"
                        >
                          Interne Notiz
                        </div>
                        <p
                          class="text-base whitespace-pre-wrap"
                        >{{@item.internal_note}}</p>
                      </div>
                    {{/if}}
                  </div>
                </section>
              {{/if}}

              {{#if this.existingImages.length}}
                <section>
                  <div
                    class="text-sm font-medium text-muted-foreground uppercase tracking-wide mb-3"
                  >
                    Bilder
                  </div>
                  <div
                    class="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-4"
                  >
                    {{#each this.existingImages as |imageName|}}
                      <div
                        class="aspect-square rounded-lg border border-border overflow-hidden bg-muted"
                      >
                        <img
                          src={{this.imageUrl imageName}}
                          alt={{@item.name}}
                          class="w-full h-full object-cover"
                          loading="lazy"
                          decoding="async"
                          width="200"
                          height="200"
                        />
                      </div>
                    {{/each}}
                  </div>
                </section>
              {{/if}}

              {{#if this.showViewHistory}}
                <section>
                  <div
                    class="text-sm font-medium text-muted-foreground uppercase tracking-wide mb-3"
                  >
                    Ausleihhistorie
                  </div>
                  <div class="border rounded-lg overflow-hidden">
                    <table class="w-full">
                      <thead class="bg-muted/50">
                        <tr>
                          <th class={{VIEW_TH_CLASS}}>
                            Nutzer
                          </th>
                          <th class={{VIEW_TH_CLASS}}>
                            Ausgeliehen
                          </th>
                          <th class={{VIEW_TH_CLASS}}>
                            Status
                          </th>
                        </tr>
                      </thead>
                      <tbody class="divide-y">
                        {{#each this.recentRentals key="id" as |rental|}}
                          {{#let
                            (calculateRentalStatus rental)
                            as |rentalStatus|
                          }}
                            <tr class="hover:bg-muted/30">
                              <td class="px-4 py-3 text-sm">
                                {{customerName rental}}
                              </td>
                              <td class="px-4 py-3 text-sm">
                                {{if
                                  rental.rented_on
                                  (formatDate rental.rented_on)
                                  "—"
                                }}
                              </td>
                              <td class="px-4 py-3">
                                <Badge
                                  @variant={{viewHistoryBadge rentalStatus}}
                                >
                                  {{getRentalStatusLabel rentalStatus}}
                                </Badge>
                              </td>
                            </tr>
                          {{/let}}
                        {{/each}}
                      </tbody>
                    </table>
                  </div>
                  {{#if this.hasMoreRentals}}
                    <p class="text-xs text-muted-foreground mt-2">
                      Zeige 5 von
                      {{this.rentals.length}}
                      Ausleihungen
                    </p>
                  {{/if}}
                </section>
              {{/if}}
            </div>
          {{/if}}
        </div>

        {{#if this.isEditMode}}
          <SheetFooter @class="border-t pt-4 px-6 shrink-0 bg-background">
            <Button
              @variant="outline"
              @disabled={{this.isLoading}}
              {{on "click" this.handleCancel}}
            >
              <XIcon class="size-4 mr-2" />
              Abbrechen
            </Button>
            <Button
              @type="submit"
              @disabled={{this.isLoading}}
              {{on "click" this.handleSave}}
            >
              <SaveIcon class="size-4 mr-2" />
              {{if this.isLoading "Speichern..." "Speichern"}}
            </Button>
          </SheetFooter>
        {{else if @item.id}}
          <SheetFooter @class="border-t pt-4 px-6 shrink-0 bg-background">
            <div class="flex justify-between w-full gap-2">
              <div class="flex gap-2">
                <Button @variant="outline" {{on "click" this.close}}>
                  <XIcon class="size-4 mr-2" />
                  Schließen
                </Button>
                <Button
                  @variant="destructive"
                  @disabled={{this.isLoading}}
                  {{on "click" (fn this.setShowDeleteDialog true)}}
                >
                  <Trash2Icon class="size-4 mr-2" />
                  Löschen
                </Button>
              </div>
              <div class="flex gap-2">
                <Button
                  @variant="outline"
                  {{on "click" this.openLabelDesigner}}
                >
                  <Tag class="size-4 mr-2" />
                  Etikett drucken
                </Button>
                <Button
                  @variant="default"
                  @disabled={{this.notInStock}}
                  title={{if
                    this.notInStock
                    "Artikel ist nicht verfügbar"
                    "Ausleihen"
                  }}
                  {{on "click" (fn this.setRentalSheetOpen true)}}
                >
                  <PlusCircleIcon class="size-4 mr-2" />
                  Ausleihen
                </Button>
                <Button @variant="outline" {{on "click" this.startEdit}}>
                  <PencilIcon class="size-4 mr-2" />
                  Bearbeiten
                </Button>
              </div>
            </div>
          </SheetFooter>
        {{/if}}

        <div
          data-slot="sheet-overlay-content"
          class="pointer-events-none fixed inset-0 animate-in fade-in-0 delay-500 fill-mode-backwards group-data-[state=closed]/sheet:hidden [&>*]:pointer-events-auto"
        >
          {{#if this.isEditMode}}
            <FormHelpPanel
              @content={{DOCUMENTATION.itemForm}}
              @isCollapsed={{this.help.isCollapsed}}
              @onToggle={{this.help.toggle}}
            />
          {{/if}}
        </div>
      </SheetContent>
    </Sheet>

    <Dialog
      @open={{this.showCancelDialog}}
      @onOpenChange={{this.setShowCancelDialog}}
    >
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Änderungen verwerfen?</DialogTitle>
          <DialogDescription>
            Sie haben ungespeicherte Änderungen. Möchten Sie diese wirklich
            verwerfen?
          </DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button
            @variant="outline"
            {{on "click" (fn this.setShowCancelDialog false)}}
          >
            Zurück
          </Button>
          <Button
            @variant="destructive"
            {{on "click" this.handleConfirmCancel}}
          >
            Verwerfen
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>

    <Dialog
      @open={{this.showDeleteDialog}}
      @onOpenChange={{this.setShowDeleteDialog}}
    >
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Artikel löschen?</DialogTitle>
          <DialogDescription>
            Möchten Sie diesen Artikel wirklich löschen? Diese Aktion kann nicht
            rückgängig gemacht werden.
          </DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button
            @variant="outline"
            {{on "click" (fn this.setShowDeleteDialog false)}}
          >
            Abbrechen
          </Button>
          <Button
            @variant="destructive"
            @disabled={{this.isLoading}}
            {{on "click" this.handleDelete}}
          >
            Löschen
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>

    {{#if @item.id}}
      <RentalDetailSheet
        @rental={{null}}
        @open={{this.isRentalSheetOpen}}
        @onOpenChange={{this.setRentalSheetOpen}}
        @preloadedItems={{this.preloadedItems}}
        @onSave={{this.handleRentalSaved}}
      />
    {{/if}}
  </template>
}

export { ItemDetailSheet };
