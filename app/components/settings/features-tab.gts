/**
 * Settings tab: reservations on/off and image compression
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { concat, fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import { type Registry as Services, service } from '@ember/service';
import { modifier } from 'ember-modifier';
import { t } from 'ember-intl';
import { eq, not, or } from 'ember-truth-helpers';
import { Button } from '@/components/ui/button';
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select';
import { Switch } from '@/components/ui/switch';
import {
  compressImageWithOutcome,
  readImageDimensions,
  type CompressResult,
} from '@/lib/image/compress';
import { pb } from '@/lib/pocketbase/client';
import {
  addImageCompressionField,
  hasImageCompressionField,
} from '@/lib/pocketbase/settings-schema';
import { clampNumberInput } from '@/lib/utils/number-input';
import type { ImageCompressionSettings, ImageOutputFormat } from '@/types';
import type SettingsService from '@/services/settings';
import type ToastService from '@/services/toast';
import AlertTriangle from '~icons/lucide/triangle-alert';
import Calendar from '~icons/lucide/calendar';
import ImageDown from '~icons/lucide/image-down';
import Loader2 from '~icons/lucide/loader-circle';
import { currentLocale } from '@/lib/i18n';

const OUTPUT_FORMATS: ImageOutputFormat[] = ['keep', 'webp', 'jpeg'];

const formatKey = (format: string) =>
  `settings.features.output-format-option.${format}`;

export class FeaturesTab extends Component {
  @service declare intl: Services['intl'];
  @service declare settings: SettingsService;
  @service declare toast: ToastService;

  @tracked reservationsEnabled: boolean;
  @tracked ic: ImageCompressionSettings;
  @tracked isSaving = false;
  @tracked fieldStatus: 'unknown' | 'present' | 'missing' = 'unknown';
  @tracked isMigrating = false;

  constructor(owner: Owner, args: object) {
    super(owner, args);
    this.reservationsEnabled = this.settings.reservations_enabled;
    this.ic = this.settings.image_compression;
    void hasImageCompressionField(pb.baseURL, pb.authStore.token).then(
      (present) => {
        if (!this.isGone) this.fieldStatus = present ? 'present' : 'missing';
      },
    );
  }

  get isGone() {
    return isDestroying(this) || isDestroyed(this);
  }

  get compressionDisabled() {
    return this.fieldStatus !== 'present' || !this.ic.enabled;
  }

  updateIc = <K extends keyof ImageCompressionSettings>(
    key: K,
    value: ImageCompressionSettings[K],
  ) => {
    this.ic = { ...this.ic, [key]: value };
  };

  setNumber = (
    key: 'max_dimension_px' | 'skip_if_smaller_than_kb' | 'quality',
    value: number,
  ) => this.updateIc(key, value);

  setReservationsEnabled = (v: boolean) => (this.reservationsEnabled = v);
  setIcEnabled = (v: boolean) => this.updateIc('enabled', v);
  setOutputFormat = (v: string) =>
    this.updateIc('output_format', v as ImageOutputFormat);

  handleAddField = async () => {
    this.isMigrating = true;
    try {
      const result = await addImageCompressionField(
        pb.baseURL,
        pb.authStore.token,
      );
      if (!result.success)
        throw new Error(
          result.error ||
            this.intl.t('settings.missing-collection.unknown-error'),
        );
      this.toast.success(this.intl.t('settings.features.field-added'));
      if (!this.isGone) this.fieldStatus = 'present';
      await this.settings.refreshSettings();
    } catch (error) {
      console.error('Failed to add image_compression field:', error);
      const message =
        error instanceof Error
          ? error.message
          : this.intl.t('settings.missing-collection.unknown-error');
      this.toast.error(
        this.intl.t('settings.features.migration-error', { message }),
      );
    } finally {
      if (!this.isGone) this.isMigrating = false;
    }
  };

  handleSave = async () => {
    this.isSaving = true;
    try {
      const success = await this.settings.updateSettings({
        reservations_enabled: this.reservationsEnabled,
        ...(this.fieldStatus === 'present'
          ? { image_compression: this.ic }
          : {}),
      });
      if (success) {
        this.toast.success(this.intl.t('settings.features.saved'));
      }
    } catch (error) {
      console.error('Failed to save feature settings:', error);
      this.toast.error(this.intl.t('settings.save-error'));
    } finally {
      if (!this.isGone) this.isSaving = false;
    }
  };

  <template>
    <div class="space-y-6">
      <Card>
        <CardHeader>
          <CardTitle @class="flex items-center gap-2">
            <Calendar class="h-5 w-5" />
            {{t "settings.features.reservations-title"}}
          </CardTitle>
          <CardDescription>
            {{t "settings.features.reservations-description"}}
          </CardDescription>
        </CardHeader>
        <CardContent @class="space-y-4">
          <div class="flex items-center justify-between">
            <div class="space-y-0.5">
              <Label @for="reservations-enabled">{{t
                  "settings.features.reservations-enabled"
                }}</Label>
              <p class="text-xs text-muted-foreground">
                {{t "settings.features.reservations-enabled-description"}}
              </p>
            </div>
            <Switch
              id="reservations-enabled"
              @checked={{this.reservationsEnabled}}
              @onCheckedChange={{this.setReservationsEnabled}}
            />
          </div>

          {{#unless this.reservationsEnabled}}
            <div class="flex items-start gap-2 p-3 bg-muted text-sm">
              <AlertTriangle class="h-4 w-4 text-amber-500 mt-0.5 shrink-0" />
              <p>{{t "settings.features.reservations-warning"}}</p>
            </div>
          {{/unless}}
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle @class="flex items-center gap-2">
            <ImageDown class="h-5 w-5" />
            {{t "settings.features.compression-title"}}
          </CardTitle>
          <CardDescription>
            {{t "settings.features.compression-description"}}
          </CardDescription>
        </CardHeader>
        <CardContent @class="space-y-4">
          {{#if (eq this.fieldStatus "missing")}}
            <div
              class="flex items-start gap-2 p-3 bg-amber-50 dark:bg-amber-950/30 border border-amber-200 dark:border-amber-900 text-sm"
            >
              <AlertTriangle class="h-4 w-4 text-amber-600 mt-0.5 shrink-0" />
              <div class="space-y-2 flex-1">
                <p>
                  {{t "settings.features.field-missing-before"}}
                  <code class="bg-muted px-1 rounded text-xs">settings</code>{{t
                    "settings.features.field-missing-after"
                  }}
                </p>
                <Button
                  @size="sm"
                  @variant="outline"
                  @disabled={{this.isMigrating}}
                  {{on "click" this.handleAddField}}
                >
                  {{#if this.isMigrating}}
                    <Loader2 class="mr-2 h-3 w-3 animate-spin" />
                    {{t "settings.features.migrating"}}
                  {{else}}
                    {{t "settings.features.add-field"}}
                  {{/if}}
                </Button>
              </div>
            </div>
          {{/if}}

          <div class="flex items-center justify-between">
            <div class="space-y-0.5">
              <Label @for="ic-enabled">{{t
                  "settings.features.compression-enabled"
                }}</Label>
              <p class="text-xs text-muted-foreground">
                {{t "settings.features.compression-enabled-description"}}
              </p>
            </div>
            <Switch
              id="ic-enabled"
              @checked={{this.ic.enabled}}
              @onCheckedChange={{this.setIcEnabled}}
              @disabled={{not (eq this.fieldStatus "present")}}
            />
          </div>

          <div class="grid gap-4 sm:grid-cols-2">
            <div class="space-y-2">
              <Label @for="ic-max-dim">{{t
                  "settings.features.max-dimension"
                }}</Label>
              <ClampedNumberInput
                id="ic-max-dim"
                @min={{64}}
                @max={{8192}}
                @value={{this.ic.max_dimension_px}}
                @onCommit={{fn this.setNumber "max_dimension_px"}}
                @disabled={{this.compressionDisabled}}
              />
              <p class="text-xs text-muted-foreground">{{t
                  "settings.features.max-dimension-hint"
                }}</p>
            </div>

            <div class="space-y-2">
              <Label @for="ic-skip-kb">{{t "settings.features.skip-kb"}}</Label>
              <ClampedNumberInput
                id="ic-skip-kb"
                @min={{0}}
                @value={{this.ic.skip_if_smaller_than_kb}}
                @onCommit={{fn this.setNumber "skip_if_smaller_than_kb"}}
                @disabled={{this.compressionDisabled}}
              />
              <p class="text-xs text-muted-foreground">{{t
                  "settings.features.skip-kb-hint"
                }}</p>
            </div>
          </div>

          <div class="space-y-2">
            <Label @for="ic-quality">{{t "settings.features.quality"}}</Label>
            <ClampedNumberInput
              id="ic-quality"
              @min={{1}}
              @max={{100}}
              @value={{this.ic.quality}}
              @onCommit={{fn this.setNumber "quality"}}
              @disabled={{this.compressionDisabled}}
            />
            <p class="text-xs text-muted-foreground">
              {{t "settings.features.quality-hint"}}
            </p>
          </div>

          <div class="space-y-2">
            <Label @for="ic-format">{{t
                "settings.features.output-format"
              }}</Label>
            <Select
              @value={{this.ic.output_format}}
              @onValueChange={{this.setOutputFormat}}
              @disabled={{this.compressionDisabled}}
            >
              <SelectTrigger id="ic-format">
                <SelectValue>{{t
                    (formatKey this.ic.output_format)
                  }}</SelectValue>
              </SelectTrigger>
              <SelectContent>
                {{#each OUTPUT_FORMATS as |format|}}
                  <SelectItem @value={{format}}>
                    <div class="flex flex-col">
                      <span>{{t (formatKey format)}}</span>
                      <span class="text-xs text-muted-foreground">{{t
                          (concat (formatKey format) "-description")
                        }}</span>
                    </div>
                  </SelectItem>
                {{/each}}
              </SelectContent>
            </Select>
          </div>

          <CompressionPreview @settings={{this.ic}} />
        </CardContent>
      </Card>

      <div class="flex justify-end">
        <Button @disabled={{this.isSaving}} {{on "click" this.handleSave}}>
          {{if this.isSaving (t "settings.saving") (t "settings.save")}}
        </Button>
      </div>
    </div>
  </template>
}

interface ClampedNumberInputSignature {
  Element: HTMLInputElement;
  Args: {
    value: number;
    min: number;
    max?: number;
    /** Called with the clamped value on blur or Enter */
    onCommit: (value: number) => void;
    disabled?: boolean;
  };
}

