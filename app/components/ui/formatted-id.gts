import Component from '@glimmer/component';
import { service } from '@ember/service';
import { cn } from '@/lib/utils';
import type SettingsService from '@/services/settings';

type IdSize = 'sm' | 'md' | 'lg' | 'xl';

interface FormattedIdSignature {
  Element: HTMLSpanElement;
  Args: {
    id: number;
    /** Default lg. */
    size?: IdSize;
    class?: string;
    /** Override the format from settings (for previews) */
    formatOverride?: string;
    /** Override the padding from settings (for previews) */
    paddingOverride?: number;
  };
}

const sizeClasses: Record<
  IdSize,
  { container: string; shitBox: string; shitText: string; simple: string }
> = {
  sm: {
    container: 'text-xs',
    shitBox: 'px-1 py-0.5 text-xs',
    shitText: 'px-0.5 text-xs',
    simple: 'text-xs',
  },
  md: {
    container: 'text-sm',
    shitBox: 'px-1.5 py-0.5 text-sm font-bold',
    shitText: 'px-0.5 text-sm font-semibold',
    simple: 'text-sm',
  },
  lg: {
    container: 'text-base',
    shitBox: 'px-2 py-1 text-base font-bold',
    shitText: 'px-0.5 text-base font-semibold',
    simple: 'text-base',
  },
  xl: {
    container: 'text-3xl',
    shitBox: 'px-2.5 py-1 text-3xl font-bold',
    shitText: 'px-0.5 text-3xl font-bold',
    simple: 'text-3xl font-bold',
  },
};

/** An ID in the format from the settings: two boxes, or prefix and padded number. */
class FormattedId extends Component<FormattedIdSignature> {
  @service declare settings: SettingsService;

  get sizes() {
    return sizeClasses[this.args.size ?? 'lg'];
  }

  get format() {
    return this.args.formatOverride ?? this.settings.id_format;
  }

  get split() {
    return this.format === 'shit';
  }

  get padded() {
    const width = this.split
      ? 4
      : (this.args.paddingOverride ?? this.settings.id_padding);
    return String(this.args.id).padStart(width, '0');
  }

  get firstHalf() {
    return this.padded.substring(0, 2);
  }

  get secondHalf() {
    return this.padded.substring(2, 4);
  }

  <template>
    {{#if this.split}}
      <span
        class={{cn
          "inline-flex items-center gap-1.5 border-2 border-border rounded-md pr-1.5 font-mono"
          this.sizes.container
          @class
        }}
        ...attributes
      >
        <span
          class={{cn
            "inline-flex items-center justify-center bg-primary text-white rounded"
            this.sizes.shitBox
          }}
        >{{this.firstHalf}}</span>
        <span
          class={{cn "text-foreground" this.sizes.shitText}}
        >{{this.secondHalf}}</span>
      </span>
    {{else}}
      <span
        class={{cn "font-mono" this.sizes.simple @class}}
        ...attributes
      >{{this.format}}{{this.padded}}</span>
    {{/if}}
  </template>
}

export { FormattedId };
