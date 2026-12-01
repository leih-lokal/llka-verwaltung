/**
 * Empty state component for tables
 */

import Component from '@glimmer/component';
import { eq } from 'ember-truth-helpers';
import BookOpen from '~icons/lucide/book-open';
import Calendar from '~icons/lucide/calendar';
import Package from '~icons/lucide/package';
import Users from '~icons/lucide/users';

type Entity = 'customers' | 'items' | 'rentals' | 'reservations';

export interface EmptyStateSignature {
  Args: {
    /** Type of entity for contextual messaging */
    entity: Entity;
    /** Whether a search/filter is active */
    hasSearch?: boolean;
  };
}

const ENTITY_CONFIG: Record<
  Entity,
  {
    singular: string;
    plural: string;
    noResults: string;
    noSearchResults: string;
  }
> = {
  customers: {
    singular: 'Kund:in',
    plural: 'Kund:innen',
    noResults: 'Keine Kund:innen gefunden',
    noSearchResults: 'Keine Ergebnisse gefunden',
  },
  items: {
    singular: 'Gegenstand',
    plural: 'Gegenstände',
    noResults: 'Keine Gegenstände gefunden',
    noSearchResults: 'Keine Ergebnisse gefunden',
  },
  rentals: {
    singular: 'Ausleihe',
    plural: 'Ausleihen',
    noResults: 'Keine Ausleihen gefunden',
    noSearchResults: 'Keine Ergebnisse gefunden',
  },
  reservations: {
    singular: 'Reservierung',
    plural: 'Reservierungen',
    noResults: 'Keine Reservierungen gefunden',
    noSearchResults: 'Keine Ergebnisse gefunden',
  },
};

export class EmptyState extends Component<EmptyStateSignature> {
  get config() {
    return ENTITY_CONFIG[this.args.entity];
  }

  get prompt() {
    const { singular } = this.config;
    const feminine = singular === 'Ausleihe' || singular === 'Reservierung';
    return `Erstelle ${feminine ? 'eine' : 'einen'} neue${feminine ? '' : 'n'} ${singular}, um loszulegen.`;
  }

  <template>
    {{#if @hasSearch}}
      <div class="text-center py-8">
        <p class="text-muted-foreground">{{this.config.noSearchResults}}</p>
      </div>
    {{else}}
      <div class="flex flex-col items-center justify-center py-16 px-4">
        <div
          class="w-16 h-16 rounded-full bg-muted flex items-center justify-center mb-4"
        >
          {{#if (eq @entity "customers")}}
            <Users class="h-8 w-8 text-muted-foreground" />
          {{else if (eq @entity "items")}}
            <Package class="h-8 w-8 text-muted-foreground" />
          {{else if (eq @entity "rentals")}}
            <BookOpen class="h-8 w-8 text-muted-foreground" />
          {{else}}
            <Calendar class="h-8 w-8 text-muted-foreground" />
          {{/if}}
        </div>
        <h3 class="text-lg font-semibold mb-2">Noch keine
          {{this.config.plural}}</h3>
        <p class="text-muted-foreground text-center max-w-md">
          {{this.prompt}}
        </p>
      </div>
    {{/if}}
  </template>
}
