/**
 * System Check Mode page
 * Allows workers to systematically verify active rentals against physical records
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { type Registry as Services, service } from '@ember/service';
import { htmlSafe } from '@ember/template';
import { t } from 'ember-intl';
import { eq, gt } from 'ember-truth-helpers';
import { RentalDetailSheet } from '@/components/detail-sheets/rental-detail-sheet';
import {
  RentalQueueItem,
  type QueueItemStatus,
} from '@/components/system-check/rental-queue-item';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import config from 'llka-verwaltung/config/environment';
import { getRentalStatusLabel } from '@/lib/constants/statuses';
import { collections } from '@/lib/pocketbase/client';
import { calculateRentalStatus, formatDate } from '@/lib/utils/formatting';
import type { RentalExpanded } from '@/types';
import CheckIcon from '~icons/lucide/check';
import XIcon from '~icons/lucide/x';

type SystemCheckState = 'idle' | 'running' | 'completed';

const ROWS_BACKGROUND = htmlSafe(
  'background-image: repeating-linear-gradient(0deg, transparent, transparent 2px, rgba(251, 146, 60, 0.03) 2px, rgba(251, 146, 60, 0.03) 4px)',
);
const COLUMNS_BACKGROUND = htmlSafe(
  'background-image: repeating-linear-gradient(90deg, transparent, transparent 2px, rgba(255, 255, 255, 0.03) 2px, rgba(255, 255, 255, 0.03) 4px)',
);
const LOGO_URL = `${config.rootURL}SCM.svg`;

const padded = (iid: number) => String(iid).padStart(4, '0');
const rentalStatusLabel = (rental: RentalExpanded) =>
  getRentalStatusLabel(calculateRentalStatus(rental));

export class SystemCheckPage extends Component {
  @service declare intl: Services['intl'];
  @service declare router: RouterService;

  @tracked state: SystemCheckState = 'idle';
  @tracked activeRentals: RentalExpanded[] = [];
  @tracked currentIndex = 0;
  @tracked processedRentalIds = new Set<string>();
  @tracked isLoading = true;
  @tracked error: string | null = null;
  @tracked isSheetOpen = false;
  @tracked selectedRental: RentalExpanded | null = null;

  constructor(owner: Owner, args: object) {
    super(owner, args);
    void this.fetchActiveRentals();
  }

  private get isGone() {
    return isDestroying(this) || isDestroyed(this);
  }

  fetchActiveRentals = async () => {
    this.isLoading = true;
    try {
      const result = await collections
        .rentals()
        .getList<RentalExpanded>(1, 500, {
          filter: 'returned_on=""',
          sort: '-customer.iid',
          expand: 'customer,items',
        });
      if (this.isGone) return;
      this.activeRentals = result.items;
      this.error = null;
    } catch (err) {
      console.error('Error fetching active rentals:', err);
      if (this.isGone) return;
      this.error =
        err instanceof Error
          ? err.message
          : this.intl.t('system-check.load-error');
    } finally {
      if (!this.isGone) this.isLoading = false;
    }
  };

  handleStart = () => {
    if (this.activeRentals.length === 0) return;
    this.state = 'running';
    this.currentIndex = 0;
    this.processedRentalIds = new Set();
  };

  private findNextUnprocessedIndex(
    rentals: RentalExpanded[],
    startFrom: number,
    processedIds: Set<string>,
  ): number | null {
    for (let i = startFrom; i < rentals.length; i++) {
      if (!processedIds.has(rentals[i].id)) return i;
    }
    return null;
  }

  queueItemStatus = (index: number): QueueItemStatus => {
    const id = this.activeRentals[index]?.id;
    if (id && this.processedRentalIds.has(id)) return 'processed';
    if (index === this.currentIndex) return 'current';
    return 'pending';
  };

  handleAccept = () => {
    const currentRental = this.activeRentals[this.currentIndex];
    if (!currentRental) return;
    const processed = new Set(this.processedRentalIds);
    processed.add(currentRental.id);
    this.processedRentalIds = processed;

    const nextIndex = this.findNextUnprocessedIndex(
      this.activeRentals,
      this.currentIndex + 1,
      processed,
    );
    if (nextIndex !== null) {
      this.currentIndex = nextIndex;
    } else {
      this.state = 'completed';
    }
  };

  handleReject = () => {
    this.selectedRental = this.activeRentals[this.currentIndex] ?? null;
    this.isSheetOpen = true;
  };

  handleSheetClose = (open: boolean) => {
    this.isSheetOpen = open;
    if (!open) this.selectedRental = null;
  };

  handleRentalSave = async () => {
    const currentRental = this.activeRentals[this.currentIndex];
    if (!currentRental) return;
    const processed = new Set(this.processedRentalIds);
    processed.add(currentRental.id);

    await this.fetchActiveRentals();
    if (this.isGone) return;

    this.processedRentalIds = processed;
    // a saved rental can drop out of the list (returned), so search from the start
    const nextIndex = this.findNextUnprocessedIndex(
      this.activeRentals,
      0,
      processed,
    );
    if (nextIndex !== null) {
      this.currentIndex = nextIndex;
    } else {
      this.state = 'completed';
    }
  };

  handleReturnToDashboard = () => {
    void this.router.transitionTo('dashboard');
  };

  handleRestart = () => {
    this.state = 'idle';
    this.currentIndex = 0;
    this.processedRentalIds = new Set();
    void this.fetchActiveRentals();
  };

  get currentRental() {
    return this.state === 'running'
      ? (this.activeRentals[this.currentIndex] ?? null)
      : null;
  }

  get progress() {
    return this.state === 'running' && this.activeRentals.length > 0
      ? `${this.currentIndex + 1} / ${this.activeRentals.length}`
      : '';
  }

  <template>
    <div
      class="h-full flex flex-col relative overflow-hidden bg-black crt-allow-shadow"
    >
      <div class="h-full flex flex-col crt-screen crt-scanlines">
        <div class="absolute inset-0 opacity-20">
          <div class="absolute inset-0" style={{ROWS_BACKGROUND}}></div>
          <div class="absolute inset-0" style={{COLUMNS_BACKGROUND}}></div>
        </div>

        <div
          class="absolute top-4 left-4 w-16 h-16 border-l-2 border-t-2 border-amber-500 opacity-60 animate-pulse"
        ></div>
        <div
          class="absolute top-4 right-4 w-16 h-16 border-r-2 border-t-2 border-amber-500 opacity-60 animate-pulse"
        ></div>
        <div
          class="absolute bottom-4 left-4 w-16 h-16 border-l-2 border-b-2 border-amber-500 opacity-60 animate-pulse"
        ></div>
        <div
          class="absolute bottom-4 right-4 w-16 h-16 border-r-2 border-b-2 border-amber-500 opacity-60 animate-pulse"
        ></div>

        <div class="flex-1 overflow-auto p-8 relative z-10">
          {{#if this.isLoading}}
            <div class="flex items-center justify-center h-full">
              <div class="relative">
                <div
                  class="h-20 w-20 animate-spin border-4 border-amber-500 border-t-transparent rounded-full"
                ></div>
                <div
                  class="absolute inset-0 h-20 w-20 animate-ping border-4 border-amber-500 border-t-transparent rounded-full opacity-20"
                ></div>
              </div>
            </div>
          {{else if this.error}}
            <div class="flex items-center justify-center h-full">
              <div
                class="max-w-md text-center space-y-6 p-8 border-2 border-amber-500 bg-black rounded-lg shadow-[0_0_30px_rgba(251,146,60,0.5)]"
              >
                <p
                  class="text-amber-500 font-mono text-lg uppercase tracking-wider"
                >{{t "system-check.error.title"}}</p>
                <p class="text-white font-medium">{{this.error}}</p>
                <p class="text-sm text-white/60">
                  {{t "system-check.error.connection-hint"}}
                </p>
                <Button
                  @class="mt-4 bg-black hover:bg-amber-950 border-2 border-amber-500 text-amber-500 shadow-[0_0_20px_rgba(251,146,60,0.5)]"
                  {{on "click" this.fetchActiveRentals}}
                >
                  {{t "system-check.error.retry"}}
                </Button>
              </div>
            </div>
          {{else if (eq this.state "idle")}}
            <div
              class="h-full flex flex-col items-center justify-center p-8 font-mono text-amber-500"
            >
              <div class="mb-12 w-full max-w-3xl">
                <img
                  src={{LOGO_URL}}
                  alt={{t "system-check.idle.logo-alt"}}
                  width="768"
                  height="200"
                  class="w-full opacity-90"
                />
              </div>

              <div class="mb-12 text-center">
                <div class="text-sm text-amber-700 mb-2 tracking-widest">
                  {{t "system-check.idle.active-rentals"}}
                </div>
                <div class="text-8xl font-bold tabular-nums crt-text-glow">
                  {{this.activeRentals.length}}
                </div>
              </div>

              {{#if this.activeRentals.length}}
                <Button
                  @class="border-2 border-amber-500 bg-black hover:bg-amber-950 text-amber-500 px-12 py-6 font-mono text-xl tracking-wider transition-all hover:scale-105"
                  {{on "click" this.handleStart}}
                >
                  {{t "system-check.idle.start"}}
                </Button>
              {{else}}
                <Button
                  @class="border-2 border-amber-700 bg-black hover:bg-amber-950/50 text-amber-700 px-12 py-6 font-mono text-lg tracking-wider transition-all hover:scale-105"
                  {{on "click" this.handleReturnToDashboard}}
                >
                  {{t "system-check.idle.return"}}
                </Button>
              {{/if}}
            </div>
          {{else if this.currentRental}}
            {{#let this.currentRental as |rental|}}
              <div
                class="flex flex-col lg:flex-row gap-6 h-full max-w-7xl mx-auto px-8"
              >
                <div class="w-full lg:w-2/5 flex flex-col min-h-0">
                  <div class="mb-4">
                    <h2
                      class="text-xs font-mono uppercase tracking-[0.3em] text-white/60 mb-2"
                    >
                      {{t "system-check.running.queue"}}
                    </h2>
                    <p
                      class="text-3xl font-black tabular-nums text-amber-500 crt-text-glow"
                    >
                      {{this.progress}}
                    </p>
                  </div>
                  <div
                    class="flex-1 overflow-y-auto space-y-2 crt-scrollbar pr-2"
                  >
                    {{#each this.activeRentals key="id" as |queued index|}}
                      <RentalQueueItem
                        @rental={{queued}}
                        @status={{this.queueItemStatus index}}
                      />
                    {{/each}}
                  </div>
                </div>

                <div class="w-full lg:w-3/5 flex flex-col min-h-0 space-y-6">
                  <div
                    class="relative border-2 border-amber-500 rounded-lg p-8 bg-black shadow-[0_0_50px_rgba(251,146,60,0.3)] flex-1 overflow-y-auto crt-scrollbar crt-border-glow"
                  >
                    <div
                      class="absolute top-0 left-0 w-6 h-6 border-l-2 border-t-2 border-white"
                    ></div>
                    <div
                      class="absolute top-0 right-0 w-6 h-6 border-r-2 border-t-2 border-white"
                    ></div>
                    <div
                      class="absolute bottom-0 left-0 w-6 h-6 border-l-2 border-b-2 border-white"
                    ></div>
                    <div
                      class="absolute bottom-0 right-0 w-6 h-6 border-r-2 border-b-2 border-white"
                    ></div>

                    <div class="space-y-6">
                      <div>
                        <h3
                          class="text-xs font-mono uppercase tracking-[0.2em] text-white/60 mb-3"
                        >
                          {{t "system-check.running.customer"}}
                        </h3>
                        {{#if rental.expand.customer}}
                          <div class="text-2xl font-bold text-white">
                            <span
                              class="font-mono text-amber-500 mr-3 text-3xl crt-text-glow"
                            >
                              #{{padded rental.expand.customer.iid}}
                            </span>
                            {{rental.expand.customer.firstname}}
                            {{rental.expand.customer.lastname}}
                          </div>
                        {{else}}
                          <p class="text-xl text-amber-400">
                            {{t "system-check.customer-not-found"}}
                          </p>
                        {{/if}}
                      </div>

                      <div
                        class="h-px bg-gradient-to-r from-transparent via-amber-500/50 to-transparent"
                      ></div>

                      <div>
                        <h3
                          class="text-xs font-mono uppercase tracking-[0.2em] text-white/60 mb-3"
                        >
                          {{t "system-check.running.items"}}
                        </h3>
                        <div class="space-y-3">
                          {{#each rental.expand.items key="id" as |item|}}
                            <div
                              class="flex items-center gap-3 text-lg border-l-2 border-amber-500 pl-4 py-2 bg-amber-950/20"
                            >
                              <span
                                class="font-mono text-amber-400 font-bold text-xl crt-text-glow"
                              >
                                #{{padded item.iid}}
                              </span>
                              <span
                                class="font-semibold text-white"
                              >{{item.name}}</span>
                              {{#if item.brand}}
                                <span class="text-white/60 text-sm font-mono">
                                  [{{item.brand}}]
                                </span>
                              {{/if}}
                            </div>
                          {{else}}
                            <p class="text-white/50">
                              {{t "system-check.running.no-items"}}
                            </p>
                          {{/each}}
                        </div>
                      </div>

                      <div
                        class="h-px bg-gradient-to-r from-transparent via-amber-500/50 to-transparent"
                      ></div>

                      <div class="grid grid-cols-2 gap-6">
                        <div>
                          <h3
                            class="text-xs font-mono uppercase tracking-[0.2em] text-white/60 mb-2"
                          >
                            {{t "system-check.running.rented-on"}}
                          </h3>
                          <p class="text-lg font-semibold text-white font-mono">
                            {{formatDate rental.rented_on}}
                          </p>
                        </div>
                        <div>
                          <h3
                            class="text-xs font-mono uppercase tracking-[0.2em] text-white/60 mb-2"
                          >
                            {{t "system-check.running.expected-on"}}
                          </h3>
                          <p class="text-lg font-semibold text-white font-mono">
                            {{formatDate rental.expected_on}}
                          </p>
                        </div>
                      </div>

                      <div class="flex items-center gap-6">
                        <div>
                          <h3
                            class="text-xs font-mono uppercase tracking-[0.2em] text-white/60 mb-2"
                          >
                            {{t "system-check.running.status"}}
                          </h3>
                          <Badge
                            @class="text-sm px-3 py-1 bg-amber-500/20 text-white border-amber-500"
                          >
                            {{rentalStatusLabel rental}}
                          </Badge>
                        </div>

                        {{#if (gt rental.deposit 0)}}
                          <div>
                            <h3
                              class="text-xs font-mono uppercase tracking-[0.2em] text-white/60 mb-2"
                            >
                              {{t "system-check.running.deposit"}}
                            </h3>
                            <p
                              class="text-lg font-bold text-green-400 font-mono"
                            >
                              {{rental.deposit}}
                              €
                            </p>
                          </div>
                        {{/if}}
                      </div>

                      {{#if rental.remark}}
                        <div
                          class="h-px bg-gradient-to-r from-transparent via-amber-500/50 to-transparent"
                        ></div>
                        <div>
                          <h3
                            class="text-xs font-mono uppercase tracking-[0.2em] text-white/60 mb-2"
                          >
                            {{t "system-check.running.remark"}}
                          </h3>
                          <p
                            class="text-base text-white border-l-2 border-yellow-500 pl-4 py-2 bg-yellow-950/10 font-mono"
                          >{{rental.remark}}</p>
                        </div>
                      {{/if}}
                    </div>
                  </div>

                  <div
                    class="flex flex-col sm:flex-row justify-center gap-4 sm:gap-8"
                  >
                    <div class="relative group">
                      <div
                        class="absolute -inset-1 bg-amber-500 rounded-lg blur-md opacity-75 group-hover:opacity-100 transition duration-300"
                      ></div>
                      <Button
                        @size="lg"
                        @class="relative w-full sm:w-auto text-2xl px-12 py-8 h-auto sm:min-w-[220px] bg-black border-2 border-amber-500 text-amber-500 hover:bg-amber-950 font-black uppercase tracking-wider shadow-[0_0_30px_rgba(251,146,60,0.5)] transition-all hover:scale-105"
                        {{on "click" this.handleReject}}
                      >
                        <XIcon class="size-8 mr-3" />
                        {{t "system-check.running.reject"}}
                      </Button>
                    </div>
                    <div class="relative group">
                      <div
                        class="absolute -inset-1 bg-white rounded-lg blur-md opacity-75 group-hover:opacity-100 transition duration-300"
                      ></div>
                      <Button
                        @size="lg"
                        @class="relative w-full sm:w-auto text-2xl px-12 py-8 h-auto sm:min-w-[220px] bg-black border-2 border-white text-white hover:bg-white/10 font-black uppercase tracking-wider shadow-[0_0_30px_rgba(255,255,255,0.5)] transition-all hover:scale-105"
                        {{on "click" this.handleAccept}}
                      >
                        <CheckIcon class="size-8 mr-3" />
                        {{t "system-check.running.accept"}}
                      </Button>
                    </div>
                  </div>
                </div>
              </div>
            {{/let}}
          {{else if (eq this.state "completed")}}
            <div class="flex items-center justify-center min-h-full">
              <div class="max-w-4xl text-center space-y-12">
                <div class="relative">
                  <div
                    class="absolute inset-0 bg-green-500 blur-[100px] opacity-30 animate-pulse"
                  ></div>
                  <div class="relative">
                    <h2
                      class="text-5xl sm:text-6xl md:text-8xl font-black uppercase tracking-wider text-white animate-pulse crt-text-glow"
                    >
                      {{t "system-check.completed.title-1"}}
                    </h2>
                    <h2
                      class="text-5xl sm:text-6xl md:text-8xl font-black uppercase tracking-wider text-white crt-text-glow"
                    >
                      {{t "system-check.completed.title-2"}}
                    </h2>
                    <div
                      class="absolute inset-0 text-6xl md:text-8xl font-black uppercase tracking-wider text-green-500 opacity-20 blur-md"
                    >
                      {{t "system-check.completed.title-1"}}<br />{{t
                        "system-check.completed.title-2"
                      }}
                    </div>
                  </div>
                </div>

                <div class="relative inline-block">
                  <div
                    class="absolute inset-0 bg-green-500 blur-2xl opacity-20 animate-pulse"
                  ></div>
                  <div
                    class="relative space-y-4 p-8 border-2 border-green-500 bg-black rounded-lg"
                  >
                    <div class="flex items-center justify-center gap-3">
                      <span
                        class="w-3 h-3 bg-green-500 rounded-full animate-pulse shadow-[0_0_15px_rgba(34,197,94,1)]"
                      ></span>
                      <p
                        class="text-sm font-mono uppercase tracking-[0.3em] text-white"
                      >
                        {{t "system-check.completed.verified"}}
                      </p>
                      <span
                        class="w-3 h-3 bg-green-500 rounded-full animate-pulse shadow-[0_0_15px_rgba(34,197,94,1)]"
                      ></span>
                    </div>
                    <p class="text-5xl font-black tabular-nums text-white">
                      {{this.processedRentalIds.size}}
                    </p>
                    <p class="text-base font-mono text-white/80">
                      {{t "system-check.completed.checked"}}
                    </p>
                    <div
                      class="h-1 w-full bg-gradient-to-r from-transparent via-green-500 to-transparent"
                    ></div>
                  </div>
                </div>

                <div class="space-y-4">
                  <p
                    class="text-lg text-white/70 font-mono uppercase tracking-wider"
                  >
                    {{t "system-check.completed.success"}}
                  </p>
                  <p class="text-sm text-white/50 font-mono">
                    {{t "system-check.completed.synced"}}
                  </p>
                </div>

                <div class="flex justify-center gap-6 mt-8">
                  <Button
                    @size="lg"
                    @class="text-lg px-8 py-6 bg-black hover:bg-amber-950 border-2 border-amber-500 text-amber-500 shadow-[0_0_25px_rgba(251,146,60,0.4)] font-mono uppercase tracking-wider transition-all hover:scale-105"
                    {{on "click" this.handleRestart}}
                  >
                    {{t "system-check.completed.restart"}}
                  </Button>
                  <Button
                    @size="lg"
                    @class="text-lg px-8 py-6 bg-black hover:bg-white/10 border-2 border-white text-white shadow-[0_0_25px_rgba(255,255,255,0.4)] font-mono uppercase tracking-wider transition-all hover:scale-105"
                    {{on "click" this.handleReturnToDashboard}}
                  >
                    {{t "system-check.completed.dashboard"}}
                  </Button>
                </div>

                <div
                  class="flex justify-center items-center gap-4 text-xs font-mono text-white/60 uppercase tracking-wider pt-8"
                >
                  <span class="flex items-center gap-2">
                    <span
                      class="w-2 h-2 bg-green-500 rounded-full animate-pulse shadow-[0_0_10px_rgba(34,197,94,0.8)]"
                    ></span>
                    {{t "system-check.completed.validation"}}
                  </span>
                  <span>|</span>
                  <span class="flex items-center gap-2">
                    <span
                      class="w-2 h-2 bg-green-500 rounded-full animate-pulse shadow-[0_0_10px_rgba(34,197,94,0.8)]"
                    ></span>
                    {{t "system-check.completed.integrity"}}
                  </span>
                  <span>|</span>
                  <span class="flex items-center gap-2">
                    <span
                      class="w-2 h-2 bg-green-500 rounded-full animate-pulse shadow-[0_0_10px_rgba(34,197,94,0.8)]"
                    ></span>
                    {{t "system-check.completed.status"}}
                  </span>
                </div>
              </div>
            </div>
          {{/if}}
        </div>
      </div>

      <RentalDetailSheet
        @rental={{this.selectedRental}}
        @open={{this.isSheetOpen}}
        @onOpenChange={{this.handleSheetClose}}
        @onSave={{this.handleRentalSave}}
      />
    </div>
  </template>
}
