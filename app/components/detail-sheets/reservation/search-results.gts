import { on } from '@ember/modifier';
import Component from '@glimmer/component';
import { modifier } from 'ember-modifier';
import { consume } from 'ember-provide-consume-context';
import { cn } from '@/lib/utils';

// Stand-ins for CommandGroup and CommandItem of components/ui/command.gts:
// those throw when one item is removed while the list stays mounted, which
// happens on every narrowing of a search result.

interface CommandContext {
  selectedValue: string | null;
  setSelectedValue: (value: string | null) => void;
}

interface SearchResultGroupSignature {
  Element: HTMLDivElement;
  Args: {
    /** Value of the first selectable result. */
    first: string | undefined;
    search: string;
  };
  Blocks: { default: [] };
}

class SearchResultGroup extends Component<SearchResultGroupSignature> {
  @consume('command-context') declare context: CommandContext;

  // Command clears its selection in the frame after each input, and requests
  // that frame after this modifier ran, so the selection is set a frame later.
  selectFirst = modifier(
    (_element: HTMLElement, [first, search]: [string | undefined, string]) => {
      // reading the term makes each keystroke re-run this
      void search;
      let frame = requestAnimationFrame(() => {
        frame = requestAnimationFrame(() =>
          this.context.setSelectedValue(first ?? null),
        );
      });
      return () => cancelAnimationFrame(frame);
    },
  );

  <template>
    <div
      class="text-foreground overflow-hidden p-1"
      data-slot="command-group"
      {{this.selectFirst @first @search}}
      ...attributes
    >
      {{yield}}
    </div>
  </template>
}

interface SearchResultItemSignature {
  Element: HTMLDivElement;
  Args: {
    value: string;
    disabled?: boolean;
    onSelect?: () => void;
    class?: string;
  };
  Blocks: { default: [] };
}

class SearchResultItem extends Component<SearchResultItemSignature> {
  @consume('command-context') declare context: CommandContext;

  get isSelected() {
    return this.context.selectedValue === this.args.value;
  }

  handleClick = () => {
    if (!this.args.disabled) this.args.onSelect?.();
  };

  handleMouseEnter = () => {
    if (!this.args.disabled) this.context.setSelectedValue(this.args.value);
  };

  <template>
    {{! template-lint-disable require-mandatory-role-attributes }}
    <div
      aria-selected={{if this.isSelected "true" "false"}}
      class={{cn
        "data-[selected=true]:bg-accent data-[selected=true]:text-accent-foreground [&_svg:not([class*='text-'])]:text-muted-foreground relative flex cursor-default items-center gap-2 rounded-sm px-2 py-1.5 text-sm outline-hidden select-none data-[disabled=true]:pointer-events-none data-[disabled=true]:opacity-50 [&_svg]:pointer-events-none [&_svg]:shrink-0 [&_svg:not([class*='size-'])]:size-4"
        @class
      }}
      data-disabled={{if @disabled "true" "false"}}
      data-selected={{if this.isSelected "true" "false"}}
      data-slot="command-item"
      data-value={{@value}}
      role="option"
      {{on "click" this.handleClick}}
      {{on "mouseenter" this.handleMouseEnter passive=true}}
      ...attributes
    >
      {{yield}}
    </div>
  </template>
}

export { SearchResultGroup, SearchResultItem };