/**
 * Number input that clamps only on commit (blur or Enter); clamping on every
 * keystroke turned "1200" into 64 after the first digit.
 */
class ClampedNumberInput extends Component<ClampedNumberInputSignature> {
  @tracked draft: string | null = null;

  get max() {
    return this.args.max ?? Infinity;
  }

  get shown() {
    return this.draft ?? String(this.args.value);
  }

  handleInput = (e: Event) => {
    this.draft = (e.target as HTMLInputElement).value;
  };

  commit = () => {
    const next = clampNumberInput(
      this.shown,
      this.args.min,
      this.max,
      this.args.value,
    );
    this.draft = null;
    if (next !== this.args.value) this.args.onCommit(next);
  };

  handleKeyDown = (e: KeyboardEvent) => {
    if (e.key === 'Enter') this.commit();
  };

  <template>
    <Input
      @type="number"
      min={{@min}}
      max={{@max}}
      value={{this.shown}}
      disabled={{@disabled}}
      {{on "input" this.handleInput}}
      {{on "blur" this.commit}}
      {{on "keydown" this.handleKeyDown}}
      ...attributes
    />
  </template>
}

type Dimensions = { width: number; height: number } | null;

interface PreviewState {
  original: File;
  originalDims: Dimensions;
  result: CompressResult;
  resultDims: Dimensions;
}

