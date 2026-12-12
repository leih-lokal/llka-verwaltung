/**
 * Reservation Detail Sheet Component
 * Displays and edits reservation information (edit mode by default)
 */

"use client";

import { useState, useEffect, useRef } from "react";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { z } from "zod";
import { toast } from "sonner";
import {
  SaveIcon,
  XIcon,
  CheckIcon,
  ChevronsUpDownIcon,
  PlusIcon,
  Trash2Icon,
  ArrowRightIcon,
  UserPlusIcon,
  CalendarIcon,
} from "lucide-react";
import {
  Sheet,
  SheetContent,
  SheetHeader,
  SheetTitle,
  SheetFooter,
} from "@/components/ui/sheet";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from "@/components/ui/popover";
import {
  Command,
  CommandEmpty,
  CommandGroup,
  CommandInput,
  CommandItem,
  CommandList,
} from "@/components/ui/command";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Badge } from "@/components/ui/badge";
import { Calendar } from "@/components/ui/calendar";
import { collections, pb } from "@/lib/pocketbase/client";
import { buildCustomerSearchFilter } from "@/lib/filters/filter-utils";
import { formatDate, formatCurrency, formatPhoneNumber, isValidPhoneNumber } from "@/lib/utils/formatting";
import { cn } from "@/lib/utils";
import type { Reservation, ReservationExpanded, Customer, Item } from "@/types";
import { customerDraftFromContact } from "@/lib/utils/customer-draft";
import { CustomerDetailSheet } from "./customer-detail-sheet";
import { FormHelpPanel } from "./form-help-panel";
import { DOCUMENTATION } from "@/lib/constants/documentation";
import { useHelpCollapsed } from "@/hooks/use-help-collapsed";
import { FormattedId } from "@/components/ui/formatted-id";
import { format, parse } from "date-fns";

// Local-time helpers for datetime-local inputs — keep UTC conversion at DB boundaries only
const toLocalInput = (d: Date) => format(d, "yyyy-MM-dd'T'HH:mm");
const fromLocalInput = (s: string) =>
  parse(s, "yyyy-MM-dd'T'HH:mm", new Date());

// Validation schema
const reservationSchema = z.object({
  customer_iid: z.number().optional(),
  customer_name: z.string().optional(),
  customer_phone: z
    .string()
    .optional()
    .refine((val) => isValidPhoneNumber(val ?? ""), { message: "Ungültige Telefonnummer" }),
  customer_email: z
    .string()
    .email("Ungültige E-Mail-Adresse")
    .optional()
    .or(z.literal("")),
  is_new_customer: z.boolean(),
  item_ids: z
    .array(z.string())
    .min(1, "Mindestens ein Artikel ist erforderlich"),
  pickup: z.string(),
  comments: z.string().optional(),
  done: z.boolean(),
  on_premises: z.boolean(),
});

type ReservationFormValues = z.infer<typeof reservationSchema>;

interface ReservationDetailSheetProps {
  reservation: ReservationExpanded | null;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onSave?: (reservation: Reservation) => void;
  onConvertToRental?: (reservation: ReservationExpanded) => void;
}

