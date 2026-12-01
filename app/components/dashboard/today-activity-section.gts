/**
 * Today's Activity Widget
 * Shows daily activity summary: checkouts, returns, new customers, reservations
 */
import Component from '@glimmer/component';
import { service } from '@ember/service';
import { addDays } from 'date-fns';
import { dateToLocalString } from '@/lib/utils/formatting';
import type DbService from '@/services/db';
import type SettingsService from '@/services/settings';
import Calendar from '~icons/lucide/calendar';
import CheckCircle from '~icons/lucide/circle-check-big';
import Package from '~icons/lucide/package';
import Users from '~icons/lucide/users';

export class TodayActivitySection extends Component {
  @service declare db: DbService;
  @service declare settings: SettingsService;

  get counts() {
    // rented_on / returned_on / registered_on are date-only: compare the day.
    // `created` is a UTC datetime: compare against the local day's range.
    const localMidnight = new Date();
    localMidnight.setHours(0, 0, 0, 0);
    const tomorrowMidnight = addDays(localMidnight, 1);
    const todayStr = dateToLocalString(localMidnight);
    const isToday = (value: string | undefined) =>
      (value ?? '').slice(0, 10) === todayStr;

    return {
      checkouts: this.db.rentals.filter((r) => isToday(r.rented_on)).length,
      returns: this.db.rentals.filter((r) => isToday(r.returned_on)).length,
      newCustomers: this.db.customers.filter((c) => isToday(c.registered_on))
        .length,
      newReservations: this.db.reservations.filter((r) => {
        const created = new Date(r.created.replace(' ', 'T'));
        return created >= localMidnight && created < tomorrowMidnight;
      }).length,
    };
  }

  get hasNewCustomers() {
    return this.counts.newCustomers > 0;
  }

  <template>
    <div class="grid grid-cols-2 gap-3">
      <div class="bg-blue-50 border border-blue-200 rounded-lg p-4">
        <div class="flex items-center gap-2 mb-2">
          <Package class="h-4 w-4 text-blue-600" />
          <span class="text-xs font-medium text-blue-700">Ausleihen</span>
        </div>
        <div class="text-2xl font-bold text-blue-900">
          {{this.counts.checkouts}}
        </div>
        <div class="text-xs text-blue-600 mt-1">Heute ausgegeben</div>
      </div>

      <div class="bg-green-50 border border-green-200 rounded-lg p-4">
        <div class="flex items-center gap-2 mb-2">
          <CheckCircle class="h-4 w-4 text-green-600" />
          <span class="text-xs font-medium text-green-700">Rückgaben</span>
        </div>
        <div class="text-2xl font-bold text-green-900">
          {{this.counts.returns}}
        </div>
        <div class="text-xs text-green-600 mt-1">Heute zurückgegeben</div>
      </div>

      <div
        class="{{if
            this.hasNewCustomers
            'bg-purple-50 border-purple-200'
            'bg-gray-50 border-gray-200'
          }}
          border rounded-lg p-4"
      >
        <div class="flex items-center gap-2 mb-2">
          <Users
            class="h-4 w-4
              {{if this.hasNewCustomers 'text-purple-600' 'text-gray-600'}}"
          />
          <span
            class="text-xs font-medium
              {{if this.hasNewCustomers 'text-purple-700' 'text-gray-700'}}"
          >
            Neue Nutzer:innen
          </span>
        </div>
        <div
          class="text-2xl font-bold
            {{if this.hasNewCustomers 'text-purple-900' 'text-gray-900'}}"
        >
          {{this.counts.newCustomers}}
        </div>
        <div
          class="text-xs mt-1
            {{if this.hasNewCustomers 'text-purple-600' 'text-gray-600'}}"
        >
          Heute registriert
        </div>
      </div>

      {{#if this.settings.reservations_enabled}}
        <div class="bg-orange-50 border border-orange-200 rounded-lg p-4">
          <div class="flex items-center gap-2 mb-2">
            <Calendar class="h-4 w-4 text-orange-600" />
            <span class="text-xs font-medium text-orange-700">
              Reservierungen
            </span>
          </div>
          <div class="text-2xl font-bold text-orange-900">
            {{this.counts.newReservations}}
          </div>
          <div class="text-xs text-orange-600 mt-1">Heute erstellt</div>
        </div>
      {{/if}}
    </div>
  </template>
}
