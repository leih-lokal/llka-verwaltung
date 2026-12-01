import { registerDestructor } from '@ember/destroyable';
import { pb } from '@/lib/pocketbase/client';
import {
  logRealtimeEvent,
  refreshRealtimeConnectionState,
  reportRealtimeSubscribeError,
  subscribeRealtimeReconnect,
  trackRealtimeSubscription,
} from '@/lib/pocketbase/realtime';
import type {
  BaseRecord,
  RealtimeEvent,
  RealtimeSubscriptionOptions,
} from '@/types';

export interface RealtimeOptions<
  T extends BaseRecord,
> extends RealtimeSubscriptionOptions<T> {
  /**
   * Called when the subscription comes back after a gap (tab hidden,
   * connection lost, manual reconnect). Events from the gap are not replayed,
   * so refetch here.
   */
  onResubscribe?: () => void | Promise<void>;
}

/**
 * Subscribes to a collection's realtime events for the lifetime of `owner`
 * (a component or service); port of hooks/use-realtime-subscription.ts.
 * The subscription pauses while the tab is hidden and is rebuilt on a manual
 * reconnect. Returns a function that ends it early.
 *
 *   subscribeRealtime<Customer>(this, 'customer', {
 *     onCreated: this.reload, onUpdated: this.reload, onDeleted: this.reload,
 *     onResubscribe: this.reload,
 *   });
 */
export function subscribeRealtime<T extends BaseRecord>(
  owner: object,
  collection: string,
  options: RealtimeOptions<T> = {},
): () => void {
  const { filter, enabled = true } = options;
  if (!enabled) return () => {};

  let stopCurrent: (() => void) | null = null;
  let subscribedBefore = false;
  let stopped = false;

  const runOnResubscribe = () => {
    const handleError = (error: unknown) =>
      console.error(
        `[Realtime] onResubscribe for ${collection} failed:`,
        error,
      );
    try {
      Promise.resolve(options.onResubscribe?.()).catch(handleError);
    } catch (error) {
      handleError(error);
    }
  };

  const start = () => {
    if (stopped || stopCurrent || document.hidden || !pb.authStore.isValid)
      return;

    let cancelled = false;
    let live = false;
    const releaseTracking = trackRealtimeSubscription();
    const unsubscribe = pb.collection(collection).subscribe(
      '*',
      (event) => {
        if (cancelled) return;
        logRealtimeEvent(event as RealtimeEvent<T>, collection);
        const record = event.record as T;
        const handler =
          event.action === 'create'
            ? options.onCreated
            : event.action === 'update'
              ? options.onUpdated
              : event.action === 'delete'
                ? options.onDeleted
                : undefined;
        Promise.resolve(handler?.(record)).catch((error: unknown) =>
          console.error(`[Realtime] handler for  failed:`, error),
        );
      },
      { ...(filter && { filter }) },
    );
    // the SDK resubscribes by itself after a dropped connection
    const unsubscribeConnect = pb.realtime.subscribe('PB_CONNECT', () => {
      if (cancelled) return;
      refreshRealtimeConnectionState();
      if (live) runOnResubscribe();
    });
    unsubscribeConnect.catch(() => {});

    unsubscribe.then(
      () => {
        if (cancelled) return;
        live = true;
        refreshRealtimeConnectionState();
        if (subscribedBefore) runOnResubscribe();
        subscribedBefore = true;
      },
      (error) => {
        console.error(
          `[Realtime] Failed to subscribe to ${collection}:`,
          error,
        );
        if (!cancelled) {
          subscribedBefore = true;
          reportRealtimeSubscribeError();
        }
      },
    );

    stopCurrent = () => {
      cancelled = true;
      releaseTracking();
      unsubscribe
        .then((unsub) => unsub())
        .catch((error) =>
          console.error(
            `[Realtime] Error unsubscribing from ${collection}:`,
            error,
          ),
        );
      unsubscribeConnect.then((unsub) => unsub()).catch(() => {});
    };
  };

  const pause = () => {
    stopCurrent?.();
    stopCurrent = null;
  };

  const onVisibilityChange = () => (document.hidden ? pause() : start());
  document.addEventListener('visibilitychange', onVisibilityChange);
  const stopReconnectListener = subscribeRealtimeReconnect(() => {
    pause();
    start();
  });

  start();

  const stop = () => {
    if (stopped) return;
    stopped = true;
    pause();
    document.removeEventListener('visibilitychange', onVisibilityChange);
    stopReconnectListener();
  };
  registerDestructor(owner, stop);
  return stop;
}
