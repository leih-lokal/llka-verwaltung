/**
 * Label designs, 100mm x 50mm each: default (large QR code), compact (row of
 * QR codes) and cord (flags that wrap around a cable)
 */

import type { TOC } from '@ember/component/template-only';
import { t } from 'ember-intl';
import { eq } from 'ember-truth-helpers';
import { qrModules, qrPath } from '@/lib/label-designer/qr';
import type { Item } from '@/types';

export type LabelType = 'default' | 'compact' | 'cord';

const paddedId = (item: Item) => String(item.iid).padStart(4, '0');
const idFirstPart = (item: Item) => paddedId(item).slice(0, 2);
const idSecondPart = (item: Item) => paddedId(item).slice(2);
const qrSize = (value: string) => qrModules(value).length;
const qrDarkPath = (value: string) => qrPath(qrModules(value));

const SEVEN = [1, 2, 3, 4, 5, 6, 7];

interface QrSvgSignature {
  Args: {
    /** Encoded text */
    value: string;
    /** Width and height attribute, overridden by the style */
    size: number;
    fgColor?: string;
    bgColor?: string;
  };
}

const QrSvg: TOC<QrSvgSignature> = <template>
  <svg
    height={{@size}}
    width={{@size}}
    viewBox="0 0 {{qrSize @value}} {{qrSize @value}}"
    role="img"
    style="width: 100%; height: 100%;"
  >
    <path
      fill={{if @bgColor @bgColor "#FFFFFF"}}
      d="M0,0 h{{qrSize @value}}v{{qrSize @value}}H0z"
      shape-rendering="crispEdges"
    />
    <path
      fill={{if @fgColor @fgColor "#000000"}}
      d={{qrDarkPath @value}}
      shape-rendering="crispEdges"
    />
  </svg>
</template>;

interface LabelSignature {
  Args: {
    item: Item;
  };
}

const DefaultLabel: TOC<LabelSignature> = <template>
  <div
    class="label-print-area"
    style="width: 100mm; height: 50mm; background-color: white; position: relative; overflow: hidden;"
  >
    <div
      style="width: 100%; height: 100%; display: flex; flex-direction: row; font-family: 'Univers LT Std', sans-serif; color: black; border: 2mm black solid;"
    >
      <div
        style="position: absolute; left: 2mm; top: 2mm; width: 42mm; height: 35mm; padding: 2mm; border: 4px black solid; background-color: black;"
      >
        <QrSvg
          @value={{paddedId @item}}
          @size={{75}}
          @fgColor="white"
          @bgColor="black"
        />
      </div>

      <div
        style="position: absolute; left: 3mm; bottom: 3mm; width: 42mm; font-family: 'Univers LT Std', sans-serif; font-size: 11pt; font-weight: 700; line-height: 1.1; word-wrap: break-word; hyphens: auto; overflow: hidden; max-height: 20mm;"
      >
        {{@item.name}}
      </div>

      <div
        style="position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%) rotate(-90deg); transform-origin: center center; white-space: nowrap; font-family: 'Univers LT Std', sans-serif; line-height: 1; font-size: 7pt; font-weight: 700; text-align: center;"
      >
        {{t "label-designer.label.address-vertical"}}<br />
        {{t "label-designer.label.address-vertical"}}<br />
        {{t "label-designer.label.address-vertical"}}<br />
        {{t "label-designer.label.address-vertical"}}<br />
        {{t "label-designer.label.address-vertical"}}<br />
        {{t "label-designer.label.address-vertical"}}
      </div>

      <div
        style="position: absolute; right: 2mm; top: 2mm; width: 43mm; height: 23mm; display: flex; align-items: center; justify-content: center; background-color: black; color: white;"
      >
        <span
          style="font-family: 'Univers LT Std', sans-serif; font-size: 72pt; font-weight: 900; line-height: 1; white-space: nowrap; text-align: center; padding-top: 6mm;"
        >{{idFirstPart @item}}</span>
      </div>

      <div
        style="position: absolute; right: 2mm; bottom: 2mm; width: 43mm; height: 23mm; display: flex; align-items: center; justify-content: center; border: 2px solid black; background-color: white; color: black;"
      >
        <span
          style="font-family: 'Univers LT Std', sans-serif; font-size: 72pt; font-weight: 900; line-height: 1; padding-top: 6mm;"
        >{{idSecondPart @item}}</span>
      </div>
    </div>
  </div>
</template>;

