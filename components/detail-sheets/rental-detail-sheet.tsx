/**
 * Rental Detail Sheet Component
 * Displays and edits rental information
 * Based on the old Svelte version's patterns
 */

'use client';

import { useState, useEffect, useRef } from 'react';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { z } from 'zod';
import { toast } from 'sonner';
import { SaveIcon, XIcon, Grid2x2Check, Blocks,  CheckIcon, ChevronsUpDownIcon, CalendarIcon, TrashIcon, MinusIcon, PlusIcon, PrinterIcon, UserPlusIcon } from 'lucide-react';
import {
  Sheet,
  SheetContent,
  SheetHeader,
  SheetTitle,
  SheetFooter,
} from '@/components/ui/sheet';
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import {
  Command,
  CommandEmpty,
  CommandGroup,
  CommandInput,
  CommandItem,
  CommandList,
} from '@/components/ui/command';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { Badge } from '@/components/ui/badge';
import { Calendar } from '@/components/ui/calendar';
import { Checkbox } from '@/components/ui/checkbox';
import { collections, pb } from '@/lib/pocketbase/client';
import { buildCustomerSearchFilter } from '@/lib/filters/filter-utils';
import { formatDate, formatCurrency, calculateRentalStatus, dateToLocalString, localStringToDate, formatPhoneNumber, formatPhoneNumberForTel, toBusinessDay } from '@/lib/utils/formatting';
import { cn } from '@/lib/utils';
import { useIdentity } from '@/hooks/use-identity';
import { RentalStatus, type Rental, type RentalExpanded, type Customer, type Item, type Reservation } from '@/types';
import { getItemStatusLabel, getRentalStatusLabel } from '@/lib/constants/statuses';
import {
  CUSTOMER_HIGHLIGHT_MEANINGS,
  ITEM_HIGHLIGHT_MEANINGS,
  describeHighlightColor,
} from '@/lib/constants/colors';
import { getCopyCount, setCopyCount, removeCopyCount, type InstanceData } from '@/lib/utils/instance-data';
import { getMultipleItemAvailability, type ItemAvailability } from '@/lib/utils/item-availability';
import { getReturnedCopyCount } from '@/lib/utils/partial-returns';
import { buildPartialReturnUpdate } from '@/lib/utils/partial-return-update';
import { generateRentalPrintContent } from '@/components/print/rental-print-content';
import { customerDraftFromContact, reservationNeedsCustomer } from '@/lib/utils/customer-draft';
import { CustomerDetailSheet } from './customer-detail-sheet';
import { FormHelpPanel } from './form-help-panel';
import { DOCUMENTATION } from '@/lib/constants/documentation';
import { useHelpCollapsed } from '@/hooks/use-help-collapsed';
import { FormattedId } from '@/components/ui/formatted-id';

// Validation schema
const rentalSchema = z.object({
  customer_iid: z.number().min(1, 'Nutzer ist erforderlich'),
  item_iids: z.array(z.number()).min(1, 'Mindestens ein Artikel ist erforderlich'),
  deposit: z.number().min(0, 'Kaution muss positiv sein'),
  deposit_back: z.number().min(0, 'Rückkaution muss positiv sein'),
  rented_on: z.string(),
  returned_on: z.string().optional(),
  expected_on: z.string(),
  extended_on: z.string().optional(),
  remark: z.string().optional(),
  employee: z.string().min(1, 'Mitarbeiter (Ausgabe) ist erforderlich'),
  employee_back: z.string().optional(),
});

type RentalFormValues = z.infer<typeof rentalSchema>;

// Date helper functions
function formatDateDisplay(date: Date | undefined): string {
  if (!date) return '';
  return date.toLocaleDateString('de-DE', {
    day: '2-digit',
    month: 'long',
    year: 'numeric',
  });
}

function isValidDate(date: Date | undefined): boolean {
  if (!date) return false;
  return !isNaN(date.getTime());
}

// Retry a promise-returning function once on failure. Used for best-effort
// side-effects (closing the source reservation/booking after rental create)
// where a transient network blip shouldn't leave orphaned records.
async function retry<T>(fn: () => Promise<T>): Promise<T> {
  try {
    return await fn();
  } catch {
    await new Promise((resolve) => setTimeout(resolve, 400));
    return fn();
  }
}

function dateToString(date: Date | undefined): string {
  if (!date || !isValidDate(date)) return '';
  return dateToLocalString(date);
}

function stringToDate(dateString: string | undefined): Date | undefined {
  if (!dateString) return undefined;
  try {
    const date = localStringToDate(dateString);
    return isValidDate(date) ? date : undefined;
  } catch {
    return undefined;
  }
}

interface RentalDetailSheetProps {
  rental: RentalExpanded | null;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onSave?: (rental: Rental) => void;
  preloadedItems?: Item[];
  sourceReservationId?: string;
  sourceBookingId?: string;
}

