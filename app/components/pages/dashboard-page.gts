/**
 * Dashboard home page with stats, notes, active rentals, and reservations
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { service } from '@ember/service';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { LinkTo } from '@ember/routing';
import { and, gt } from 'ember-truth-helpers';
import { ActiveRentalsSection } from '@/components/dashboard/active-rentals-section';
import { CollapsibleSection } from '@/components/dashboard/collapsible-section';
import { DashboardNotes } from '@/components/dashboard/dashboard-notes';
import { DashboardViewMenu } from '@/components/dashboard/dashboard-view-menu';
import { DueThisWeekSection } from '@/components/dashboard/due-this-week-section';
import { OverdueAlertSection } from '@/components/dashboard/overdue-alert-section';
import { StatsChart } from '@/components/dashboard/stats-chart';
import { TodayActivitySection } from '@/components/dashboard/today-activity-section';
import { TodaysReservationsSection } from '@/components/dashboard/todays-reservations-section';
import { CustomerDetailSheet } from '@/components/detail-sheets/customer-detail-sheet';
import { ItemDetailSheet } from '@/components/detail-sheets/item-detail-sheet';
import { RentalDetailSheet } from '@/components/detail-sheets/rental-detail-sheet';
import { ReservationDetailSheet } from '@/components/detail-sheets/reservation-detail-sheet';
import { Button } from '@/components/ui/button';
import { DashboardPreferences } from '@/lib/dashboard/preferences';
import {
  clearStatsCache,
  fetchStats,
  type StatsResponse,
} from '@/lib/api/stats';
import { collections, pb } from '@/lib/pocketbase/client';
import { createRentalTemplate } from '@/lib/utils/rental-template';
import type SettingsService from '@/services/settings';
import { generateReservationPrintContent } from '@/lib/print/reservation-print-content';
import type ToastService from '@/services/toast';
import { endOfDay, startOfDay } from 'date-fns';
import type Owner from '@ember/owner';
import type { RentalExpanded, ReservationExpanded } from '@/types';
import AlertCircle from '~icons/lucide/circle-alert';
import BarChart3 from '~icons/lucide/chart-column';
import Calendar from '~icons/lucide/calendar';
import ClipboardList from '~icons/lucide/clipboard-list';
import Package from '~icons/lucide/package';
import Plus from '~icons/lucide/plus';
import Printer from '~icons/lucide/printer';
import RefreshCw from '~icons/lucide/refresh-cw';
import StickyNote from '~icons/lucide/sticky-note';
import Users from '~icons/lucide/users';

type SheetName = 'rental' | 'reservation' | 'customer' | 'item';

export default class DashboardPage extends Component {
  @service declare settings: SettingsService;
  @service declare toast: ToastService;

  preferences = new DashboardPreferences();

  @tracked openSheet: SheetName | null = null;
  @tracked selectedRental: RentalExpanded | null = null;
  @tracked sourceReservationId: string | undefined;
  @tracked selectedReservation: ReservationExpanded | null = null;

  @tracked stats: StatsResponse | null = null;
  @tracked loading = true;
  @tracked reservations: ReservationExpanded[] = [];

  addNoteHandler: (() => void) | null = null;

  constructor(owner: Owner, args: object) {
    super(owner, args);
    void this.loadStats();
    if (this.settings.reservations_enabled) void this.loadReservations();
  }

  private get gone() {
    return isDestroying(this) || isDestroyed(this);
  }

  loadStats = async () => {
    try {
      this.loading = true;
      const statsData = await fetchStats();
      if (this.gone) return;
      this.stats = statsData;
    } catch (error) {
      if (this.gone) return;
      console.error('Failed to load dashboard stats:', error);
      this.toast.error('Fehler beim Laden der Statistiken');
    } finally {
      if (!this.gone) this.loading = false;
    }
  };

  loadReservations = async () => {
    try {
      const today = new Date();
      const start: Date = startOfDay(today);
      const end: Date = endOfDay(today);
      const result = await collections
        .reservations()
        .getFullList<ReservationExpanded>({
          expand: 'items',
          filter: pb.filter(
            'done = false && pickup >= {:start} && pickup <= {:end}',
            { start, end },
          ),
          sort: 'pickup',
        });
      if (this.gone) return;
      this.reservations = result;
    } catch (error) {
      console.error('Failed to load reservations:', error);
    }
  };

  handleReservationCompleted = () => {
    void this.loadStats();
    void this.loadReservations();
  };

  isOpen = (sheet: SheetName) => this.openSheet === sheet;

  setSheetOpen = (sheet: SheetName, open: boolean) => {
    if (open) {
      this.openSheet = sheet;
    } else if (this.openSheet === sheet) {
      this.openSheet = null;
    }
  };

  openRental = (rental: RentalExpanded | null, reservationId?: string) => {
    this.selectedRental = rental;
    this.sourceReservationId = reservationId;
    this.openSheet = 'rental';
  };

  newRental = () => this.openRental(null);
  viewRental = (rental: RentalExpanded) => this.openRental(rental);

  printReservations = () => {
    const htmlContent = generateReservationPrintContent(this.reservations);
    const printWindow = window.open('', '', 'width=800,height=600');
    if (printWindow) {
      printWindow.document.write(htmlContent);
      printWindow.document.close();
      printWindow.print();
    }
  };

  completeReservation = async (reservation: ReservationExpanded) => {
    const template = await createRentalTemplate({
      customerIid: reservation.customer_iid || undefined,
      itemIids: reservation.expand?.items?.map((item) => item.iid),
      reservationId: reservation.id,
      pickup: reservation.pickup || undefined,
    });
    if (this.gone) return;
    if (template) {
      this.openRental(template, reservation.id);
    } else {
      this.openRental(null);
      this.toast.warning('Daten konnten nicht vorausgefüllt werden');
    }
  };

  openReservation = (reservation: ReservationExpanded | null) => {
    this.selectedReservation = reservation;
    this.openSheet = 'reservation';
  };

  newReservation = () => this.openReservation(null);

  newCustomer = () => {
    this.openSheet = 'customer';
  };

  newItem = () => {
    this.openSheet = 'item';
  };

  setAddNoteHandler = (callback: () => void) => {
    this.addNoteHandler = callback;
  };

  addNote = () => this.addNoteHandler?.();

  handleRefreshStats = () => {
    clearStatsCache();
    void this.loadStats();
    this.toast.success('Statistiken werden aktualisiert...');
  };

  <template>
    {{#let
      this.preferences.componentVisibility this.preferences.componentCollapsed
      as |visible collapsed|
    }}
      <div class="container mx-auto p-6 space-y-8">
        <div class="flex items-center justify-between">
          <h1 class="text-3xl font-bold">Dashboard</h1>
          <DashboardViewMenu
            @visibility={{visible}}
            @onToggleVisibility={{this.preferences.toggleVisibility}}
          />
        </div>

        <div class="flex flex-wrap gap-3">
          <Button
            @size="lg"
            @class="shadow-md hover:shadow-lg transition-shadow"
            {{on "click" this.newRental}}
          >
            <Plus class="mr-2 h-4 w-4" />
            Neue Ausleihe
          </Button>
          {{#if this.settings.reservations_enabled}}
            <Button
              @variant="outline"
              @size="lg"
              @class="shadow-sm hover:shadow-md transition-shadow"
              {{on "click" this.newReservation}}
            >
              <Calendar class="mr-2 h-4 w-4" />
              Neue Reservierung
            </Button>
          {{/if}}
          <Button
            @variant="outline"
            @size="lg"
            @class="shadow-sm hover:shadow-md transition-shadow"
            {{on "click" this.newCustomer}}
          >
            <Users class="mr-2 h-4 w-4" />
            Neue:r Nutzer:in
          </Button>
          <Button
            @variant="outline"
            @size="lg"
            @class="shadow-sm hover:shadow-md transition-shadow"
            {{on "click" this.newItem}}
          >
            <Package class="mr-2 h-4 w-4" />
            Neuer Gegenstand
          </Button>

          <div class="w-px bg-border self-stretch mx-1"></div>

          <Button
            @variant="outline"
            @size="lg"
            @asChild={{true}}
            @class="flex-2 shadow-sm transition-shadow border-red-200 hover:border-red-300 hover:bg-red-500"
            as |b|
          >
            <LinkTo @route="overdue" class={{b.classes}}>
              <AlertCircle class="mr-2 h-4 w-4 hover:text-white text-red-500" />
              Überfälliges
            </LinkTo>
          </Button>
          <Button
            @variant="outline"
            @size="lg"
            @asChild={{true}}
            @class="flex-2 shadow-sm transition-shadow border-red-200 hover:border-red-300 hover:bg-red-500"
            as |b|
          >
            <LinkTo @route="items-analytics" class={{b.classes}}>
              <BarChart3 class="mr-2 h-4 w-4 hover:text-white text-red-500" />
              Inventaranalyse
            </LinkTo>
          </Button>
        </div>

        <div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
          {{#if visible.overdue-alert}}
            <CollapsibleSection
              @title="Überfällige Ausleihen"
              @isCollapsed={{collapsed.overdue-alert}}
              @onToggleCollapse={{fn
                this.preferences.toggleCollapse
                "overdue-alert"
              }}
              @class="border-red-200"
            >
              <:titleIcon>
                <AlertCircle class="h-5 w-5 text-red-600" />
              </:titleIcon>
              <:default>
                <OverdueAlertSection />
              </:default>
            </CollapsibleSection>
          {{/if}}

          {{#if visible.due-this-week}}
            <CollapsibleSection
              @title="Fällig diese Woche"
              @isCollapsed={{collapsed.due-this-week}}
              @onToggleCollapse={{fn
                this.preferences.toggleCollapse
                "due-this-week"
              }}
            >
              <:titleIcon>
                <Calendar class="h-5 w-5 text-blue-600" />
              </:titleIcon>
              <:default>
                <DueThisWeekSection @onOpenRental={{this.viewRental}} />
              </:default>
            </CollapsibleSection>
          {{/if}}

          {{#if visible.today-activity}}
            <CollapsibleSection
              @title="Heutige Aktivität"
              @isCollapsed={{collapsed.today-activity}}
              @onToggleCollapse={{fn
                this.preferences.toggleCollapse
                "today-activity"
              }}
            >
              <:titleIcon>
                <BarChart3 class="h-5 w-5" />
              </:titleIcon>
              <:default>
                <TodayActivitySection />
              </:default>
            </CollapsibleSection>
          {{/if}}
        </div>

        <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <div class="space-y-6">
            {{#if
              (and
                this.settings.reservations_enabled visible.todays-reservations
              )
            }}
              <CollapsibleSection
                @title="Heutige Reservierungen"
                @isCollapsed={{collapsed.todays-reservations}}
                @onToggleCollapse={{fn
                  this.preferences.toggleCollapse
                  "todays-reservations"
                }}
              >
                <:titleIcon>
                  <Calendar class="h-5 w-5" />
                </:titleIcon>
                <:headerActions>
                  {{#if (gt this.reservations.length 0)}}
                    <Button
                      @size="sm"
                      @variant="outline"
                      {{on "click" this.printReservations}}
                    >
                      <Printer class="h-4 w-4 mr-2" />
                      Drucken
                    </Button>
                  {{/if}}
                </:headerActions>
                <:default>
                  <TodaysReservationsSection
                    @onCompleteReservation={{this.completeReservation}}
                    @onOpenReservation={{this.openReservation}}
                    @onReservationCompleted={{this.handleReservationCompleted}}
                  />
                </:default>
              </CollapsibleSection>
            {{/if}}

            {{#if visible.active-rentals}}
              <CollapsibleSection
                @title="Aktive Ausleihen"
                @isCollapsed={{collapsed.active-rentals}}
                @onToggleCollapse={{fn
                  this.preferences.toggleCollapse
                  "active-rentals"
                }}
              >
                <:titleIcon>
                  <ClipboardList class="h-5 w-5" />
                </:titleIcon>
                <:default>
                  <ActiveRentalsSection @onOpenRental={{this.viewRental}} />
                </:default>
              </CollapsibleSection>
            {{/if}}
          </div>

          <div class="space-y-6">
            {{#if visible.dashboard-notes}}
              <CollapsibleSection
                @title="Notizen"
                @isCollapsed={{collapsed.dashboard-notes}}
                @onToggleCollapse={{fn
                  this.preferences.toggleCollapse
                  "dashboard-notes"
                }}
              >
                <:titleIcon>
                  <StickyNote class="h-5 w-5" />
                </:titleIcon>
                <:headerActions>
                  <Button @size="sm" {{on "click" this.addNote}}>
                    <Plus class="mr-1 h-4 w-4" />
                    Neu
                  </Button>
                </:headerActions>
                <:default>
                  <DashboardNotes
                    @onRequestAddNote={{this.setAddNoteHandler}}
                  />
                </:default>
              </CollapsibleSection>
            {{/if}}

            {{#if visible.stats-chart}}
              <CollapsibleSection
                @title="Statistiken"
                @isCollapsed={{collapsed.stats-chart}}
                @onToggleCollapse={{fn
                  this.preferences.toggleCollapse
                  "stats-chart"
                }}
              >
                <:titleIcon>
                  <BarChart3 class="h-5 w-5" />
                </:titleIcon>
                <:headerActions>
                  <Button
                    @variant="ghost"
                    @size="icon"
                    @class="h-8 w-8"
                    title="Statistiken aktualisieren"
                    {{on "click" this.handleRefreshStats}}
                  >
                    <RefreshCw class="h-4 w-4" />
                  </Button>
                </:headerActions>
                <:default>
                  <StatsChart @stats={{this.stats}} @loading={{this.loading}} />
                </:default>
              </CollapsibleSection>
            {{/if}}
          </div>
        </div>
      </div>
    {{/let}}

    <RentalDetailSheet
      @rental={{this.selectedRental}}
      @open={{this.isOpen "rental"}}
      @onOpenChange={{fn this.setSheetOpen "rental"}}
      @sourceReservationId={{this.sourceReservationId}}
    />
    <ReservationDetailSheet
      @reservation={{this.selectedReservation}}
      @open={{this.isOpen "reservation"}}
      @onOpenChange={{fn this.setSheetOpen "reservation"}}
      @onConvertToRental={{this.completeReservation}}
    />
    <CustomerDetailSheet
      @customer={{null}}
      @open={{this.isOpen "customer"}}
      @onOpenChange={{fn this.setSheetOpen "customer"}}
    />
    <ItemDetailSheet
      @item={{null}}
      @open={{this.isOpen "item"}}
      @onOpenChange={{fn this.setSheetOpen "item"}}
    />
  </template>
}