const formatKb = (bytes: number) =>
  `${(bytes / 1024).toLocaleString(currentLocale(), { maximumFractionDigits: 1 })} KB`;
const formatDimensions = (d: Dimensions) =>
  d ? `${d.width} × ${d.height} px` : '–';

/**
 * Runs the compression helper on a local test image with the current
 * (possibly unsaved) settings. Nothing is uploaded.
 */
class CompressionPreview extends Component<{
  Args: { settings: ImageCompressionSettings };
}> {
  @tracked file: File | null = null;
  @tracked preview: PreviewState | null = null;

  // re-runs (debounced) whenever the test file or the settings change
  run = modifier(
    (
      _el: Element,
      [file, settings]: [File | null, ImageCompressionSettings],
    ) => {
      if (!file) return;
      let cancelled = false;
      const timer = setTimeout(() => {
        void (async () => {
          // sequential: two concurrent decodes of a large photo can exhaust
          // memory on mobile Safari
          const originalDims = await readImageDimensions(file);
          const result = await compressImageWithOutcome(file, settings);
          const resultDims =
            result.file === file
              ? originalDims
              : await readImageDimensions(result.file);
          if (!cancelled)
            this.preview = { original: file, originalDims, result, resultDims };
        })();
      }, 300);
      return () => {
        cancelled = true;
        clearTimeout(timer);
      };
    },
  );

  get saved() {
    const p = this.preview;
    return p && p.result.outcome === 'compressed'
      ? Math.round((1 - p.result.file.size / p.original.size) * 100)
      : null;
  }

  get keptNote() {
    const outcome = this.preview?.result.outcome;
    return outcome && outcome !== 'compressed'
      ? `settings.features.preview.kept.${outcome}`
      : null;
  }

  handleChange = (e: Event) => {
    const next = (e.target as HTMLInputElement).files?.[0] ?? null;
    this.file = next;
    if (!next) this.preview = null;
  };

  <template>
    <div class="space-y-2 border-t pt-4" {{this.run this.file @settings}}>
      <Label @for="ic-preview">{{t "settings.features.preview.label"}}</Label>
      <Input
        id="ic-preview"
        @type="file"
        accept="image/*"
        {{on "change" this.handleChange}}
      />
      <p class="text-xs text-muted-foreground">
        {{t "settings.features.preview.hint"}}
      </p>

      {{#if this.preview}}
        <div class="space-y-1 text-sm">
          <p>
            <span class="text-muted-foreground">{{t
                "settings.features.preview.original"
              }}</span>
            {{formatKb this.preview.original.size}}
            ·
            {{formatDimensions this.preview.originalDims}}
          </p>
          <p>
            <span class="text-muted-foreground">{{t
                "settings.features.preview.after"
              }}</span>
            {{formatKb this.preview.result.file.size}}
            ·
            {{formatDimensions this.preview.resultDims}}
            {{#if (or (eq this.saved 0) this.saved)}}
              {{t "settings.features.preview.saved" percent=this.saved}}
            {{/if}}
          </p>
          {{#if this.keptNote}}
            <p class="text-xs text-muted-foreground">{{t this.keptNote}}</p>
          {{/if}}
        </div>
      {{/if}}
    </div>
  </template>
}