export function RentalDetailSheet({
  rental,
  open,
  onOpenChange,
  onSave,
  preloadedItems = [],
  sourceReservationId,
  sourceBookingId,
}: RentalDetailSheetProps) {
  const { currentIdentity } = useIdentity();
  const [isLoading, setIsLoading] = useState(false);
  // Synchronous double-submit guard for handleSave (Enter in a field submits
  // the form even while the save button is disabled).
  const isSavingRef = useRef(false);
  const [showCancelDialog, setShowCancelDialog] = useState(false);
  const [showDeleteDialog, setShowDeleteDialog] = useState(false);
  const { isCollapsed: isHelpCollapsed, toggle: toggleHelp } = useHelpCollapsed();

  // Partial return state
  const [showPartialReturnDialog, setShowPartialReturnDialog] = useState(false);
  const [itemsToReturn, setItemsToReturn] = useState<Record<string, number>>({});
  const [partialReturnDeposit, setPartialReturnDeposit] = useState(0);
  // Stored rental after a partial return in this session. The parent doesn't
  // re-fetch the `rental` prop while the sheet stays open, so its
  // returned_items / deposit_back go stale after the first partial return.
  const [latestRental, setLatestRental] = useState<Rental | null>(null);
  const currentRental: RentalExpanded | null =
    rental && latestRental?.id === rental.id
      ? { ...rental, ...latestRental, expand: rental.expand }
      : rental;

  // Track if preloaded items have been applied to prevent re-applying on every render
  const preloadedItemsAppliedRef = useRef(false);

  // Customer state
  const [customerSearch, setCustomerSearch] = useState('');
  const [customerResults, setCustomerResults] = useState<Customer[]>([]);
  const [selectedCustomer, setSelectedCustomer] = useState<Customer | null>(null);
  const [customerSearchOpen, setCustomerSearchOpen] = useState(false);
  const [isSearchingCustomers, setIsSearchingCustomers] = useState(false);

  // Reservation this new rental is converted from, loaded by id so every
  // entry point (reservation sheet, list row, dashboard) behaves the same.
  // While it has no registered customer, the sheet shows its contact details
  // and offers to register them.
  const [sourceReservation, setSourceReservation] = useState<Reservation | null>(null);
  const [showCustomerSheet, setShowCustomerSheet] = useState(false);

  // Item state
  const [itemSearch, setItemSearch] = useState('');
  const [itemResults, setItemResults] = useState<Item[]>([]);
  const [selectedItems, setSelectedItems] = useState<Item[]>([]);
  const [itemSearchOpen, setItemSearchOpen] = useState(false);
  const [isSearchingItems, setIsSearchingItems] = useState(false);

  // Instance data state (copy counts for each item)
  const [instanceData, setInstanceData] = useState<InstanceData>({});
  const [itemAvailability, setItemAvailability] = useState<Map<string, ItemAvailability>>(new Map());

  // Date picker state
  const [rentedOnPickerOpen, setRentedOnPickerOpen] = useState(false);
  const [expectedOnPickerOpen, setExpectedOnPickerOpen] = useState(false);
  const [extendedOnPickerOpen, setExtendedOnPickerOpen] = useState(false);
  const [returnedOnPickerOpen, setReturnedOnPickerOpen] = useState(false);

  const isNewRental = !rental?.id;

  useEffect(() => {
    if (!open || !isNewRental || !sourceReservationId) {
      setSourceReservation(null);
      return;
    }

    let cancelled = false;
    collections
      .reservations()
      .getOne<Reservation>(sourceReservationId)
      .then((reservation) => {
        if (!cancelled) setSourceReservation(reservation);
      })
      .catch((err) => {
        // Only the contact box is missing then; the rental still works
        console.error('Error loading source reservation:', err);
        if (!cancelled) setSourceReservation(null);
      });
    return () => {
      cancelled = true;
    };
  }, [open, isNewRental, sourceReservationId]);

  // Contact details to show (and register) while no customer is chosen
  const reservationContact =
    sourceReservation && reservationNeedsCustomer(sourceReservation) && !selectedCustomer
      ? sourceReservation
      : null;

  const form = useForm<RentalFormValues>({
    resolver: zodResolver(rentalSchema),
    defaultValues: {
      customer_iid: 0,
      item_iids: [],
      deposit: 0,
      deposit_back: 0,
      rented_on: dateToLocalString(new Date()),
      returned_on: '',
      expected_on: dateToLocalString(new Date(Date.now() + 7 * 24 * 60 * 60 * 1000)),
      extended_on: '',
      remark: '',
      employee: '',
      employee_back: '',
    },
  });

  const { formState: { isDirty }, watch, setValue } = form;
  const watchedValues = watch(['rented_on', 'expected_on', 'extended_on', 'returned_on']);
  const [rentedOn, expectedOn, extendedOn, returnedOn] = watchedValues;

  // Load rental data when rental changes
  useEffect(() => {
    if (rental && open) {
      setLatestRental(null);

      // Set customer if expanded. Otherwise (e.g. a template converted from
      // a reservation without customer) clear it, so the previously opened
      // rental's customer/items don't linger in the sheet.
      if (rental.expand?.customer) {
        setSelectedCustomer(rental.expand.customer);
        setValue('customer_iid', rental.expand.customer.iid);
      } else {
        setSelectedCustomer(null);
      }

      // Set items if expanded (support multiple items)
      if (rental.expand?.items && rental.expand.items.length > 0) {
        setSelectedItems(rental.expand.items);
        setValue('item_iids', rental.expand.items.map(item => item.iid));

        // Load instance data from requested_copies field
        setInstanceData(rental.requested_copies || {});
      } else {
        setSelectedItems([]);
        setInstanceData({});
      }

      // Date-only fields as the calendar day they stand for. Cutting at the
      // 'T'/space would take the UTC date, which for older records stored as
      // local midnight ("2026-04-14 22:00:00.000Z") is the day before; saving
      // the form would then move the date back a day.
      const parseDate = (dateStr: string | undefined) => toBusinessDay(dateStr);

      const rentedOnValue = parseDate(rental.rented_on) || dateToLocalString(new Date());
      const returnedOnValue = parseDate(rental.returned_on);
      const expectedOnValue = parseDate(rental.expected_on) || dateToLocalString(new Date(Date.now() + 7 * 24 * 60 * 60 * 1000));
      const extendedOnValue = parseDate(rental.extended_on);

      form.reset({
        customer_iid: rental.expand?.customer?.iid ?? 0,
        item_iids: rental.expand?.items?.map(item => item.iid) ?? [],
        deposit: rental.deposit ?? 0,
        deposit_back: rental.deposit_back ?? 0,
        rented_on: rentedOnValue,
        returned_on: returnedOnValue,
        expected_on: expectedOnValue,
        extended_on: extendedOnValue,
        remark: rental.remark || '', // User notes are now separate from instance data
        employee: rental.employee || '',
        employee_back: rental.employee_back || '',
      });

      // Reset the preloaded items flag when viewing existing rental
      preloadedItemsAppliedRef.current = false;
    } else if (isNewRental && open) {
      // Only apply preloaded items once when modal first opens
      if (!preloadedItemsAppliedRef.current) {
        // Reset for new rental
        setSelectedCustomer(null);
        setInstanceData({}); // Reset instance data for new rental

        // Use preloaded items if provided
        const itemsToUse = preloadedItems.length > 0 ? preloadedItems : [];
        setSelectedItems(itemsToUse);

        // Initialize instance data with 1 copy for each preloaded item
        const initialInstanceData: InstanceData = {};
        itemsToUse.forEach(item => {
          initialInstanceData[item.id] = 1;
        });
        setInstanceData(initialInstanceData);

        // Calculate total deposit from preloaded items
        const totalDeposit = itemsToUse.reduce((sum, item) => sum + (item.deposit || 0), 0);

        const defaultRentedOn = dateToLocalString(new Date());
        const defaultExpectedOn = dateToLocalString(new Date(Date.now() + 7 * 24 * 60 * 60 * 1000));

        form.reset({
          customer_iid: 0,
          item_iids: itemsToUse.map(item => item.iid),
          deposit: totalDeposit,
          deposit_back: 0,
          rented_on: defaultRentedOn,
          returned_on: '',
          expected_on: defaultExpectedOn,
          extended_on: '',
          remark: '',
          employee: '',
          employee_back: '',
        });

        // Mark preloaded items as applied
        preloadedItemsAppliedRef.current = true;
      }
    } else if (!open) {
      // Reset flag when modal closes
      preloadedItemsAppliedRef.current = false;
    }
  }, [rental, isNewRental, form, open, setValue]);

  // Auto-fill employee field from identity when creating new rental
  useEffect(() => {
    if (isNewRental && open && currentIdentity) {
      // Only auto-fill if the field is empty
      const currentEmployee = form.getValues('employee');
      if (!currentEmployee || currentEmployee.trim() === '') {
        setValue('employee', currentIdentity, { shouldDirty: false });
      }
    } else if (isNewRental && open && !currentIdentity) {
      // Show warning if no identity is set
      const timer = setTimeout(() => {
        toast.warning('Bitte wählen Sie Ihre Identität in der Navigationsleiste');
      }, 100);
      return () => clearTimeout(timer);
    }
  }, [isNewRental, open, currentIdentity, form, setValue]);

  // Fetch item availability when selected items change
  useEffect(() => {
    if (selectedItems.length === 0) {
      setItemAvailability(new Map());
      return;
    }

    const fetchAvailability = async () => {
      const itemIds = selectedItems.map(item => item.id);
      try {
        const availabilityMap = await getMultipleItemAvailability(
          itemIds,
          rental?.id // Exclude current rental when editing
        );
        setItemAvailability(availabilityMap);
      } catch {
        // Unknown availability: fall back to showing total copies rather
        // than a misleading "0 von 0". handleSave re-checks before saving.
        setItemAvailability(new Map());
      }
    };

    fetchAvailability();
  }, [selectedItems, rental?.id]);

  // Search customers
  useEffect(() => {
    if (!customerSearch || customerSearch.length < 2) {
      setCustomerResults([]);
      return;
    }

    const searchCustomers = async () => {
      setIsSearchingCustomers(true);
      try {
        // iid match for numeric input, otherwise (full) name match
        const filter = buildCustomerSearchFilter(customerSearch);
        // Sort by iid when searching numerically
        const sortBy = /^\d+$/.test(customerSearch) ? 'iid' : 'lastname,firstname';

        const result = await collections.customers().getList<Customer>(1, 20, {
          filter,
          sort: sortBy,
        });

        setCustomerResults(result.items);
      } catch (err) {
        console.error('Error searching customers:', err);
      } finally {
        setIsSearchingCustomers(false);
      }
    };

    const timer = setTimeout(searchCustomers, 300);
    return () => clearTimeout(timer);
  }, [customerSearch]);

  // Search items
  useEffect(() => {
    if (!itemSearch || itemSearch.length < 2) {
      setItemResults([]);
      return;
    }

    const searchItems = async () => {
      setIsSearchingItems(true);
      try {
        const filters = [];

        // If search is numeric, search by iid
        if (/^\d+$/.test(itemSearch)) {
          filters.push(`iid=${parseInt(itemSearch, 10)}`);
        }

        filters.push(pb.filter('name ~ {:q} || brand ~ {:q} || model ~ {:q}', { q: itemSearch }));

        // Only show items that are available (instock) or reserved
        const filter = `(${filters.join(' || ')}) && (status='instock' || status='reserved')`;

        const result = await collections.items().getList<Item>(1, 20, {
          filter,
          sort: 'name',
        });

        setItemResults(result.items);
      } catch (err) {
        console.error('Error searching items:', err);
      } finally {
        setIsSearchingItems(false);
      }
    };

    const timer = setTimeout(searchItems, 300);
    return () => clearTimeout(timer);
  }, [itemSearch]);

  // Show notifications for selected customer
  const showCustomerNotifications = async (customer: Customer) => {
    try {
      // Check for active rentals
      const activeRentalsFilter = `customer='${customer.id}' && returned_on=''`;
      const activeRentals = await collections.rentals().getList<RentalExpanded>(1, 10, {
        filter: activeRentalsFilter,
        expand: 'items',
      });

      if (activeRentals.items.length > 0) {
        const itemNames = activeRentals.items
          .flatMap(r => r.expand?.items?.map(i => i.name) || [])
          .filter(Boolean);

        if (itemNames.length > 0 && itemNames.length < 3) {
          toast.warning(`Nutzer:in hat schon diese Gegenstände ausgeliehen: ${itemNames.join(', ')}`, {
            duration: 6000,
          });
        } else if (itemNames.length >= 3) {
          toast.error(`Nutzer:in hat schon mehr als 2 Gegenstände ausgeliehen: ${itemNames.join(', ')}`, {
            duration: 6000,
          });
        }
      }

      // Check for customer remark
      if (customer.remark && customer.remark.trim() !== '') {
        toast.error(customer.remark, { duration: Infinity });
      }

      // Check for highlight color
      if (customer.highlight_color) {
        const description = describeHighlightColor(customer.highlight_color, CUSTOMER_HIGHLIGHT_MEANINGS);
        toast.info(`Diese/r Nutzer:in wurde farblich markiert: ${description}`, {
          duration: Infinity,
        });
      }
    } catch (err) {
      console.error('Error checking customer:', err);
    }
  };

  // Show notifications for selected item
  const showItemNotifications = (item: Item) => {
    // Check item status: warn about what handleSave won't accept
    // (it takes instock and reserved items)
    if (item.status !== 'instock' && item.status !== 'reserved') {
      toast.error(`${item.name} (#${String(item.iid).padStart(4, '0')}) ist nicht verfügbar, hat Status: ${getItemStatusLabel(item.status)}`, {
        duration: 10000,
      });
    }

    // Check for highlight color
    if (item.highlight_color) {
      const description = describeHighlightColor(item.highlight_color, ITEM_HIGHLIGHT_MEANINGS);
      toast.info(`${item.name} (#${String(item.iid).padStart(4, '0')}) wurde farblich markiert: ${description}`, {
        duration: Infinity,
      });
    }
  };

  const handleCustomerSelect = (customer: Customer) => {
    setSelectedCustomer(customer);
    setValue('customer_iid', customer.iid, { shouldDirty: true });
    setCustomerSearchOpen(false);
    setCustomerSearch('');
    showCustomerNotifications(customer);
  };

  const handleCustomerCreated = (customer: Customer) => {
    handleCustomerSelect(customer);
    toast.success(`Nutzer ${customer.firstname} ${customer.lastname} wurde erstellt`);
  };

  const handleItemSelect = (item: Item) => {
    // Check if item is already selected
    if (selectedItems.some(i => i.id === item.id)) {
      toast.warning('Dieser Gegenstand wurde bereits hinzugefügt');
      return;
    }

    const newSelectedItems = [...selectedItems, item];
    setSelectedItems(newSelectedItems);
    setValue('item_iids', newSelectedItems.map(i => i.iid), {
      shouldDirty: true,
      shouldValidate: true
    });

    // Initialize instance data with 1 copy for the new item
    const newInstanceData = setCopyCount(instanceData, item.id, 1);
    setInstanceData(newInstanceData);

    // Auto-calculate total deposit from all items with copy counts
    const totalDeposit = newSelectedItems.reduce((sum, i) => {
      const copies = getCopyCount(newInstanceData, i.id);
      return sum + ((i.deposit || 0) * copies);
    }, 0);
    setValue('deposit', totalDeposit, { shouldDirty: true });

    setItemSearchOpen(false);
    setItemSearch('');
    showItemNotifications(item);
  };

  const handleItemRemove = (itemId: string) => {
    const newSelectedItems = selectedItems.filter(i => i.id !== itemId);
    setSelectedItems(newSelectedItems);
    setValue('item_iids', newSelectedItems.map(i => i.iid), {
      shouldDirty: true,
      shouldValidate: true
    });

    // Remove from instance data
    const newInstanceData = removeCopyCount(instanceData, itemId);
    setInstanceData(newInstanceData);

    // Recalculate deposit with copy counts
    const totalDeposit = newSelectedItems.reduce((sum, i) => {
      const copies = getCopyCount(newInstanceData, i.id);
      return sum + ((i.deposit || 0) * copies);
    }, 0);
    setValue('deposit', totalDeposit, { shouldDirty: true });
  };

  const handleCopyCountChange = (itemId: string, newCount: number) => {
    const item = selectedItems.find(i => i.id === itemId);
    if (!item) return;

    // Validate against available copies
    const availability = itemAvailability.get(itemId);
    if (availability && newCount > availability.availableCopies) {
      toast.error(`Nur ${availability.availableCopies} von ${availability.totalCopies} Exemplaren verfügbar`);
      return;
    }

    // Update instance data
    const newInstanceData = setCopyCount(instanceData, itemId, newCount);
    setInstanceData(newInstanceData);

    // Recalculate deposit
    const totalDeposit = selectedItems.reduce((sum, i) => {
      const copies = getCopyCount(newInstanceData, i.id);
      return sum + ((i.deposit || 0) * copies);
    }, 0);
    setValue('deposit', totalDeposit, { shouldDirty: true });
  };

  // Id of a field's validation message, and the aria props linking the
  // field to it while it is shown
  const errorId = (field: keyof RentalFormValues) => `rental-${field}-error`;
  const errorProps = (field: keyof RentalFormValues) => {
    const invalid = !!form.formState.errors[field];
    return {
      'aria-invalid': invalid || undefined,
      'aria-describedby': invalid ? errorId(field) : undefined,
    };
  };

  const handleSave = async (data: RentalFormValues) => {
    if (isSavingRef.current) return;
    isSavingRef.current = true;
    setIsLoading(true);
    try {
      // Get customer by iid to get its PocketBase ID
      const customer = await collections.customers().getFirstListItem<Customer>(`iid=${data.customer_iid}`);

      // Get all items by iid to get their PocketBase IDs and validate their status
      const items = await Promise.all(
        data.item_iids.map(async (iid) => {
          const item = await collections.items().getFirstListItem<Item>(`iid=${iid}`);
          return item;
        })
      );

      // Validate availability of whatever this save puts out. Skipped when
      // returning (returned_on is set). A new rental puts out every item;
      // an edit only what it adds on top of the stored rental (new items,
      // raised copy counts), so e.g. editing the remark of a rental whose
      // item has since gone out of stock still saves. Re-opening a returned
      // rental puts all of its items back out.
      const isReturning = !!data.returned_on;

      if (!isReturning) {
        const heldItemIds = isNewRental || rental?.returned_on ? [] : rental?.items ?? [];
        const heldCopies = (itemId: string) =>
          heldItemIds.includes(itemId) ? getCopyCount(rental?.requested_copies, itemId) : 0;

        // Status check (instock or reserved) for items not already held
        const unavailableItems = items.filter(item =>
          !heldItemIds.includes(item.id) &&
          item.status !== 'instock' && item.status !== 'reserved'
        );

        if (unavailableItems.length > 0) {
          const itemNames = unavailableItems.map(item =>
            `${item.name} (#${String(item.iid).padStart(4, '0')})`
          ).join(', ');
          toast.error(`Folgende Gegenstände sind nicht verfügbar: ${itemNames}`);
          setIsLoading(false);
          return;
        }

        // Re-fetch availability immediately before saving. The cached
        // map was loaded when the user opened the sheet; another operator
        // may have rented the same copy since. This narrows (but can't
        // eliminate) the TOCTOU window — true atomicity would need a
        // PocketBase server hook.
        const increasedItems = items.filter(item =>
          getCopyCount(instanceData, item.id) > heldCopies(item.id)
        );

        if (increasedItems.length > 0) {
          let freshAvailability: Map<string, ItemAvailability>;
          try {
            freshAvailability = await getMultipleItemAvailability(
              increasedItems.map(item => item.id),
              rental?.id // Exclude this rental's own copies when editing
            );
          } catch {
            // Fail closed, but don't show a misleading "0 von 0" count
            toast.error('Verfügbarkeit konnte nicht geprüft werden — bitte erneut versuchen');
            setIsLoading(false);
            return;
          }

          for (const item of increasedItems) {
            const requestedCopies = getCopyCount(instanceData, item.id);
            const availability = freshAvailability.get(item.id);

            if (!availability || requestedCopies > availability.availableCopies) {
              toast.error(
                `${item.name} (#${String(item.iid).padStart(4, '0')}): Nur ${availability?.availableCopies ?? 0} von ${availability?.totalCopies ?? 0} Exemplaren verfügbar`
              );
              setIsLoading(false);
              return;
            }
          }
        }
      }

      const itemIds = items.map(item => item.id);

      // Cleared optional fields are sent as '' rather than undefined: PATCH
      // only updates fields present in the body, and JSON drops undefined.
      const formData: Partial<Rental> = {
        customer: customer.id,
        items: itemIds, // Multiple items per rental
        requested_copies: instanceData, // Store copy counts in JSON field
        deposit: data.deposit,
        deposit_back: data.deposit_back,
        rented_on: data.rented_on,
        returned_on: data.returned_on ?? '',
        expected_on: data.expected_on,
        extended_on: data.extended_on ?? '',
        remark: data.remark ?? '', // User notes, no instance data
        employee: data.employee,
        employee_back: data.employee_back ?? '',
      };

      let savedRental: Rental;
      if (isNewRental) {
        savedRental = await collections.rentals().create<Rental>(formData);
        toast.success('Leihvorgang erfolgreich erstellt');

        // Mark source reservation as done after successful rental creation.
        // Retry once on failure so a transient network blip doesn't leave the
        // reservation open as "Offen" forever.
        if (sourceReservationId) {
          // A reservation without registered customer also gets the rental's
          // customer, so it shows who picked it up.
          const reservationUpdate: Partial<Reservation> = { done: true };
          if (
            selectedCustomer &&
            sourceReservation?.id === sourceReservationId &&
            reservationNeedsCustomer(sourceReservation)
          ) {
            reservationUpdate.customer_iid = selectedCustomer.iid;
            reservationUpdate.is_new_customer = false;
          }
          try {
            await retry(() =>
              collections.reservations().update(sourceReservationId, reservationUpdate)
            );
          } catch (err) {
            console.error('Error marking reservation as complete:', err);
            toast.warning('Leihvorgang erstellt, aber Reservierung konnte nicht aktualisiert werden — bitte manuell schließen');
          }
        }

        // Mark source booking as active and link the rental (same retry policy).
        if (sourceBookingId) {
          try {
            await retry(() =>
              collections.bookings().update(sourceBookingId, {
                status: 'active',
                associated_rental: savedRental.id,
              })
            );
          } catch (err) {
            console.error('Error marking booking as active:', err);
            toast.warning('Leihvorgang erstellt, aber Buchung konnte nicht aktualisiert werden — bitte manuell schließen');
          }
        }
      } else if (rental) {
        savedRental = await collections.rentals().update<Rental>(rental.id, formData);
        toast.success('Leihvorgang erfolgreich aktualisiert');

        // If rental is now returned, mark associated booking as returned
        if (formData.returned_on) {
          try {
            const linked = await collections.bookings().getFullList({
              filter: `associated_rental="${rental.id}"`,
            }) as { id: string }[];
            await Promise.all(
              linked.map((b) =>
                collections.bookings().update(b.id, { status: 'returned' })
              )
            );
          } catch {
            // Silently ignore — booking may not exist
          }
        }
      } else {
        return;
      }

      onSave?.(savedRental);
      onOpenChange(false);
    } catch (err) {
      console.error('Error saving rental:', err);

      // Extract error message from PocketBase response
      let errorMessage = 'Fehler beim Speichern des Leihvorgangs';

      if (err && typeof err === 'object') {
        // PocketBase error with message property
        if ('message' in err && typeof err.message === 'string') {
          errorMessage = err.message;
        }
        // PocketBase ClientResponseError with data.message
        else if ('data' in err && err.data && typeof err.data === 'object' && 'message' in err.data) {
          errorMessage = String(err.data.message);
        }
        // Response body with message (for 400 errors)
        else if ('response' in err && err.response && typeof err.response === 'object') {
          const response = err.response as { data?: { message?: unknown } };
          if (response.data && response.data.message) {
            errorMessage = String(response.data.message);
          }
        }
      }

      toast.error(errorMessage);
    } finally {
      isSavingRef.current = false;
      setIsLoading(false);
    }
  };

  const handleDelete = async () => {
    if (!rental?.id) return;

    setIsLoading(true);
    try {
      await collections.rentals().delete(rental.id);
      toast.success('Leihvorgang erfolgreich gelöscht');
      setShowDeleteDialog(false);
      onSave?.(rental as Rental);
      onOpenChange(false);
    } catch (err) {
      console.error('Error deleting rental:', err);
      toast.error('Fehler beim Löschen des Leihvorgangs');
    } finally {
      setIsLoading(false);
    }
  };

  const handleReturn = async () => {
    if (isNewRental || !rental) return;

    const data = form.getValues();

    // Set return date to today if not set
    if (!data.returned_on) {
      setValue('returned_on', dateToLocalString(new Date()), { shouldDirty: true });
    }

    // Set deposit_back to deposit if not set
    if (data.deposit_back === 0 && data.deposit > 0) {
      setValue('deposit_back', data.deposit, { shouldDirty: true });
    }

    // Auto-fill employee_back from current identity if not set
    if (!data.employee_back || data.employee_back.trim() === '') {
      if (currentIdentity) {
        setValue('employee_back', currentIdentity, { shouldDirty: true });
      } else {
        toast.warning('Bitte wählen Sie Ihre Identität in der Navigationsleiste');
      }
    }

    // If there are partial returns, mark all remaining items as returned
    const returnedItems = currentRental?.returned_items;
    if (returnedItems && Object.keys(returnedItems).length > 0) {
      try {
        setIsLoading(true);

        // Create complete returned_items with all items fully returned
        const completeReturnedItems: Record<string, number> = {};
        for (const itemId of rental.items) {
          const requested = getCopyCount(rental.requested_copies, itemId);
          completeReturnedItems[itemId] = requested;
        }

        // Update the rental directly to complete all returns
        const updateData: Partial<Rental> = {
          returned_items: completeReturnedItems,
          returned_on: dateToLocalString(new Date()),
          deposit_back: data.deposit,
          employee_back: currentIdentity || data.employee_back,
        };

        const updatedRental = await collections.rentals().update<Rental>(
          rental.id,
          updateData
        );

        toast.success('Alle Gegenstände zurückgegeben');
        onSave?.(updatedRental);
        onOpenChange(false); // Close the sheet
        return;
      } catch (err) {
        console.error('Error completing return:', err);
        toast.error('Fehler beim Zurückgeben');
        return;
      } finally {
        setIsLoading(false);
      }
    }

    // Submit the form for normal returns (no partial returns)
    // The handleSave function will close the sheet on success
    form.handleSubmit(handleSave)();
  };

  const handlePartialReturn = async () => {
    if (!rental || isNewRental) return;

    try {
      setIsLoading(true);

      // Merge into the stored rental, re-fetched right before merging: the
      // `rental` prop predates any partial return made since the sheet opened.
      const latest = await collections.rentals().getOne<Rental>(rental.id);
      if (latest.returned_on) {
        // Returned in full meanwhile (e.g. by another operator): a partial
        // return on top would add deposit back twice and overwrite who took it
        toast.error('Dieser Leihvorgang wurde inzwischen vollständig zurückgegeben');
        setShowPartialReturnDialog(false);
        onSave?.(latest);
        onOpenChange(false);
        return;
      }
      const {
        returned_items: mergedReturnedItems,
        deposit_back: mergedDepositBack,
        isFullyReturned: isNowFullyReturned,
      } = buildPartialReturnUpdate(latest, itemsToReturn, partialReturnDeposit);

      // Prepare update data
      const updateData: Partial<Rental> = {
        returned_items: mergedReturnedItems,
        deposit_back: mergedDepositBack,
        employee_back: currentIdentity || latest.employee_back,
      };

      // If fully returned now, set returned_on
      if (isNowFullyReturned) {
        updateData.returned_on = dateToLocalString(new Date());
      }

      const updatedRental = await collections.rentals().update<Rental>(
        rental.id,
        updateData
      );

      toast.success(
        isNowFullyReturned
          ? 'Alle Gegenstände zurückgegeben'
          : 'Teilrückgabe erfolgreich'
      );

      // Reset dialog
      setShowPartialReturnDialog(false);
      setItemsToReturn({});
      setPartialReturnDeposit(0);

      // Refresh
      onSave?.(updatedRental);
      if (isNowFullyReturned) {
        // Rental is closed now, like after "Alles zurückgeben"
        onOpenChange(false);
      } else {
        // The sheet stays open: show the stored state from here on, so the
        // next partial return (and a later save) builds on it
        setLatestRental(updatedRental);
        form.resetField('deposit_back', { defaultValue: updatedRental.deposit_back ?? 0 });
        form.resetField('employee_back', { defaultValue: updatedRental.employee_back || '' });
      }
    } catch (err) {
      console.error('Error processing partial return:', err);
      toast.error('Fehler bei der Teilrückgabe');
    } finally {
      setIsLoading(false);
    }
  };

  const handlePrint = () => {
    if (!rental || !selectedCustomer) return;

    const printContent = generateRentalPrintContent({
      rental,
      customer: selectedCustomer,
      items: selectedItems,
      instanceData,
      deposit: form.getValues('deposit'),
    });

    const printWindow = window.open('', '_blank');
    if (printWindow) {
      printWindow.document.write(printContent);
      printWindow.document.close();
      printWindow.focus();
      // Small delay to ensure content is loaded
      setTimeout(() => {
        printWindow.print();
      }, 250);
    } else {
      toast.error('Druckfenster konnte nicht geöffnet werden. Bitte Popup-Blocker überprüfen.');
    }
  };

  const handleCancel = () => {
    if (isDirty) {
      setShowCancelDialog(true);
    } else {
      onOpenChange(false);
    }
  };

  const handleConfirmCancel = () => {
    setShowCancelDialog(false);
    form.reset();
    onOpenChange(false);
  };

  // Full rental object so partial returns count, as in the rentals list
  const rentalStatus = currentRental ? calculateRentalStatus(currentRental) : null;

  const getStatusBadge = (status: RentalStatus) => {
    const variants: Record<RentalStatus, 'default' | 'secondary' | 'destructive'> = {
      [RentalStatus.Active]: 'default',
      [RentalStatus.Returned]: 'secondary',
      [RentalStatus.PartiallyReturned]: 'default',
      [RentalStatus.Overdue]: 'destructive',
      [RentalStatus.DueToday]: 'secondary',
      [RentalStatus.ReturnedToday]: 'secondary',
    };
    return <Badge variant={variants[status] ?? 'default'}>{getRentalStatusLabel(status)}</Badge>;
  };

  // Date quick-action helpers
  const setRentedOnToday = () => {
    setValue('rented_on', dateToLocalString(new Date()), { shouldDirty: true });
  };

  const setExpectedOn = (weeks: number) => {
    const date = new Date();
    date.setDate(date.getDate() + weeks * 7);
    setValue('expected_on', dateToLocalString(date), { shouldDirty: true });
  };

  const setReturnedOnToday = () => {
    setValue('returned_on', dateToLocalString(new Date()), { shouldDirty: true });
  };

  return (
    <>
      <Sheet open={open} onOpenChange={(open) => {
        if (!open && isDirty) {
          setShowCancelDialog(true);
        } else {
          onOpenChange(open);
        }
      }}>
        <SheetContent
          className="w-full sm:max-w-4xl flex flex-col overflow-hidden"
          overlayContent={
            <FormHelpPanel
              content={DOCUMENTATION.rentalForm}
              isCollapsed={isHelpCollapsed}
              onToggle={toggleHelp}
            />
          }
        >
          <SheetHeader className="border-b pb-6 mb-6 px-6 shrink-0">
            <div className="flex items-start justify-between gap-4">
              <div className="flex-1 min-w-0">
                <div className="mb-2">
                  <SheetTitle className="text-2xl">
                    {isNewRental ? 'Neuer Leihvorgang' : 'Leihvorgang bearbeiten'}
                  </SheetTitle>
                </div>
                {!isNewRental && rental && (
                  <>
                    <div className="flex gap-2 text-sm text-muted-foreground">
                      <span>Ausgeliehen: {formatDate(rental.rented_on)}</span>
                      <span>•</span>
                      <span>Erwartet: {formatDate(rental.expected_on)}</span>
                    </div>
                    <div className="mt-2">
                      <span className="text-xs font-mono text-muted-foreground/70">
                        ID: {rental.id}
                      </span>
                    </div>
                  </>
                )}
              </div>
              {rentalStatus && (
                <div className="shrink-0">{getStatusBadge(rentalStatus)}</div>
              )}
            </div>
          </SheetHeader>

          <form onSubmit={form.handleSubmit(handleSave)} className="space-y-8 px-6 overflow-y-auto flex-1">
            {/* Customer and Item Selection */}
            <section className="space-y-4">
              <div className="border-b pb-2 mb-4">
                <h3 className="font-semibold text-lg">Nutzer:in & Gegenstände</h3>
              </div>
              <div className="grid grid-cols-2 gap-4">
                {/* Customer Selection */}
                <div className="space-y-4">
                  <div>
                    <Label htmlFor="customer">Nutzer:in auswählen *</Label>
                    <Popover open={customerSearchOpen} onOpenChange={setCustomerSearchOpen}>
                      <PopoverTrigger asChild>
                        <Button
                          id="customer"
                          variant="outline"
                          role="combobox"
                          aria-expanded={customerSearchOpen}
                          {...errorProps('customer_iid')}
                          className="w-full justify-between mt-1"
                        >
                          {selectedCustomer
                            ? `#${String(selectedCustomer.iid).padStart(4, '0')} - ${selectedCustomer.firstname} ${selectedCustomer.lastname}`
                            : "Nutzer:in auswählen..."}
                          <ChevronsUpDownIcon className="ml-2 h-4 w-4 shrink-0 opacity-50" />
                        </Button>
                      </PopoverTrigger>
                      <PopoverContent className="w-full p-0" align="start">
                        <Command shouldFilter={false}>
                          <CommandInput
                            placeholder="Nutzer:in suchen (Name, Nr)..."
                            value={customerSearch}
                            onValueChange={setCustomerSearch}
                          />
                          <CommandList>
                            {isSearchingCustomers ? (
                              <div className="py-6 text-center text-sm">Suche...</div>
                            ) : customerResults.length === 0 && customerSearch.length >= 2 ? (
                              <CommandEmpty>Kein/e Nutzer:in gefunden.</CommandEmpty>
                            ) : customerResults.length === 0 ? (
                              <div className="py-6 text-center text-sm text-muted-foreground">
                                Tippen Sie, um zu suchen...
                              </div>
                            ) : (
                              <CommandGroup>
                                {customerResults.map((customer) => (
                                  <CommandItem
                                    key={customer.id}
                                    value={customer.id}
                                    onSelect={() => handleCustomerSelect(customer)}
                                    className="group"
                                  >
                                    <CheckIcon
                                      className={cn(
                                        "mr-2 h-4 w-4 group-aria-selected:text-white",
                                        selectedCustomer?.id === customer.id ? "opacity-100" : "opacity-0"
                                      )}
                                    />
                                    <span className="font-mono text-primary font-semibold mr-2 group-aria-selected:text-white">
                                      #{String(customer.iid).padStart(4, '0')}
                                    </span>
                                    <span className="group-aria-selected:text-white">{customer.firstname} {customer.lastname}</span>
                                    {customer.email && (
                                      <span className="ml-2 text-muted-foreground text-xs group-aria-selected:text-white">
                                        {customer.email}
                                      </span>
                                    )}
                                  </CommandItem>
                                ))}
                              </CommandGroup>
                            )}
                          </CommandList>
                        </Command>
                      </PopoverContent>
                    </Popover>
                    {form.formState.errors.customer_iid && (
                      <p id={errorId('customer_iid')} className="text-sm text-destructive mt-1">
                        {form.formState.errors.customer_iid.message}
                      </p>
                    )}
                  </div>

                  {/* Contact details from the source reservation */}
                  {reservationContact && (
                    <div className="border border-dashed rounded-lg p-4">
                      <p className="text-xs font-semibold uppercase tracking-wide text-muted-foreground mb-1">
                        Aus der Reservierung
                      </p>
                      <p className="font-semibold text-lg">
                        {reservationContact.customer_name || 'Ohne Namen'}
                      </p>
                      <div className="space-y-1 text-sm text-muted-foreground">
                        {reservationContact.customer_email && (
                          <p>{reservationContact.customer_email}</p>
                        )}
                        {reservationContact.customer_phone && (
                          <p>
                            <a
                              href={`tel:${formatPhoneNumberForTel(reservationContact.customer_phone)}`}
                              className="hover:underline font-mono text-base text-foreground"
                              title="Zum Anrufen klicken"
                            >
                              {formatPhoneNumber(reservationContact.customer_phone)}
                            </a>
                          </p>
                        )}
                      </div>
                      <p className="text-xs text-muted-foreground mt-2">
                        Noch nicht als Nutzer:in registriert. Bereits registriert? Oben suchen und auswählen.
                      </p>
                      <Button
                        type="button"
                        variant="secondary"
                        onClick={() => setShowCustomerSheet(true)}
                        className="w-full mt-3"
                      >
                        <UserPlusIcon className="size-4 mr-2" />
                        Als neuen Nutzer anlegen
                      </Button>
                    </div>
                  )}

                  {/* Selected Customer Display */}
                  {selectedCustomer && (
                    <div className="border rounded-lg p-4 bg-muted/50">
                      <div className="flex items-start justify-between">
                        <div className="flex-1">
                          <div className="flex items-baseline gap-2 mb-1">
                            <span className="font-mono text-primary font-semibold text-lg">
                              #{String(selectedCustomer.iid).padStart(4, '0')}
                            </span>
                            <span className="font-semibold text-lg">
                              {selectedCustomer.firstname} {selectedCustomer.lastname}
                            </span>
                          </div>
                          <div className="space-y-1 text-sm text-muted-foreground">
                            {selectedCustomer.email && <p>{selectedCustomer.email}</p>}
                            {selectedCustomer.phone && (
                              <p>
                                <a
                                  href={`tel:${formatPhoneNumberForTel(selectedCustomer.phone)}`}
                                  className="hover:underline font-mono text-base text-foreground"
                                  title="Zum Anrufen klicken"
                                >
                                  {formatPhoneNumber(selectedCustomer.phone)}
                                </a>
                              </p>
                            )}
                            {selectedCustomer.street && (
                              <p>{selectedCustomer.street}, {selectedCustomer.postal_code} {selectedCustomer.city}</p>
                            )}
                          </div>
                        </div>
                      </div>
                    </div>
                  )}
                </div>

                {/* Item Selection */}
                <div className="space-y-4">
                  <div>
                    <Label htmlFor="item">Gegenstände auswählen *</Label>
                    <Popover open={itemSearchOpen} onOpenChange={setItemSearchOpen}>
                      <PopoverTrigger asChild>
                        <Button
                          id="item"
                          variant="outline"
                          role="combobox"
                          aria-expanded={itemSearchOpen}
                          {...errorProps('item_iids')}
                          className="w-full justify-between mt-1"
                        >
                          {selectedItems.length > 0
                            ? `${selectedItems.length} Gegenstand${selectedItems.length > 1 ? 'e' : ''} ausgewählt`
                            : "Gegenstand hinzufügen..."}
                          <ChevronsUpDownIcon className="ml-2 h-4 w-4 shrink-0 opacity-50" />
                        </Button>
                      </PopoverTrigger>
                      <PopoverContent className="w-full p-0" align="start">
                        <Command shouldFilter={false}>
                          <CommandInput
                            placeholder="Gegenstand suchen (Name, Nr, Marke)..."
                            value={itemSearch}
                            onValueChange={setItemSearch}
                          />
                          <CommandList>
                            {isSearchingItems ? (
                              <div className="py-6 text-center text-sm">Suche...</div>
                            ) : itemResults.length === 0 && itemSearch.length >= 2 ? (
                              <CommandEmpty>Kein Gegenstand gefunden.</CommandEmpty>
                            ) : itemResults.length === 0 ? (
                              <div className="py-6 text-center text-sm text-muted-foreground">
                                Tippen Sie, um zu suchen...
                              </div>
                            ) : (
                              <CommandGroup>
                                {itemResults.map((item) => (
                                  <CommandItem
                                    key={item.id}
                                    value={item.id}
                                    onSelect={() => handleItemSelect(item)}
                                    className="group"
                                  >
                                    <CheckIcon
                                      className={cn(
                                        "mr-2 h-4 w-4 group-aria-selected:text-white",
                                        selectedItems.some(i => i.id === item.id) ? "opacity-100" : "opacity-0"
                                      )}
                                    />
                                    {/* Thumbnail so staff can tell similar items apart */}
                                    <div className="mr-2 w-10 h-10 shrink-0 overflow-hidden border border-border bg-muted">
                                      {item.images && item.images.length > 0 && (
                                        <img
                                          src={pb.files.getURL(item, item.images[0], { thumb: '40x40f' })}
                                          alt=""
                                          className="w-full h-full object-cover"
                                          loading="lazy"
                                          decoding="async"
                                          width={40}
                                          height={40}
                                        />
                                      )}
                                    </div>
                                    <span className="mr-2">
                                      <FormattedId id={item.iid} size="md" />
                                    </span>
                                    <span className="flex-1 group-aria-selected:text-white">{item.name}</span>
                                    <span className="text-muted-foreground text-xs ml-2 group-aria-selected:text-white">
                                      {formatCurrency(item.deposit)}
                                    </span>
                                  </CommandItem>
                                ))}
                              </CommandGroup>
                            )}
                          </CommandList>
                        </Command>
                      </PopoverContent>
                    </Popover>
                    {form.formState.errors.item_iids && (
                      <p id={errorId('item_iids')} className="text-sm text-destructive mt-1">
                        {form.formState.errors.item_iids.message}
                      </p>
                    )}
                  </div>

                  {/* Selected Items Display */}
                  {selectedItems.length > 0 && (
                    <div className="space-y-2">
                      {selectedItems.map((item) => {
                        const copyCount = getCopyCount(instanceData, item.id);
                        const returnedCount = !isNewRental ? getReturnedCopyCount(currentRental?.returned_items, item.id) : 0;
                        const remainingCount = copyCount - returnedCount;
                        const hasReturns = returnedCount > 0;
                        const isFullyReturned = returnedCount > 0 && returnedCount === copyCount;
                        const availability = itemAvailability.get(item.id);
                        const totalCopies = item.copies || 1;
                        const hasMultipleCopies = totalCopies > 1;
                        const depositPerCopy = item.deposit || 0;
                        const totalDeposit = depositPerCopy * copyCount;

                        return (
                          <div
                            key={item.id}
                            className={cn(
                              "border rounded-lg p-3 bg-muted/50",
                              isFullyReturned && "opacity-60 bg-muted"
                            )}
                          >
                            <div className="flex items-start justify-between gap-3">
                              <div className="flex-1 min-w-0">
                                <div className="flex items-baseline gap-2 mb-1">
                                  <FormattedId id={item.iid} size="md" className="mr-2" />
                                  <span className="font-semibold truncate">{item.name}</span>
                                </div>
                                <div className="flex gap-3 text-xs text-muted-foreground">
                                  {item.brand && <span>Marke: {item.brand}</span>}
                                  {item.model && <span>Modell: {item.model}</span>}
                                </div>
                              </div>
                              {/* Thumbnail so staff can check they picked the right item */}
                              <div className="w-10 h-10 shrink-0 overflow-hidden border border-border bg-muted">
                                {item.images && item.images.length > 0 && (
                                  <img
                                    src={pb.files.getURL(item, item.images[0], { thumb: '40x40f' })}
                                    alt=""
                                    className="w-full h-full object-cover"
                                    loading="lazy"
                                    decoding="async"
                                    width={40}
                                    height={40}
                                  />
                                )}
                              </div>
                              <Button
                                type="button"
                                variant="ghost"
                                size="sm"
                                onClick={() => handleItemRemove(item.id)}
                                className="shrink-0 h-8 w-8 p-0"
                                title="Entfernen"
                              >
                                <XIcon className="h-4 w-4" />
                              </Button>
                            </div>

                            {/* Copy count selector for items with multiple copies */}
                            {hasMultipleCopies && (
                              <div className="mt-3 pt-3 border-t flex items-center justify-between gap-4">
                                <div className="flex items-center gap-3">
                                  <Label className="text-xs text-muted-foreground">Anzahl:</Label>
                                  <div className="flex items-center gap-2">
                                    <Button
                                      type="button"
                                      variant="outline"
                                      size="sm"
                                      onClick={() => handleCopyCountChange(item.id, Math.max(1, copyCount - 1))}
                                      disabled={copyCount <= 1}
                                      className="h-7 w-7 p-0"
                                      title="Weniger"
                                    >
                                      <MinusIcon className="h-3 w-3" />
                                    </Button>
                                    <span className="font-mono font-semibold text-sm w-8 text-center">
                                      {copyCount}
                                    </span>
                                    <Button
                                      type="button"
                                      variant="outline"
                                      size="sm"
                                      onClick={() => handleCopyCountChange(item.id, copyCount + 1)}
                                      disabled={availability ? copyCount >= availability.availableCopies : false}
                                      className="h-7 w-7 p-0"
                                      title="Mehr"
                                    >
                                      <PlusIcon className="h-3 w-3" />
                                    </Button>
                                  </div>
                                  <span className="text-xs text-muted-foreground">
                                    {availability
                                      ? `(${availability.availableCopies} von ${availability.totalCopies} verfügbar)`
                                      : `(${totalCopies} Exemplare)`
                                    }
                                  </span>
                                </div>
                                <div className="text-sm font-medium">
                                  {copyCount > 1 && (
                                    <span className="text-muted-foreground text-xs mr-2">
                                      {formatCurrency(depositPerCopy)} × {copyCount} =
                                    </span>
                                  )}
                                  <span className="text-foreground">
                                    {formatCurrency(totalDeposit)}
                                  </span>
                                </div>
                              </div>
                            )}

                            {/* Single copy items just show deposit */}
                            {!hasMultipleCopies && (
                              <div className="mt-2 text-sm font-medium text-foreground">
                                {formatCurrency(depositPerCopy)}
                              </div>
                            )}

                            {/* Return status badge */}
                            {hasReturns && (
                              <div className="mt-2 pt-2 border-t">
                                <Badge variant="outline" className="text-green-700 border-green-700 dark:text-green-400 dark:border-green-400">
                                  {returnedCount}/{copyCount} zurückgegeben
                                  {remainingCount > 0 && ` • ${remainingCount} noch aus`}
                                </Badge>
                              </div>
                            )}
                          </div>
                        );
                      })}
                      {selectedItems.length > 1 && (
                        <div className="pt-3 border-t-2 border-primary">
                          <div className="flex items-center justify-between bg-primary/10 rounded-lg p-4">
                            {(() => {
                              const totalDeposit = selectedItems.reduce((sum, i) => {
                                const copies = getCopyCount(instanceData, i.id);
                                return sum + ((i.deposit || 0) * copies);
                              }, 0);

                              const remainingDeposit = !isNewRental
                                ? selectedItems.reduce((sum, i) => {
                                    const copies = getCopyCount(instanceData, i.id);
                                    const returned = getReturnedCopyCount(currentRental?.returned_items, i.id);
                                    const stillOut = copies - returned;
                                    return sum + ((i.deposit || 0) * stillOut);
                                  }, 0)
                                : totalDeposit;

                              const hasPartialReturns = !isNewRental && totalDeposit !== remainingDeposit && remainingDeposit > 0;

                              return (
                                <>
                                  <span className="text-lg font-semibold text-primary">
                                    {hasPartialReturns ? (
                                      <>
                                        <span className="line-through opacity-60 mr-2">
                                          {formatCurrency(totalDeposit)}
                                        </span>
                                        Verbleibendes Pfand:
                                      </>
                                    ) : (
                                      'Gesamt Pfand:'
                                    )}
                                  </span>
                                  <span className="text-3xl font-bold text-primary">
                                    {formatCurrency(hasPartialReturns ? remainingDeposit : totalDeposit)}
                                  </span>
                                </>
                              );
                            })()}
                          </div>
                        </div>
                      )}
                    </div>
                  )}
                </div>
              </div>
            </section>

            {/* Dates */}
            <section className="space-y-4">
              <div className="border-b pb-2 mb-4">
                <h3 className="font-semibold text-lg">Zeitraum</h3>
              </div>
              <div className="grid grid-cols-2 gap-4">
                {/* Rented On */}
                <div>
                  <Label htmlFor="rented_on">Ausgeliehen am *</Label>
                  <div className="flex gap-2 mt-1">
                    <div className="relative flex-1">
                      <Input
                        id="rented_on"
                        {...errorProps('rented_on')}
                        value={rentedOn && stringToDate(rentedOn) ? formatDateDisplay(stringToDate(rentedOn)) : ''}
                        placeholder="Tag auswählen..."
                        className="bg-background pr-10 cursor-pointer"
                        readOnly
                        onClick={() => setRentedOnPickerOpen(true)}
                      />
                      <Popover open={rentedOnPickerOpen} onOpenChange={setRentedOnPickerOpen}>
                        <PopoverTrigger asChild>
                          <Button
                            type="button"
                            variant="ghost"
                            className="absolute top-1/2 right-2 size-6 -translate-y-1/2"
                          >
                            <CalendarIcon className="size-3.5" />
                            <span className="sr-only">Datum auswählen</span>
                          </Button>
                        </PopoverTrigger>
                        <PopoverContent
                          className="w-auto overflow-hidden p-0"
                          align="end"
                          alignOffset={-8}
                          sideOffset={10}
                        >
                          <Calendar
                            mode="single"
                            selected={stringToDate(rentedOn)}
                            captionLayout="dropdown"
                            startMonth={new Date(2020, 0)}
                            endMonth={new Date(2030, 11)}
                            onSelect={(date) => {
                              setValue('rented_on', dateToString(date), { shouldDirty: true });
                              setRentedOnPickerOpen(false);
                            }}
                          />
                        </PopoverContent>
                      </Popover>
                    </div>
                    <Button
                      type="button"
                      variant="outline"
                      size="sm"
                      onClick={setRentedOnToday}
                      className="shrink-0"
                      title="Heute"
                    >
                      Heute
                    </Button>
                  </div>
                  {form.formState.errors.rented_on && (
                    <p id={errorId('rented_on')} className="text-sm text-destructive mt-1">
                      {form.formState.errors.rented_on.message}
                    </p>
                  )}
                </div>

                {/* Expected On */}
                <div>
                  <Label htmlFor="expected_on">Zurückerwartet am *</Label>
                  <div className="flex gap-2 mt-1">
                    <div className="relative flex-1">
                      <Input
                        id="expected_on"
                        {...errorProps('expected_on')}
                        value={expectedOn && stringToDate(expectedOn) ? formatDateDisplay(stringToDate(expectedOn)) : ''}
                        placeholder="Tag auswählen..."
                        className="bg-background pr-10 cursor-pointer"
                        readOnly
                        onClick={() => setExpectedOnPickerOpen(true)}
                      />
                      <Popover open={expectedOnPickerOpen} onOpenChange={setExpectedOnPickerOpen}>
                        <PopoverTrigger asChild>
                          <Button
                            type="button"
                            variant="ghost"
                            className="absolute top-1/2 right-2 size-6 -translate-y-1/2"
                          >
                            <CalendarIcon className="size-3.5" />
                            <span className="sr-only">Datum auswählen</span>
                          </Button>
                        </PopoverTrigger>
                        <PopoverContent
                          className="w-auto overflow-hidden p-0"
                          align="end"
                          alignOffset={-8}
                          sideOffset={10}
                        >
                          <Calendar
                            mode="single"
                            selected={stringToDate(expectedOn)}
                            captionLayout="dropdown"
                            startMonth={new Date(2020, 0)}
                            endMonth={new Date(2030, 11)}
                            onSelect={(date) => {
                              setValue('expected_on', dateToString(date), { shouldDirty: true });
                              setExpectedOnPickerOpen(false);
                            }}
                          />
                        </PopoverContent>
                      </Popover>
                    </div>
                    <div className="flex gap-1 shrink-0">
                      <Button
                        type="button"
                        variant="outline"
                        size="sm"
                        onClick={() => setExpectedOn(1)}
                        title="1 Woche"
                      >
                        1W
                      </Button>
                      <Button
                        type="button"
                        variant="outline"
                        size="sm"
                        onClick={() => setExpectedOn(2)}
                        title="2 Wochen"
                      >
                        2W
                      </Button>
                      <Button
                        type="button"
                        variant="outline"
                        size="sm"
                        onClick={() => setExpectedOn(3)}
                        title="3 Wochen"
                      >
                        3W
                      </Button>
                    </div>
                  </div>
                  {form.formState.errors.expected_on && (
                    <p id={errorId('expected_on')} className="text-sm text-destructive mt-1">
                      {form.formState.errors.expected_on.message}
                    </p>
                  )}
                </div>

                {/* Extended On */}
                {!isNewRental && (
                  <div>
                    <Label htmlFor="extended_on">Verlängert am</Label>
                    <div className="flex gap-2 mt-1">
                      <div className="relative flex-1">
                        <Input
                          id="extended_on"
                          value={extendedOn && stringToDate(extendedOn) ? formatDateDisplay(stringToDate(extendedOn)) : ''}
                          placeholder="Tag auswählen..."
                          className="bg-background pr-10 cursor-pointer"
                          readOnly
                          onClick={() => setExtendedOnPickerOpen(true)}
                        />
                        <Popover open={extendedOnPickerOpen} onOpenChange={setExtendedOnPickerOpen}>
                          <PopoverTrigger asChild>
                            <Button
                              type="button"
                              variant="ghost"
                              className="absolute top-1/2 right-2 size-6 -translate-y-1/2"
                            >
                              <CalendarIcon className="size-3.5" />
                              <span className="sr-only">Datum auswählen</span>
                            </Button>
                          </PopoverTrigger>
                          <PopoverContent
                            className="w-auto overflow-hidden p-0"
                            align="end"
                            alignOffset={-8}
                            sideOffset={10}
                          >
                            <Calendar
                              mode="single"
                              selected={stringToDate(extendedOn)}
                              captionLayout="dropdown"
                              startMonth={new Date(2020, 0)}
                              endMonth={new Date(2030, 11)}
                              onSelect={(date) => {
                                setValue('extended_on', dateToString(date), { shouldDirty: true });
                                setExtendedOnPickerOpen(false);
                              }}
                            />
                          </PopoverContent>
                        </Popover>
                      </div>
                      <Button
                        type="button"
                        variant="outline"
                        size="sm"
                        onClick={() => setValue('extended_on', dateToLocalString(new Date()), { shouldDirty: true })}
                        className="shrink-0"
                        title="Heute"
                      >
                        Heute
                      </Button>
                    </div>
                  </div>
                )}

                {/* Returned On */}
                {!isNewRental && (
                  <div>
                    <Label htmlFor="returned_on">Zurückgegeben am</Label>
                    <div className="flex gap-2 mt-1">
                      <div className="relative flex-1">
                        <Input
                          id="returned_on"
                          value={returnedOn && stringToDate(returnedOn) ? formatDateDisplay(stringToDate(returnedOn)) : ''}
                          placeholder="Tag auswählen..."
                          className="bg-background pr-10 cursor-pointer"
                          readOnly
                          onClick={() => setReturnedOnPickerOpen(true)}
                        />
                        <Popover open={returnedOnPickerOpen} onOpenChange={setReturnedOnPickerOpen}>
                          <PopoverTrigger asChild>
                            <Button
                              type="button"
                              variant="ghost"
                              className="absolute top-1/2 right-2 size-6 -translate-y-1/2"
                            >
                              <CalendarIcon className="size-3.5" />
                              <span className="sr-only">Datum auswählen</span>
                            </Button>
                          </PopoverTrigger>
                          <PopoverContent
                            className="w-auto overflow-hidden p-0"
                            align="end"
                            alignOffset={-8}
                            sideOffset={10}
                          >
                            <Calendar
                              mode="single"
                              selected={stringToDate(returnedOn)}
                              captionLayout="dropdown"
                              startMonth={new Date(2020, 0)}
                              endMonth={new Date(2030, 11)}
                              onSelect={(date) => {
                                setValue('returned_on', dateToString(date), { shouldDirty: true });
                                setReturnedOnPickerOpen(false);
                              }}
                            />
                          </PopoverContent>
                        </Popover>
                      </div>
                      <Button
                        type="button"
                        variant="outline"
                        size="sm"
                        onClick={setReturnedOnToday}
                        className="shrink-0"
                        title="Heute zurückgegeben"
                      >
                        Heute
                      </Button>
                    </div>
                  </div>
                )}
              </div>
            </section>

            {/* Financial */}
            <section className="space-y-4">
              <div className="border-b pb-2 mb-4">
                <h3 className="font-semibold text-lg">Pfand</h3>
              </div>
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <Label htmlFor="deposit">Pfand gegeben (€) *</Label>
                  <Input
                    id="deposit"
                    type="number"
                    step="0.01"
                    {...form.register('deposit', { valueAsNumber: true })}
                    {...errorProps('deposit')}
                    className="mt-1"
                  />
                  {form.formState.errors.deposit && (
                    <p id={errorId('deposit')} className="text-sm text-destructive mt-1">
                      {form.formState.errors.deposit.message}
                    </p>
                  )}
                </div>

                {!isNewRental && (
                  <div>
                    <Label htmlFor="deposit_back">Pfand zurückgegeben (€) *</Label>
                    <Input
                      id="deposit_back"
                      type="number"
                      step="0.01"
                      {...form.register('deposit_back', { valueAsNumber: true })}
                      {...errorProps('deposit_back')}
                      className="mt-1"
                    />
                    {form.formState.errors.deposit_back && (
                      <p id={errorId('deposit_back')} className="text-sm text-destructive mt-1">
                        {form.formState.errors.deposit_back.message}
                      </p>
                    )}
                  </div>
                )}
              </div>
            </section>

            {/* Additional Information */}
            <section className="space-y-4">
              <div className="border-b pb-2 mb-4">
                <h3 className="font-semibold text-lg">Mitarbeiter</h3>
              </div>
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <Label htmlFor="employee">Ausgabe *</Label>
                  <Input
                    id="employee"
                    {...form.register('employee')}
                    {...errorProps('employee')}
                    className="mt-1"
                  />
                  {form.formState.errors.employee && (
                    <p id={errorId('employee')} className="text-sm text-destructive mt-1">
                      {form.formState.errors.employee.message}
                    </p>
                  )}
                </div>

                {!isNewRental && (
                  <div>
                    <Label htmlFor="employee_back">Rücknahme</Label>
                    <Input
                      id="employee_back"
                      {...form.register('employee_back')}
                      className="mt-1"
                    />
                  </div>
                )}

                <div className="col-span-2">
                  <Label htmlFor="remark">Bemerkung</Label>
                  <Textarea
                    id="remark"
                    {...form.register('remark')}
                    className="mt-1"
                    rows={3}
                  />
                </div>
              </div>
            </section>
          </form>

          <SheetFooter className="border-t pt-6 pb-6 px-6 shrink-0 bg-background">
            <div className="flex justify-between w-full gap-4">
              <div className="flex gap-2">
                <Button
                  type="button"
                  variant="outline"
                  onClick={handleCancel}
                  disabled={isLoading}
                  size="lg"
                  className="w-10 h-10 p-0"
                  title="Abbrechen"
                  aria-label="Abbrechen"
                >
                  <XIcon className="size-5" />
                </Button>
                {!isNewRental && (
                  <Button
                    type="button"
                    variant="destructive"
                    onClick={() => setShowDeleteDialog(true)}
                    disabled={isLoading}
                    size="lg"
                    className="w-10 h-10 p-0"
                    title="Löschen"
                    aria-label="Löschen"
                  >
                    <TrashIcon className="size-5" />
                  </Button>
                )}
                {!isNewRental && selectedCustomer && (
                  <Button
                    type="button"
                    variant="outline"
                    onClick={handlePrint}
                    disabled={isLoading}
                    size="lg"
                    className="w-10 h-10 p-0"
                    title="Drucken"
                    aria-label="Drucken"
                  >
                    <PrinterIcon className="size-5" />
                  </Button>
                )}
              </div>
              <div className="flex gap-3">
                {!isNewRental && !returnedOn && (
                  <>
                    <Button
                      type="button"
                      variant="outline"
                      className="min-w-[140px] border-green-700 text-green-700 hover:bg-green-50 dark:border-green-400 dark:text-green-400 dark:hover:bg-green-950/30"
                      onClick={() => setShowPartialReturnDialog(true)}
                      disabled={isLoading}
                      size="lg"
                    >
                      <Blocks className="size-5 mr-2" />
                      Teilrückgabe
                    </Button>
                    <Button
                      type="button"
                      variant="default"
                      className="bg-green-700 hover:bg-green-800 text-white min-w-[140px]"
                      onClick={handleReturn}
                      disabled={isLoading}
                      size="lg"
                    >
                      <Grid2x2Check className="size-5 mr-2" />
                      Alles zurückgeben
                    </Button>
                  </>
                )}
                <Button
                  type="submit"
                  onClick={form.handleSubmit(handleSave)}
                  disabled={isLoading}
                  size="lg"
                  className="min-w-[120px]"
                >
                  <SaveIcon className="size-5 mr-2" />
                  {isLoading ? 'Speichern...' : 'Speichern'}
                </Button>
              </div>
            </div>
          </SheetFooter>
        </SheetContent>
      </Sheet>

      {/* Cancel Confirmation Dialog */}
      <Dialog open={showCancelDialog} onOpenChange={setShowCancelDialog}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Änderungen verwerfen?</DialogTitle>
            <DialogDescription>
              Sie haben ungespeicherte Änderungen. Möchten Sie diese wirklich verwerfen?
            </DialogDescription>
          </DialogHeader>
          <DialogFooter>
            <Button variant="outline" onClick={() => setShowCancelDialog(false)}>
              Zurück
            </Button>
            <Button variant="destructive" onClick={handleConfirmCancel}>
              Verwerfen
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      {/* Delete Confirmation Dialog */}
      <Dialog open={showDeleteDialog} onOpenChange={setShowDeleteDialog}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Leihvorgang löschen?</DialogTitle>
            <DialogDescription>
              Möchten Sie diesen Leihvorgang wirklich löschen? Diese Aktion kann nicht rückgängig gemacht werden.
            </DialogDescription>
          </DialogHeader>
          <DialogFooter>
            <Button variant="outline" onClick={() => setShowDeleteDialog(false)}>
              Abbrechen
            </Button>
            <Button variant="destructive" onClick={handleDelete} disabled={isLoading}>
              Löschen
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      {/* Partial Return Dialog */}
      <Dialog open={showPartialReturnDialog} onOpenChange={setShowPartialReturnDialog}>
        <DialogContent className="max-w-2xl max-h-[80vh] overflow-y-auto">
          <DialogHeader>
            <DialogTitle>Teilrückgabe</DialogTitle>
            <DialogDescription>
              Wählen Sie die Gegenstände aus, die zurückgegeben werden
            </DialogDescription>
          </DialogHeader>

          <div className="space-y-4 py-4">
            {/* Item selection list */}
            {selectedItems.map((item) => {
              const requestedCopies = getCopyCount(instanceData, item.id);
              const alreadyReturned = getReturnedCopyCount(currentRental?.returned_items, item.id);
              const remainingCopies = requestedCopies - alreadyReturned;
              const selectedCount = itemsToReturn[item.id] || 0;
              const depositPerCopy = item.deposit || 0;

              if (remainingCopies === 0) return null; // Skip fully returned items

              return (
                <div key={item.id} className="border rounded-lg p-4">
                  {/* Checkbox + Item display */}
                  <div className="flex items-start justify-between">
                    <div className="flex-1">
                      <div className="flex items-center gap-2 mb-2">
                        <Checkbox
                          id={`partial-return-${item.id}`}
                          aria-describedby={`partial-return-${item.id}-status`}
                          checked={selectedCount > 0}
                          onCheckedChange={(checked) => {
                            if (checked) {
                              setItemsToReturn((prev) => ({ ...prev, [item.id]: remainingCopies }));
                            } else {
                              setItemsToReturn((prev) => {
                                const rest = { ...prev };
                                delete rest[item.id];
                                return rest;
                              });
                            }
                          }}
                        />
                        <label htmlFor={`partial-return-${item.id}`} className="flex items-center gap-2 cursor-pointer">
                          <FormattedId id={item.iid} size="md" className="mr-2" />
                          <span className="font-semibold">{item.name}</span>
                        </label>
                      </div>

                      <div id={`partial-return-${item.id}-status`} className="text-sm text-muted-foreground ml-6">
                        {remainingCopies} von {requestedCopies} noch ausstehend
                        {alreadyReturned > 0 && ` (${alreadyReturned} bereits zurück)`}
                        {depositPerCopy > 0 && ` • ${formatCurrency(depositPerCopy)} Pfand/Stück`}
                      </div>

                      {/* Copy counter for multi-copy items */}
                      {remainingCopies > 1 && selectedCount > 0 && (
                        <div className="flex items-center gap-2 ml-6 mt-2">
                          <Label className="text-xs">Anzahl:</Label>
                          <Button
                            variant="outline"
                            size="sm"
                            onClick={() =>
                              setItemsToReturn((prev) => ({
                                ...prev,
                                [item.id]: Math.max(1, selectedCount - 1),
                              }))
                            }
                            disabled={selectedCount <= 1}
                            aria-label={`Anzahl für ${item.name} verringern`}
                          >
                            <MinusIcon className="h-3 w-3" />
                          </Button>
                          <span className="font-mono font-semibold w-8 text-center">
                            {selectedCount}
                          </span>
                          <Button
                            variant="outline"
                            size="sm"
                            onClick={() =>
                              setItemsToReturn((prev) => ({
                                ...prev,
                                [item.id]: Math.min(remainingCopies, selectedCount + 1),
                              }))
                            }
                            disabled={selectedCount >= remainingCopies}
                            aria-label={`Anzahl für ${item.name} erhöhen`}
                          >
                            <PlusIcon className="h-3 w-3" />
                          </Button>
                        </div>
                      )}
                    </div>
                  </div>
                </div>
              );
            })}

            {/* Manual deposit entry */}
            <div className="border-t pt-4">
              <Label htmlFor="partial_deposit_back">Pfand zurückgeben (€)</Label>
              <Input
                id="partial_deposit_back"
                type="number"
                step="0.01"
                value={partialReturnDeposit}
                onChange={(e) => setPartialReturnDeposit(parseFloat(e.target.value) || 0)}
                className="mt-1"
                placeholder="Betrag eingeben"
              />
              <p className="text-xs text-muted-foreground mt-1">
                Bitte geben Sie den Betrag manuell ein
              </p>
            </div>
          </div>

          <DialogFooter>
            <Button
              variant="outline"
              onClick={() => {
                setShowPartialReturnDialog(false);
                setItemsToReturn({});
                setPartialReturnDeposit(0);
              }}
            >
              Abbrechen
            </Button>
            <Button
              onClick={handlePartialReturn}
              disabled={Object.keys(itemsToReturn).length === 0 || isLoading}
            >
              Teilrückgabe durchführen
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      {/* Customer Detail Sheet for registering the reservation's customer */}
      {sourceReservation && (
        <CustomerDetailSheet
          customer={customerDraftFromContact(sourceReservation) as Customer}
          open={showCustomerSheet}
          onOpenChange={setShowCustomerSheet}
          onSave={handleCustomerCreated}
        />
      )}
    </>
  );
}