const CompactLabel: TOC<LabelSignature> = <template>
  <div
    class="label-print-area"
    style="width: 100mm; height: 50mm; background-color: white; position: relative; overflow: hidden;"
  >
    <div
      style="width: 100%; height: 100%; display: flex; flex-direction: column; font-family: 'Univers LT Std', sans-serif; color: black; border: 2mm black solid;"
    >
      <div
        style="position: absolute; left: 3mm; top: 3mm; font-family: 'Univers LT Std', sans-serif; font-size: 10pt; font-weight: 400; line-height: 1.1; word-wrap: break-word; hyphens: auto; overflow: hidden; max-height: 20mm;"
      >
        {{t "label-designer.label.address-compact"}}
      </div>

      <div
        style="position: absolute; left: 3mm; top: 6.5mm; font-family: 'Univers LT Std', sans-serif; font-size: 11pt; font-weight: 700; line-height: 1.1; word-wrap: break-word; hyphens: auto; overflow: hidden; max-height: 20mm;"
      >
        {{@item.name}}
      </div>

      <div
        style="position: absolute; left: 2mm; top: 11mm; right: 2mm; height: 23mm; display: flex; flex-direction: row; border-top: 1mm solid black;"
      >
        <div
          style="flex: 1; display: flex; align-items: center; justify-content: center; background-color: black; color: white;"
        >
          <span
            style="font-family: 'Univers LT Std', sans-serif; font-size: 64pt; font-weight: 900; line-height: 1; padding-top: 5mm;"
          >{{idFirstPart @item}}</span>
        </div>
        <div
          style="flex: 1; display: flex; align-items: center; justify-content: center; background-color: white; color: black;"
        >
          <span
            style="font-family: 'Univers LT Std', sans-serif; font-size: 64pt; font-weight: 900; line-height: 1; padding-top: 5mm;"
          >{{idSecondPart @item}}</span>
        </div>
      </div>

      <div
        style="position: absolute; left: 2mm; bottom: 2mm; right: 2mm; height: 15mm; display: flex; flex-direction: row; gap: 1.5mm; align-items: center; justify-content: space-between; border-top: 1mm solid black; background-color: white; padding: 1.5mm;"
      >
        {{#each SEVEN}}
          <div style="flex: 1; height: 100%;">
            <QrSvg @value={{paddedId @item}} @size={{100}} />
          </div>
        {{/each}}
      </div>
    </div>
  </div>
</template>;

const CordLabel: TOC<LabelSignature> = <template>
  <div
    class="label-print-area"
    style="width: 100mm; height: 50mm; background-color: white; position: relative; overflow: hidden;"
  >
    <div
      style="width: 100%; height: 100%; display: flex; flex-direction: row; font-family: 'Univers LT Std', sans-serif; color: black;"
    >
      <div
        style="position: absolute; left: 0; top: 0; width: 45mm; height: 50mm; border: 2mm solid black; background-color: white; display: flex; flex-direction: column;"
      >
        <div
          style="position: absolute; left: 2mm; top: 2mm; width: 37mm; height: 37mm;"
        >
          <QrSvg
            @value={{paddedId @item}}
            @size={{100}}
            @fgColor="black"
            @bgColor="white"
          />
        </div>

        <div
          style="position: absolute; bottom: 2mm; width: 41mm; height: 5mm; display: flex; align-items: center; text-align: center; justify-content: center; font-size: 7pt; font-family: 'Univers LT Std', sans-serif; font-weight: 400; line-height: 1; padding-top: 3mm;"
        >
          {{t "label-designer.label.address-cord-city"}}
          <br />{{t "label-designer.label.address-cord-street"}}
        </div>
      </div>

      <div
        style="position: absolute; left: 45mm; top: 0; width: 10mm; height: 50mm; background-color: black; display: flex; align-items: center; justify-content: center; color: white;"
      ></div>

      <div
        style="position: absolute; left: 49mm; top: 0; width: 2mm; height: 50mm; background-color: white; display: flex; align-items: center; justify-content: center; color: white;"
      ></div>

      <div
        style="position: absolute; right: 0; top: 0; width: 45mm; height: 50mm; border: 2mm solid black; background-color: white; display: flex; flex-direction: column;"
      >
        <div
          style="position: absolute; left: 0mm; top: 0mm; right: 0mm; height: 16mm; display: flex; align-items: center; justify-content: center; background-color: black; color: white; border: 2px solid black;"
        >
          <span
            style="font-family: 'Univers LT Std', sans-serif; font-size: 50pt; font-weight: 900; line-height: 1; padding-top: 3mm;"
          >{{idFirstPart @item}}</span>
        </div>
        <div
          style="position: absolute; left: 0mm; top: 17mm; right: 0mm; height: 16mm; display: flex; align-items: center; justify-content: center; background-color: white; color: black; border-bottom: 2px solid black;"
        >
          <span
            style="font-family: 'Univers LT Std', sans-serif; font-size: 50pt; font-weight: 900; line-height: 1; padding-top: 3mm;"
          >{{idSecondPart @item}}</span>
        </div>

        <div
          style="position: absolute; left: 2mm; right: 2mm; bottom: 1mm; display: flex; align-items: center; justify-content: center;"
        >
          <span
            style="font-family: 'Univers LT Std', sans-serif; font-size: 10pt; hyphens: auto; font-weight: 700; line-height: 1.2; text-align: center; word-wrap: break-word; overflow: hidden; display: -webkit-box; -webkit-line-clamp: 4; -webkit-box-orient: vertical;"
          >{{@item.name}}</span>
        </div>
      </div>
    </div>
  </div>
</template>;

interface ItemLabelSignature {
  Args: {
    item: Item;
    labelType: LabelType;
  };
}

export const ItemLabel: TOC<ItemLabelSignature> = <template>
  {{#if (eq @labelType "compact")}}
    <CompactLabel @item={{@item}} />
  {{else if (eq @labelType "cord")}}
    <CordLabel @item={{@item}} />
  {{else}}
    <DefaultLabel @item={{@item}} />
  {{/if}}
</template>;
