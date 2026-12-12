import { describe, it, expect } from 'vitest';
import { customerDraftFromContact, reservationNeedsCustomer } from '../customer-draft';

describe('customerDraftFromContact', () => {
  it('splits the name at the first space', () => {
    expect(customerDraftFromContact({ customer_name: 'Anna Maria Müller' })).toMatchObject({
      firstname: 'Anna',
      lastname: 'Maria Müller',
    });
  });

  it('ignores surrounding and repeated whitespace', () => {
    expect(customerDraftFromContact({ customer_name: '  Anna   Müller ' })).toMatchObject({
      firstname: 'Anna',
      lastname: 'Müller',
    });
  });

  it('keeps a single word as first name', () => {
    expect(customerDraftFromContact({ customer_name: 'Anna' })).toMatchObject({
      firstname: 'Anna',
      lastname: '',
    });
  });

  it('formats the phone number and drops empty contact fields', () => {
    expect(
      customerDraftFromContact({
        customer_name: 'Anna Müller',
        customer_email: 'anna@example.org',
        customer_phone: '0721 123456',
      })
    ).toMatchObject({ email: 'anna@example.org', phone: '+49 721 123456' });

    const draft = customerDraftFromContact({ customer_name: 'Anna Müller', customer_email: '', customer_phone: '' });
    expect(draft.email).toBeUndefined();
    expect(draft.phone).toBeUndefined();
  });
});

describe('reservationNeedsCustomer', () => {
  it('is true for a new customer or a missing customer number', () => {
    expect(reservationNeedsCustomer({ is_new_customer: true, customer_iid: 0 })).toBe(true);
    expect(reservationNeedsCustomer({ is_new_customer: false, customer_iid: 0 })).toBe(true);
    expect(reservationNeedsCustomer({ is_new_customer: false, customer_iid: undefined })).toBe(true);
  });

  it('is false for a registered customer', () => {
    expect(reservationNeedsCustomer({ is_new_customer: false, customer_iid: 42 })).toBe(false);
  });
});
