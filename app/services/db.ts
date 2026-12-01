import Service from '@ember/service';
import { tracked } from '@glimmer/tracking';
import data from '@/mock/data.json';
import type {
  Booking,
  Customer,
  Item,
  Note,
  RentalExpanded,
  Reservation,
} from '@/types';

export type CollectionName =
  'customers' | 'items' | 'rentals' | 'reservations' | 'bookings' | 'notes';

type AnyRecord = { id: string; created: string; updated: string };

/**
 * Mock of the PocketBase collections: records from app/mock/data.json held in
 * memory. Arrays are replaced on every write, so getters that read them
 * recompute. Nothing is saved; a reload restores the file's state.
 */
export default class DbService extends Service {
  @tracked customers = data.customers as unknown as Customer[];
  @tracked items = data.items as unknown as Item[];
  /** Rentals carry `expand.customer` and `expand.items`. */
  @tracked rentals = data.rentals as unknown as RentalExpanded[];
  @tracked reservations = data.reservations as unknown as Reservation[];
  @tracked bookings = data.bookings as unknown as Booking[];
  @tracked notes: Note[] = [];

  constructor(...args: ConstructorParameters<typeof Service>) {
    super(...args);
    this.addDatedRecords();
  }

  // records whose dates depend on the day the mock is opened
  private addDatedRecords() {
    const day = (offset: number) => {
      const date = new Date();
      date.setDate(date.getDate() + offset);
      const pad = (value: number) => String(value).padStart(2, '0');
      return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
    };
    const pickup = new Date();
    pickup.setHours(16, 0, 0, 0);
    const customer = this.customers.find((each) => each.iid === 1001);
    const reserved = this.items.find((each) => each.iid === 1004);
    const router = this.items.find((each) => each.iid === 1000);
    const scarifier = this.items.find((each) => each.iid === 1002);
    if (!customer || !reserved || !router || !scarifier) return;
    const stamp = new Date().toISOString();

    this.reservations = [
      {
        id: 'mockrestoday001',
        created: stamp,
        updated: stamp,
        customer_iid: customer.iid,
        customer_name: `${customer.firstname} ${customer.lastname}`,
        customer_phone: customer.phone,
        customer_email: customer.email,
        is_new_customer: false,
        comments: '',
        done: false,
        items: [reserved.id],
        on_premises: false,
        otp: '482913',
        pickup: pickup.toISOString().replace('T', ' '),
        expand: { items: [reserved] },
      } as unknown as Reservation,
      ...this.reservations,
    ];

    // two copies of one item out, one of them back
    this.rentals = [
      {
        id: 'mockrentpartial',
        created: stamp,
        updated: stamp,
        customer: customer.id,
        items: [router.id, scarifier.id],
        requested_copies: { [router.id]: 2, [scarifier.id]: 1 },
        returned_items: { [router.id]: 1 },
        deposit: 80,
        deposit_back: 0,
        rented_on: `${day(-3)} 00:00:00.000Z`,
        expected_on: `${day(4)} 00:00:00.000Z`,
        extended_on: '',
        returned_on: '',
        remark: '',
        employee: 'TST',
        employee_back: '',
        expand: { customer, items: [router, scarifier] },
      },
      ...this.rentals,
    ];
  }

  private list(collection: CollectionName): AnyRecord[] {
    return this[collection];
  }

  private store(collection: CollectionName, records: AnyRecord[]) {
    (this as unknown as Record<string, AnyRecord[]>)[collection] = records;
  }

  find<T>(collection: CollectionName, id: string): T | undefined {
    return this.list(collection).find((record) => record.id === id) as
      T | undefined;
  }

  create<T>(collection: CollectionName, values: Partial<T>): T {
    const now = new Date().toISOString();
    const record = {
      id: Math.random().toString(36).slice(2, 17),
      created: now,
      updated: now,
      ...values,
    } as AnyRecord;
    this.store(collection, [record, ...this.list(collection)]);
    return record as unknown as T;
  }

  update<T>(collection: CollectionName, id: string, values: Partial<T>): T {
    let updated: AnyRecord | undefined;
    this.store(
      collection,
      this.list(collection).map((record) =>
        record.id === id
          ? (updated = {
              ...record,
              ...values,
              updated: new Date().toISOString(),
            })
          : record,
      ),
    );
    return updated as unknown as T;
  }

  remove(collection: CollectionName, id: string) {
    this.store(
      collection,
      this.list(collection).filter((record) => record.id !== id),
    );
  }

  /** URL of an item's image file, served from public/item-images. */
  itemImageUrl(item: { id: string }, file: string) {
    return `/item-images/${item.id}/${file}`;
  }

  nextIid(collection: 'customers' | 'items') {
    return (
      Math.max(0, ...this[collection].map((record) => record.iid ?? 0)) + 1
    );
  }
}

declare module '@ember/service' {
  interface Registry {
    db: DbService;
  }
}
