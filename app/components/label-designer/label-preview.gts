/**
 * Label preview with type selection, print and image/PDF download
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { on } from '@ember/modifier';
import { type Registry as Services, service } from '@ember/service';
import { modifier } from 'ember-modifier';
import { t } from 'ember-intl';
import { Button } from '@/components/ui/button';
import { Label } from '@/components/ui/label';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import {
  canvasesToPdf,
  downloadUrl,
  labelToCanvas,
} from '@/lib/label-designer/export';
import type ToastService from '@/services/toast';
import type { Item } from '@/types';
import { ItemLabel, type LabelType } from './labels';
import Download from '~icons/lucide/download';
import Printer from '~icons/lucide/printer';

const LABEL_TYPES: LabelType[] = ['default', 'compact', 'cord'];

const typeKey = (type: LabelType) => `label-designer.type.${type}`;
const typeDescriptionKey = (type: LabelType) =>
  `label-designer.type.${type}-description`;

const padIid = (item: Item) => String(item.iid).padStart(4, '0');

const nextFrame = () => new Promise((resolve) => setTimeout(resolve, 100));

interface LabelPreviewSignature {
  Args: {
    items: Item[];
    labelType: LabelType;
    onLabelTypeChange: (type: LabelType) => void;
  };
}

export class LabelPreview extends Component<LabelPreviewSignature> {
  @service declare intl: Services['intl'];
  @service declare toast: ToastService;

  @tracked isDownloading = false;
  labelContainer: HTMLElement | null = null;

  captureContainer = modifier((element: HTMLElement) => {
    this.labelContainer = element;
    return () => {
      this.labelContainer = null;
    };
  });

  get printTarget() {
    return document.body;
  }

  get showCount() {
    return this.args.items.length > 1;
  }

  changeType = (value: string) => {
    this.args.onLabelTypeChange(value as LabelType);
  };

  print = () => {
    window.print();
  };

  labelElements(): HTMLElement[] | null {
    if (!this.labelContainer) {
      this.toast.error(this.intl.t('label-designer.action.label-missing'));
      return null;
    }
    const elements = Array.from(
      this.labelContainer.querySelectorAll<HTMLElement>('.label-print-area'),
    );
    if (elements.length === 0) {
      this.toast.error(this.intl.t('label-designer.action.labels-missing'));
      return null;
    }
    return elements;
  }

  async waitForFonts() {
    await document.fonts.ready;
    await nextFrame();
  }

  downloadImages = async (format: 'png' | 'jpg') => {
    this.isDownloading = true;
    try {
      const elements = this.labelElements();
      if (!elements) return;
      await this.waitForFonts();

      for (let i = 0; i < elements.length; i++) {
        const canvas = await labelToCanvas(elements[i]);
        const url =
          format === 'png'
            ? canvas.toDataURL('image/png')
            : canvas.toDataURL('image/jpeg', 0.95);
        downloadUrl(
          url,
          `label-${padIid(this.args.items[i])}-${this.args.labelType}.${format}`,
        );
        if (i < elements.length - 1) await nextFrame();
      }

      this.toast.success(
        this.intl.t(`label-designer.action.downloaded-${format}`, {
          count: elements.length,
        }),
      );
    } catch (error) {
      console.error(`Error downloading ${format.toUpperCase()}:`, error);
      this.toast.error(
        this.intl.t(`label-designer.action.download-error-${format}`),
      );
    } finally {
      if (!isDestroying(this) && !isDestroyed(this)) this.isDownloading = false;
    }
  };

  downloadPng = () => this.downloadImages('png');
  downloadJpg = () => this.downloadImages('jpg');

  downloadPdf = async () => {
    this.isDownloading = true;
    try {
      const elements = this.labelElements();
      if (!elements) return;
      await this.waitForFonts();

      const canvases = [];
      for (const element of elements)
        canvases.push(await labelToCanvas(element));
      const pdf = canvasesToPdf(canvases, 100, 50);

      const { items, labelType } = this.args;
      const filename =
        items.length === 1
          ? `label-${padIid(items[0])}-${labelType}.pdf`
          : `labels-${padIid(items[0])}-to-${padIid(items[items.length - 1])}-${labelType}.pdf`;
      const url = URL.createObjectURL(pdf);
      downloadUrl(url, filename);
      setTimeout(() => URL.revokeObjectURL(url), 1000);

      this.toast.success(
        this.intl.t('label-designer.action.downloaded-pdf', {
          count: elements.length,
        }),
      );
    } catch (error) {
      console.error('Error downloading PDF:', error);
      this.toast.error(this.intl.t('label-designer.action.download-error-pdf'));
    } finally {
      if (!isDestroying(this) && !isDestroyed(this)) this.isDownloading = false;
    }
  };

  <template>
    <div class="space-y-6">
      <div class="space-y-3">
        <Label>{{t "label-designer.type.label"}}</Label>
        <RadioGroup @value={{@labelType}} @onValueChange={{this.changeType}}>
          <div class="grid grid-cols-1 md:grid-cols-3 gap-3">
            {{#each LABEL_TYPES as |type|}}
              <div class="flex items-start space-x-2">
                <RadioGroupItem @value={{type}} id={{type}} />
                <div class="flex-1">
                  <Label @for={{type}} @class="font-medium cursor-pointer">
                    {{t (typeKey type)}}
                  </Label>
                  <p class="text-xs text-muted-foreground mt-0.5">
                    {{t (typeDescriptionKey type)}}
                  </p>
                </div>
              </div>
            {{/each}}
          </div>
        </RadioGroup>
      </div>

      <div class="space-y-3">
        <Label>
          {{t "label-designer.preview.label"}}
          {{#if this.showCount}}
            {{t "label-designer.preview.count" count=@items.length}}
          {{/if}}
        </Label>
        <div
          class="border-2 border-dashed border-border p-8 bg-muted/20 overflow-auto max-h-[600px]"
        >
          <div class="space-y-8" {{this.captureContainer}}>
            {{#each @items as |item|}}
              <div class="border-1 border">
                <ItemLabel @item={{item}} @labelType={{@labelType}} />
              </div>
            {{/each}}
          </div>
        </div>
      </div>

      <div class="grid grid-cols-1 md:grid-cols-4 gap-2">
        <Button @variant="default" {{on "click" this.print}}>
          <Printer class="mr-2 h-4 w-4" />
          {{t "label-designer.action.print"}}
        </Button>
        <Button
          @variant="outline"
          @disabled={{this.isDownloading}}
          {{on "click" this.downloadPng}}
        >
          <Download class="mr-2 h-4 w-4" />
          PNG
        </Button>
        <Button
          @variant="outline"
          @disabled={{this.isDownloading}}
          {{on "click" this.downloadJpg}}
        >
          <Download class="mr-2 h-4 w-4" />
          JPG
        </Button>
        <Button
          @variant="outline"
          @disabled={{this.isDownloading}}
          {{on "click" this.downloadPdf}}
        >
          <Download class="mr-2 h-4 w-4" />
          PDF
        </Button>
      </div>

      {{! React's print CSS hides everything but leaves the label at its on-screen offset; this copy prints one label per page }}
      {{#in-element this.printTarget insertBefore=null}}
        <div class="label-print-sheet">
          {{#each @items as |item|}}
            <ItemLabel @item={{item}} @labelType={{@labelType}} />
          {{/each}}
        </div>
      {{/in-element}}
      <style>
        .label-print-sheet {
          display: none;
        }
        @media print {
          body > :not(.label-print-sheet) {
            display: none !important;
          }
          .label-print-sheet {
            display: block;
          }
          .label-print-sheet .label-print-area:not(:last-child) {
            break-after: page;
          }
          @page {
            size: 100mm 50mm;
            margin: 0;
          }
        }
      </style>
    </div>
  </template>
}
