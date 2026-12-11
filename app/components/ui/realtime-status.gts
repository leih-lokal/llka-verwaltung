import Component from '@glimmer/component';
import { translate } from '@/lib/i18n';
import { registerDestructor } from '@ember/destroyable';
import type Owner from '@ember/owner';
import { service } from '@ember/service';
import {
	getRealtimeConnectionState,
	requestRealtimeReconnect,
	subscribeRealtimeConnectionState,
} from '@/lib/pocketbase/realtime';
import type ToastService from '@/services/toast';
import { ConnectionState } from '@/types';

/**
 * Shows the realtime connection state as one toast, only when there is a
 * problem (components/ui/realtime-status.tsx in the React app). Renders
 * nothing.
 */
export default class RealtimeStatus extends Component {
	@service declare toast: ToastService;

	// a new state replaces this toast; a reconnect dismisses only it
	private current: { destroyMessage(): void } | null = null;

	constructor(owner: Owner, args: object) {
		super(owner, args);
		registerDestructor(
			this,
			subscribeRealtimeConnectionState(this.show),
		);
		// not during render: the toaster has read the queue by then
		queueMicrotask(this.show);
	}

	private show = () => {
		if (this.isDestroying) return;
		const { state, error } = getRealtimeConnectionState();

		if (state === ConnectionState.Error) {
			this.replace({
				type: 'error',
				message: translate('realtime.lost'),
				description:
					error ||
					translate('realtime.no-server'),
				action: {
					label: translate('realtime.reconnect'),
					onClick: requestRealtimeReconnect,
				},
				sticky: true,
			});
		} else if (state === ConnectionState.Disconnected) {
			this.replace({
				type: 'warning',
				message: translate('realtime.disconnected'),
				description: translate('realtime.disabled'),
				timeout: 5000,
			});
		} else if (state === ConnectionState.Connected) {
			this.replace(null);
		}
	};

	private replace(options: Parameters<ToastService['add']>[0] | null) {
		this.current?.destroyMessage();
		this.current = options
			? this.toast.add(options).getFlashObject()
			: null;
	}
}