export function ReservationDetailSheet({
  reservation,
  open,
  onOpenChange,
  onSave,
  onConvertToRental,
}: ReservationDetailSheetProps) {
  const [isLoading, setIsLoading] = useState(false);
  // Synchronous double-submit guard for handleSave (Enter in a field submits
  // the form even while the save button is disabled).
  const isSavingRef = useRef(false);
  const [showCancelDialog, setShowCancelDialog] = useState(false);
  const [showDeleteDialog, setShowDeleteDialog] = useState(false);
  const [showCustomerSheet, setShowCustomerSheet] = useState(false);
  const { isCollapsed: isHelpCollapsed, toggle: toggleHelp } =
    useHelpCollapsed();
  const [newCustomerData, setNewCustomerData] =
    useState<Partial<Customer> | null>(null);

  // Customer search state
  const [customerSearch, setCustomerSearch] = useState("");
  const [customerResults, setCustomerResults] = useState<Customer[]>([]);
  const [selectedCustomer, setSelectedCustomer] = useState<Customer | null>(
    null,
  );
  const [customerSearchOpen, setCustomerSearchOpen] = useState(false);
  const [isSearchingCustomers, setIsSearchingCustomers] = useState(false);

  // Item search state
  const [itemSearch, setItemSearch] = useState("");
  const [itemResults, setItemResults] = useState<Item[]>([]);
  const [selectedItems, setSelectedItems] = useState<Item[]>([]);
  const [itemSearchOpen, setItemSearchOpen] = useState(false);
  const [isSearchingItems, setIsSearchingItems] = useState(false);

  // Date picker state
  const [pickupDatePickerOpen, setPickupDatePickerOpen] = useState(false);

  const isNewReservation = !reservation?.id;

  const form = useForm<ReservationFormValues>({
    resolver: zodResolver(reservationSchema),
    defaultValues: {
      customer_iid: undefined,
      customer_name: "",
      customer_phone: "",
      customer_email: "",
      is_new_customer: false,
      item_ids: [],
      pickup: toLocalInput(new Date()), // YYYY-MM-DDTHH:mm (local time)
      comments: "",
      done: false,
      on_premises: false,
    },
  });

  const {
    formState: { isDirty },
    watch,
    setValue,
  } = form;
  const isNewCustomer = watch("is_new_customer");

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
        const sortBy = /^\d+$/.test(customerSearch) ? "iid" : "lastname,firstname";

        const result = await collections.customers().getList<Customer>(1, 20, {
          filter,
          sort: sortBy,
        });

        setCustomerResults(result.items);
      } catch (err) {
        console.error("Error searching customers:", err);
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

        // Only show items that are available (instock only, not reserved) and not protected
        const filter = `(${filters.join(" || ")}) && status='instock' && is_protected=false`;

        const result = await collections.items().getList<Item>(1, 20, {
          filter,
          sort: "name",
        });

        setItemResults(result.items);
      } catch (err) {
        console.error("Error searching items:", err);
      } finally {
        setIsSearchingItems(false);
      }
    };

    const timer = setTimeout(searchItems, 300);
    return () => clearTimeout(timer);
  }, [itemSearch]);

  // Auto-fill customer name when selecting existing customer
  useEffect(() => {
    if (!isNewCustomer && selectedCustomer) {
      form.setValue(
        "customer_name",
        `${selectedCustomer.firstname} ${selectedCustomer.lastname}`,
      );
      form.setValue("customer_phone", formatPhoneNumber(selectedCustomer.phone || ""));
      form.setValue("customer_email", selectedCustomer.email || "");
    }
  }, [selectedCustomer, isNewCustomer, form]);

  // Load reservation data when reservation changes
  useEffect(() => {
    // Set when another reservation is opened (or the sheet closes) before the
    // customer lookup below resolves. Applying that late response would load
    // the previous reservation's customer (and, via auto-fill, its
    // name/phone/email) and form data into this one.
    let cancelled = false;
    const loadReservationData = async () => {
      if (reservation && open) {
        // Fetch customer by iid if it exists
        if (reservation.customer_iid && !reservation.is_new_customer) {
          try {
            const customer = await collections
              .customers()
              .getFirstListItem<Customer>(`iid=${reservation.customer_iid}`);
            if (cancelled) return;
            setSelectedCustomer(customer);
          } catch (err) {
            if (cancelled) return;
            console.error("Error loading customer:", err);
            setSelectedCustomer(null);
          }
        } else {
          setSelectedCustomer(null);
        }

        // Set items if expanded
        if (reservation.expand?.items && reservation.expand.items.length > 0) {
          setSelectedItems(reservation.expand.items);
        } else {
          setSelectedItems([]);
        }

        form.reset({
          customer_iid: reservation.customer_iid || undefined,
          customer_name: reservation.customer_name,
          customer_phone: formatPhoneNumber(reservation.customer_phone || ""),
          customer_email: reservation.customer_email || "",
          is_new_customer: reservation.is_new_customer,
          item_ids: reservation.items,
          pickup: toLocalInput(new Date(reservation.pickup)), // UTC ISO → local datetime-local
          comments: reservation.comments || "",
          done: reservation.done,
          on_premises: reservation.on_premises,
        });
      } else if (isNewReservation && open) {
        // Reset for new reservation
        setSelectedCustomer(null);
        setSelectedItems([]);

        form.reset({
          customer_iid: undefined,
          customer_name: "",
          customer_phone: "",
          customer_email: "",
          is_new_customer: false,
          item_ids: [],
          pickup: toLocalInput(new Date()),
          comments: "",
          done: false,
          on_premises: false,
        });
      }
    };

    loadReservationData();
    return () => {
      cancelled = true;
    };
  }, [reservation, isNewReservation, form, open]);

  // Id of a field's validation message, and the aria props linking the
  // field to it while it is shown
  const errorId = (field: keyof ReservationFormValues) => `reservation-${field}-error`;
  const errorProps = (field: keyof ReservationFormValues) => {
    const invalid = !!form.formState.errors[field];
    return {
      "aria-invalid": invalid || undefined,
      "aria-describedby": invalid ? errorId(field) : undefined,
    };
  };

  // Validates and stores the form. Returns the saved record, or null when
  // nothing was saved (validation toast or error toast already shown).
  const persistReservation = async (
    data: ReservationFormValues,
  ): Promise<Reservation | null> => {
    if (isSavingRef.current) return null;
    isSavingRef.current = true;
    setIsLoading(true);
    try {
      // Validate that no selected items are protected
      const protectedItems = selectedItems.filter((item) => item.is_protected);
      if (protectedItems.length > 0) {
        const itemNames = protectedItems
          .map((item) => `${item.name} (#${String(item.iid).padStart(4, "0")})`)
          .join(", ");
        toast.error(`Folgende Artikel sind geschützt und können nicht reserviert werden: ${itemNames}`);
        return null;
      }

      // Validate that all selected items are available (instock or reserved)
      const unavailableItems = selectedItems.filter(
        (item) => item.status !== "instock" && item.status !== "reserved",
      );

      if (unavailableItems.length > 0) {
        const itemNames = unavailableItems
          .map((item) => `${item.name} (#${String(item.iid).padStart(4, "0")})`)
          .join(", ");
        toast.error(`Folgende Artikel sind nicht verfügbar: ${itemNames}`);
        return null;
      }

      // Convert datetime-local (local time) → UTC ISO 8601 for DB storage
      const pickupDate = fromLocalInput(data.pickup);
      const pickupISO = pickupDate.toISOString();

      // Cleared optional fields are sent as empty values rather than
      // undefined: PATCH only updates fields present in the body, and JSON
      // drops undefined. customer_iid is a number field, so 0 means "none".
      const formData: Partial<Reservation> = {
        customer_iid: data.is_new_customer ? 0 : (data.customer_iid ?? 0),
        customer_name: data.customer_name,
        customer_phone: formatPhoneNumber(data.customer_phone || ""),
        customer_email: data.customer_email ?? "",
        is_new_customer: data.is_new_customer,
        items: data.item_ids,
        pickup: pickupISO,
        comments: data.comments ?? "",
        done: data.done,
        on_premises: data.on_premises,
      };

      let savedReservation: Reservation;
      if (isNewReservation) {
        savedReservation = await collections
          .reservations()
          .create<Reservation>(formData);
        toast.success("Reservierung erfolgreich erstellt");
      } else if (reservation) {
        savedReservation = await collections
          .reservations()
          .update<Reservation>(reservation.id, formData);
        toast.success("Reservierung erfolgreich aktualisiert");
      } else {
        return null;
      }

      return savedReservation;
    } catch (err) {
      console.error("Error saving reservation:", err);
      toast.error("Fehler beim Speichern der Reservierung");
      return null;
    } finally {
      isSavingRef.current = false;
      setIsLoading(false);
    }
  };

  const handleSave = async (data: ReservationFormValues) => {
    const savedReservation = await persistReservation(data);
    if (!savedReservation) return;
    onSave?.(savedReservation);
    onOpenChange(false);
  };

  // Converting takes what the form shows: unsaved changes (e.g. a customer
  // just created via "Als neuen Nutzer anlegen") are saved first, so neither
  // the rental nor the reservation loses them.
  const handleSaveAndConvert = async (data: ReservationFormValues) => {
    const savedReservation = await persistReservation(data);
    if (!savedReservation) return;
    onSave?.(savedReservation);
    onConvertToRental?.({
      ...savedReservation,
      expand: { items: selectedItems },
    });
  };

  const handleConvert = () => {
    if (!reservation) return;
    if (isDirty) {
      form.handleSubmit(handleSaveAndConvert)();
    } else {
      onConvertToRental?.(reservation);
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

  const handleDelete = async () => {
    if (!reservation?.id) return;
    setIsLoading(true);
    try {
      await collections.reservations().delete(reservation.id);
      toast.success("Reservierung erfolgreich gelöscht");
      setShowDeleteDialog(false);
      onSave?.(reservation);
      onOpenChange(false);
    } catch (err) {
      console.error("Error deleting reservation:", err);
      toast.error("Fehler beim Löschen der Reservierung");
    } finally {
      setIsLoading(false);
    }
  };

  const handleAddItem = (item: Item) => {
    // Check if item is protected
    if (item.is_protected) {
      toast.error("Dieser Artikel ist geschützt und kann nicht reserviert werden");
      return;
    }

    // Check if item is already selected
    if (selectedItems.some((i) => i.id === item.id)) {
      toast.warning("Dieser Artikel wurde bereits hinzugefügt");
      return;
    }

    const newSelectedItems = [...selectedItems, item];
    setSelectedItems(newSelectedItems);
    setValue(
      "item_ids",
      newSelectedItems.map((i) => i.id),
      { shouldDirty: true },
    );
    setItemSearchOpen(false);
    setItemSearch("");
  };

  const handleRemoveItem = (itemId: string) => {
    const newSelectedItems = selectedItems.filter((i) => i.id !== itemId);
    setSelectedItems(newSelectedItems);
    setValue(
      "item_ids",
      newSelectedItems.map((i) => i.id),
      { shouldDirty: true },
    );
  };

  const handleCreateCustomer = () => {
    // Prepare customer data from reservation form
    setNewCustomerData(customerDraftFromContact(form.getValues()));

    setShowCustomerSheet(true);
  };

  const handleCustomerSaved = (savedCustomer: Customer) => {
    // Auto-select the new customer and turn off new customer mode
    setSelectedCustomer(savedCustomer);
    setValue("customer_iid", savedCustomer.iid, { shouldDirty: true });
    setValue("is_new_customer", false, { shouldDirty: true });

    toast.success(
      `Nutzer ${savedCustomer.firstname} ${savedCustomer.lastname} wurde erstellt`,
    );
  };

  return (
    <>
      <Sheet
        open={open}
        onOpenChange={(open) => {
          if (!open && isDirty) {
            setShowCancelDialog(true);
          } else {
            onOpenChange(open);
          }
        }}
      >
        <SheetContent
          className="w-full sm:max-w-4xl flex flex-col overflow-hidden"
          overlayContent={
            <FormHelpPanel
              content={DOCUMENTATION.reservationForm}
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
                    {isNewReservation ? "Neue Reservierung" : "Reservierung"}
                  </SheetTitle>
                </div>
                {!isNewReservation && reservation && (
                  <div className="flex gap-2 text-sm text-muted-foreground">
                    <span>Abholung: {formatDate(reservation.pickup)}</span>
                  </div>
                )}
              </div>
              {reservation && (
                <Badge
                  variant={reservation.done ? "secondary" : "default"}
                  className="shrink-0"
                >
                  {reservation.done ? "Erledigt" : "Offen"}
                </Badge>
              )}
            </div>
          </SheetHeader>

          {/* OTP Display - Prominent Section */}
          {!isNewReservation && reservation?.otp && (
            <div className="mx-6 mb-6 bg-gradient-to-r from-primary/20 to-primary/5 border-2 border-primary/30 rounded-lg p-6 shadow-sm">
              <div className="text-center">
                <p className="text-xs font-semibold text-primary uppercase tracking-wide mb-2">
                  Abholcode
                </p>
                <div className="bg-white rounded-lg px-6 py-4 inline-block shadow-sm">
                  <p className="text-5xl font-bold font-mono tracking-widest text-primary">
                    {reservation.otp}
                  </p>
                </div>
                <p className="text-xs text-primary mt-3">
                  Diesen Code mit der Email des Nutzers vergleichen
                </p>
              </div>
            </div>
          )}

          <div className="flex-1 overflow-y-auto">
            <form
              onSubmit={form.handleSubmit(handleSave)}
              className="space-y-8 px-6"
            >
              {/* New Customer Toggle */}
              <div className="pt-4">
                <Button
                  type="button"
                  variant={isNewCustomer ? "default" : "outline"}
                  onClick={() =>
                    setValue("is_new_customer", !isNewCustomer, {
                      shouldDirty: true,
                    })
                  }
                  className="w-full h-auto py-3"
                >
                  <div className="flex items-center gap-2">
                    <div
                      className={cn(
                        "h-5 w-5 rounded border-2 flex items-center justify-center transition-colors",
                        isNewCustomer
                          ? "bg-primary-foreground border-primary-foreground"
                          : "border-current",
                      )}
                    >
                      {isNewCustomer && (
                        <CheckIcon className="h-3 w-3 text-primary" />
                      )}
                    </div>
                    <span className="text-base font-medium">
                      Neuer Nutzer (noch nicht registriert)
                    </span>
                  </div>
                </Button>
              </div>

              {/* Customer and Items Selection */}
              <section className="space-y-4">
                <div className="border-b pb-2 mb-4">
                  <h3 className="font-semibold text-lg">Nutzer & Artikel</h3>
                </div>
                <div className="grid grid-cols-2 gap-4">
                  {/* Customer Selection */}
                  <div className="space-y-4">
                    {!isNewCustomer && (
                      <div>
                        <Label htmlFor="reservation-customer">Bestehenden Nutzer auswählen</Label>
                        <Popover
                          open={customerSearchOpen}
                          onOpenChange={setCustomerSearchOpen}
                        >
                          <PopoverTrigger asChild>
                            <Button
                              id="reservation-customer"
                              variant="outline"
                              role="combobox"
                              aria-expanded={customerSearchOpen}
                              className="w-full justify-between mt-1"
                            >
                              {selectedCustomer
                                ? `#${String(selectedCustomer.iid).padStart(4, "0")} - ${selectedCustomer.firstname} ${selectedCustomer.lastname}`
                                : "Nutzer auswählen..."}
                              <ChevronsUpDownIcon className="ml-2 h-4 w-4 shrink-0 opacity-50" />
                            </Button>
                          </PopoverTrigger>
                          <PopoverContent className="w-full p-0" align="start">
                            <Command shouldFilter={false}>
                              <CommandInput
                                placeholder="Nutzer suchen (Name, Nr)..."
                                value={customerSearch}
                                onValueChange={setCustomerSearch}
                              />
                              <CommandList>
                                {isSearchingCustomers ? (
                                  <div className="py-6 text-center text-sm">
                                    Suche...
                                  </div>
                                ) : customerResults.length === 0 &&
                                  customerSearch.length >= 2 ? (
                                  <CommandEmpty>
                                    Kein/e Nutzer:in gefunden.
                                  </CommandEmpty>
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
                                        onSelect={() => {
                                          setSelectedCustomer(customer);
                                          setValue(
                                            "customer_iid",
                                            customer.iid,
                                            { shouldDirty: true },
                                          );
                                          setCustomerSearchOpen(false);
                                          setCustomerSearch("");
                                        }}
                                        className="group"
                                      >
                                        <CheckIcon
                                          className={cn(
                                            "mr-2 h-4 w-4 group-aria-selected:text-white",
                                            selectedCustomer?.id === customer.id
                                              ? "opacity-100"
                                              : "opacity-0",
                                          )}
                                        />
                                        <span className="font-mono text-primary font-semibold mr-2 group-aria-selected:text-white">
                                          #
                                          {String(customer.iid).padStart(
                                            4,
                                            "0",
                                          )}
                                        </span>
                                        <span className="group-aria-selected:text-white">
                                          {customer.firstname}{" "}
                                          {customer.lastname}
                                        </span>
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
                      </div>
                    )}

                    {/* Selected Customer Display */}
                    {selectedCustomer && !isNewCustomer && (
                      <div className="border rounded-lg p-4 bg-muted/50">
                        <div className="flex items-start justify-between">
                          <div className="flex-1">
                            <div className="flex items-baseline gap-2 mb-1">
                              <span className="font-mono text-primary font-semibold text-lg">
                                #{String(selectedCustomer.iid).padStart(4, "0")}
                              </span>
                              <span className="font-semibold text-lg">
                                {selectedCustomer.firstname}{" "}
                                {selectedCustomer.lastname}
                              </span>
                            </div>
                            <div className="space-y-1 text-sm text-muted-foreground">
                              {selectedCustomer.email && (
                                <p>{selectedCustomer.email}</p>
                              )}
                              {selectedCustomer.phone && (
                                <p>{formatPhoneNumber(selectedCustomer.phone)}</p>
                              )}
                              {selectedCustomer.street && (
                                <p>
                                  {selectedCustomer.street},{" "}
                                  {selectedCustomer.postal_code}{" "}
                                  {selectedCustomer.city}
                                </p>
                              )}
                            </div>
                          </div>
                        </div>
                      </div>
                    )}

                    <div>
                      <Label htmlFor="customer_name">Name</Label>
                      <Input
                        id="customer_name"
                        {...form.register("customer_name")}
                        {...errorProps("customer_name")}
                        className="mt-1"
                        readOnly={!isNewCustomer && !!selectedCustomer}
                      />
                      {form.formState.errors.customer_name && (
                        <p id={errorId("customer_name")} className="text-sm text-destructive mt-1">
                          {form.formState.errors.customer_name.message}
                        </p>
                      )}
                    </div>

                    <div className="grid grid-cols-2 gap-4">
                      <div>
                        <Label htmlFor="customer_phone">Telefon</Label>
                        <Input
                          id="customer_phone"
                          {...form.register("customer_phone")}
                          {...errorProps("customer_phone")}
                          className="mt-1"
                          readOnly={!isNewCustomer && !!selectedCustomer}
                        />
                        {form.formState.errors.customer_phone && (
                          <p id={errorId("customer_phone")} className="text-sm text-destructive mt-1">
                            {form.formState.errors.customer_phone.message}
                          </p>
                        )}
                      </div>

                      <div>
                        <Label htmlFor="customer_email">E-Mail</Label>
                        <Input
                          id="customer_email"
                          type="email"
                          {...form.register("customer_email")}
                          {...errorProps("customer_email")}
                          className="mt-1"
                          readOnly={!isNewCustomer && !!selectedCustomer}
                        />
                        {form.formState.errors.customer_email && (
                          <p id={errorId("customer_email")} className="text-sm text-destructive mt-1">
                            {form.formState.errors.customer_email.message}
                          </p>
                        )}
                      </div>
                    </div>

                    {isNewCustomer && (
                      <div className="pt-2">
                        <Button
                          type="button"
                          variant="secondary"
                          onClick={handleCreateCustomer}
                          className="w-full"
                          disabled={!form.watch("customer_name")}
                        >
                          <UserPlusIcon className="size-4 mr-2" />
                          Als neuen Nutzer anlegen
                        </Button>
                        <p className="text-xs text-muted-foreground mt-2 text-center">
                          Nutzerdaten in die Datenbank übernehmen
                        </p>
                      </div>
                    )}
                  </div>

                  {/* Items Selection */}
                  <div className="space-y-4">
                    <div>
                      <Label htmlFor="reservation-items">Artikel hinzufügen *</Label>
                      <Popover
                        open={itemSearchOpen}
                        onOpenChange={setItemSearchOpen}
                      >
                        <PopoverTrigger asChild>
                          <Button
                            id="reservation-items"
                            variant="outline"
                            role="combobox"
                            aria-expanded={itemSearchOpen}
                            {...errorProps("item_ids")}
                            className="w-full justify-between mt-1"
                          >
                            <span className="flex items-center gap-2">
                              <PlusIcon className="h-4 w-4" />
                              Artikel hinzufügen...
                            </span>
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
                                <div className="py-6 text-center text-sm">
                                  Suche...
                                </div>
                              ) : itemResults.length === 0 &&
                                itemSearch.length >= 2 ? (
                                <CommandEmpty>
                                  Kein Gegenstand gefunden.
                                </CommandEmpty>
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
                                      onSelect={() => handleAddItem(item)}
                                      disabled={selectedItems.some(
                                        (i) => i.id === item.id,
                                      )}
                                      className="group"
                                    >
                                      <CheckIcon
                                        className={cn(
                                          "mr-2 h-4 w-4 group-aria-selected:text-white",
                                          selectedItems.some(
                                            (i) => i.id === item.id,
                                          )
                                            ? "opacity-100"
                                            : "opacity-0",
                                        )}
                                      />
                                      {/* Thumbnail so staff can tell similar items apart */}
                                      <div className="mr-2 w-10 h-10 shrink-0 overflow-hidden border border-border bg-muted">
                                        {item.images && item.images.length > 0 && (
                                          <img
                                            src={pb.files.getURL(item, item.images[0], { thumb: "40x40f" })}
                                            alt=""
                                            className="w-full h-full object-cover"
                                            loading="lazy"
                                            decoding="async"
                                            width={40}
                                            height={40}
                                          />
                                        )}
                                      </div>
                                      <FormattedId id={item.iid} size="md" className="mr-2" />
                                      <span className="flex-1 group-aria-selected:text-white">
                                        {item.name}
                                      </span>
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
                      {form.formState.errors.item_ids && (
                        <p id={errorId("item_ids")} className="text-sm text-destructive mt-1">
                          {form.formState.errors.item_ids.message}
                        </p>
                      )}
                    </div>

                    {/* Selected Items Display */}
                    {selectedItems.length > 0 && (
                      <div className="space-y-2">
                        {selectedItems.map((item) => (
                          <div
                            key={item.id}
                            className="border rounded-lg p-3 bg-muted/50 flex items-start justify-between gap-3"
                          >
                            <div className="flex-1 min-w-0">
                              <div className="flex items-baseline gap-2 mb-1">
                                <FormattedId id={item.iid} size="md" className="mr-2" />
                                <span className="font-semibold truncate">
                                  {item.name}
                                </span>
                              </div>
                              <div className="flex gap-3 text-xs text-muted-foreground">
                                {item.brand && <span>Marke: {item.brand}</span>}
                                {item.model && (
                                  <span>Modell: {item.model}</span>
                                )}
                                <span className="font-medium text-foreground">
                                  {formatCurrency(item.deposit)}
                                </span>
                              </div>
                            </div>
                            {/* Thumbnail so staff can check they picked the right item */}
                            <div className="w-10 h-10 shrink-0 overflow-hidden border border-border bg-muted">
                              {item.images && item.images.length > 0 && (
                                <img
                                  src={pb.files.getURL(item, item.images[0], { thumb: "40x40f" })}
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
                              onClick={() => handleRemoveItem(item.id)}
                              className="shrink-0 h-8 w-8 p-0"
                              title="Entfernen"
                            >
                              <XIcon className="h-4 w-4" />
                            </Button>
                          </div>
                        ))}
                      </div>
                    )}
                  </div>
                </div>
              </section>

              {/* Reservation Details */}
              <section className="space-y-4">
                <div className="border-b pb-2 mb-4">
                  <h3 className="font-semibold text-lg">
                    Reservierungsdetails
                  </h3>
                </div>
                <div className="space-y-4">
                  <div>
                    <Label htmlFor="pickup_date">Abholung (Datum & Zeit) *</Label>
                    <div className="flex gap-2 mt-1">
                      <div className="relative flex-1">
                        <Input
                          id="pickup_date"
                          {...errorProps("pickup")}
                          value={
                            form.watch("pickup")
                              ? new Date(
                                  form.watch("pickup"),
                                ).toLocaleDateString("de-DE", {
                                  day: "2-digit",
                                  month: "long",
                                  year: "numeric",
                                })
                              : ""
                          }
                          placeholder="Datum auswählen..."
                          className="bg-background pr-10 cursor-pointer"
                          readOnly
                          onClick={() => setPickupDatePickerOpen(true)}
                        />
                        <Popover
                          open={pickupDatePickerOpen}
                          onOpenChange={setPickupDatePickerOpen}
                        >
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
                              selected={
                                form.watch("pickup")
                                  ? new Date(form.watch("pickup"))
                                  : undefined
                              }
                              captionLayout="dropdown"
                              startMonth={new Date(2020, 0)}
                              endMonth={new Date(2030, 11)}
                              onSelect={(date) => {
                                if (date) {
                                  const currentPickup = form.watch("pickup");
                                  const currentTime = currentPickup
                                    ? currentPickup.slice(11, 16)
                                    : "10:00";
                                  const newDate = `${format(date, 'yyyy-MM-dd')}T${currentTime}`;
                                  setValue("pickup", newDate, {
                                    shouldDirty: true,
                                  });
                                }
                                setPickupDatePickerOpen(false);
                              }}
                            />
                          </PopoverContent>
                        </Popover>
                      </div>
                      <Input
                        id="pickup_time"
                        type="time"
                        aria-label="Abholzeit"
                        value={
                          form.watch("pickup")
                            ? form.watch("pickup").slice(11, 16)
                            : "10:00"
                        }
                        onChange={(e) => {
                          const currentPickup = form.watch("pickup");
                          const currentDate = currentPickup
                            ? currentPickup.slice(0, 10)
                            : format(new Date(), 'yyyy-MM-dd');
                          const newPickup = `${currentDate}T${e.target.value}`;
                          setValue("pickup", newPickup, { shouldDirty: true });
                        }}
                        className="w-24"
                      />
                    </div>
                    {form.formState.errors.pickup && (
                      <p id={errorId("pickup")} className="text-sm text-destructive mt-1">
                        {form.formState.errors.pickup.message}
                      </p>
                    )}
                  </div>

                  <div>
                    <Label htmlFor="comments">Kommentar</Label>
                    <Textarea
                      id="comments"
                      {...form.register("comments")}
                      className="mt-1"
                      rows={3}
                    />
                  </div>

                  <div className="flex items-center gap-2">
                    <input
                      id="done"
                      type="checkbox"
                      {...form.register("done")}
                    />
                    <Label htmlFor="done" className="cursor-pointer">
                      Reservierung erledigt
                    </Label>
                  </div>

                  <div className="flex items-center gap-2">
                    <input
                      id="on_premises"
                      type="checkbox"
                      {...form.register("on_premises")}
                    />
                    <Label htmlFor="on_premises" className="cursor-pointer">
                      Abholung vor Ort
                    </Label>
                  </div>
                </div>
              </section>
            </form>
          </div>

          <SheetFooter className="border-t pt-4 px-6 shrink-0 bg-background">
            <div className="flex justify-between w-full gap-2">
              <div className="flex gap-2">
                <Button
                  type="button"
                  variant="outline"
                  onClick={handleCancel}
                  disabled={isLoading}
                >
                  <XIcon className="size-4 mr-2" />
                  Abbrechen
                </Button>
                {!isNewReservation && (
                  <Button
                    type="button"
                    variant="destructive"
                    onClick={() => setShowDeleteDialog(true)}
                    disabled={isLoading}
                  >
                    <Trash2Icon className="size-4 mr-2" />
                    Löschen
                  </Button>
                )}
              </div>
              <div className="flex gap-2">
                {!isNewReservation && reservation && onConvertToRental && (
                  <Button
                    type="button"
                    variant="secondary"
                    onClick={handleConvert}
                    disabled={isLoading}
                  >
                    <ArrowRightIcon className="size-4 mr-2" />
                    {isDirty ? "Speichern und in Ausleihe umwandeln" : "In Ausleihe umwandeln"}
                  </Button>
                )}
                <Button
                  type="submit"
                  onClick={form.handleSubmit(handleSave)}
                  disabled={isLoading}
                >
                  <SaveIcon className="size-4 mr-2" />
                  {isLoading ? "Speichern..." : "Speichern"}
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
              Sie haben ungespeicherte Änderungen. Möchten Sie diese wirklich
              verwerfen?
            </DialogDescription>
          </DialogHeader>
          <DialogFooter>
            <Button
              variant="outline"
              onClick={() => setShowCancelDialog(false)}
            >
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
            <DialogTitle>Reservierung löschen?</DialogTitle>
            <DialogDescription>
              Möchten Sie diese Reservierung wirklich löschen? Diese Aktion kann
              nicht rückgängig gemacht werden.
            </DialogDescription>
          </DialogHeader>
          <DialogFooter>
            <Button
              variant="outline"
              onClick={() => setShowDeleteDialog(false)}
              disabled={isLoading}
            >
              Abbrechen
            </Button>
            <Button
              variant="destructive"
              onClick={handleDelete}
              disabled={isLoading}
            >
              {isLoading ? "Wird gelöscht..." : "Löschen"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      {/* Customer Detail Sheet for creating new customer */}
      <CustomerDetailSheet
        customer={newCustomerData as Customer | null}
        open={showCustomerSheet}
        onOpenChange={setShowCustomerSheet}
        onSave={handleCustomerSaved}
      />
    </>
  );
}
