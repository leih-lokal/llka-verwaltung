// Fills an empty development PocketBase: the settings collection the app
// creates on first setup, and the records of scripts/seed/data.json.
// usage: node scripts/seed-dev.mjs [url] [superuser email] [password]
import { readFile } from 'node:fs/promises';
import PocketBase from 'pocketbase';

const [
  url = 'http://127.0.0.1:8091',
  email = 'dev@leihlokal.test',
  password = 'devpassword123',
] = process.argv.slice(2);

const read = async (name) =>
  JSON.parse(
    await readFile(new URL(`./seed/${name}`, import.meta.url), 'utf8'),
  );
const data = await read('data.json');
const pb = new PocketBase(url);
pb.autoCancellation(false);
await pb.collection('_superusers').authWithPassword(email, password);

let failures = 0;
const report = (what, error) => {
  failures += 1;
  console.error(`${what}:`, JSON.stringify(error?.response ?? String(error)));
};

// leihbackend's migrations do not create this collection
try {
  await pb.collections.getOne('settings');
  console.log('settings: collection already there');
} catch {
  try {
    await pb.collections.create(await read('settings-collection.json'));
    await pb.collection('settings').create(await read('settings-record.json'));
    console.log('settings: collection and record created');
  } catch (error) {
    report('settings', error);
  }
}

// order matters: rentals and bookings point at customers and items
const collections = [
  ['customer', data.customers],
  ['item', data.items],
  ['rental', data.rentals],
  ['reservation', data.reservations],
  ['booking', data.bookings],
];
const dropped = [
  'collectionId',
  'collectionName',
  'expand',
  'created',
  'updated',
];

for (const [name, records] of collections) {
  let created = 0;
  let skipped = 0;
  for (const record of records) {
    const values = Object.fromEntries(
      Object.entries(record).filter(([key]) => !dropped.includes(key)),
    );
    // image files are not part of the seed data
    if (name === 'item') values.images = [];
    try {
      await pb.collection(name).create(values);
      created += 1;
    } catch (error) {
      if (error?.response?.data?.id?.code === 'validation_not_unique') {
        skipped += 1;
        continue;
      }
      report(`${name} ${record.id}`, error);
    }
  }
  console.log(`${name}: ${created} created, ${skipped} already there`);
}

console.log(failures ? `FAILURES: ${failures}` : 'ALL PASS');
process.exitCode = failures ? 1 : 0;
