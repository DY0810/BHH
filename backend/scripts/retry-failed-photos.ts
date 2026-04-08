/**
 * Retry script for barbers that failed the Nearby Search approach.
 * Uses Google Places Text Search with broader matching.
 */

const GOOGLE_API_KEY = process.env.GOOGLE_PLACES_API_KEY;
const SUPABASE_URL = process.env.SUPABASE_URL;
const SUPABASE_ANON_KEY = process.env.SUPABASE_ANON_KEY;

if (!GOOGLE_API_KEY || !SUPABASE_URL || !SUPABASE_ANON_KEY) {
  console.error(
    "Error: GOOGLE_PLACES_API_KEY, SUPABASE_URL, and SUPABASE_ANON_KEY required",
  );
  process.exit(1);
}

const FAILED_BARBERS = [
  { id: "461f0349-9ae6-428f-bc5e-0b73d59a2268", name: "Andre Williams", shop: "Flatbush Legends", city: "Brooklyn", lat: 40.6505, lng: -73.9615 },
  { id: "ed02ba33-b112-4445-a5db-525602bb4d42", name: "Antoine Douglas", shop: "Washington Heights Fade Factory", city: "New York", lat: 40.8465, lng: -73.9372 },
  { id: "bb196779-825b-4c01-83c4-39a6c430c756", name: "Brian Park", shop: "Flushing Finest", city: "Queens", lat: 40.7623, lng: -73.8303 },
  { id: "45c0ca46-77d1-4ef8-98d9-c6d9e007eb18", name: "David Park", shop: "Sharp Style Studio", city: "New York", lat: 40.758, lng: -73.9855 },
  { id: "d3edd224-0305-426f-a175-729eb105a4bd", name: "Derek Washington", shop: "Gotham Cuts", city: "New York", lat: 40.7484, lng: -73.9857 },
  { id: "7ff200d0-d5bd-4159-8693-39ace0df2d12", name: "DeShawn Carter", shop: "Fillmore Fresh", city: "San Francisco", lat: 37.7834, lng: -122.4332 },
  { id: "d4a5f39d-32af-4496-a5ad-1e40cf91f70c", name: "James Chen", shop: "Precision Barbershop", city: "New York", lat: 40.7484, lng: -73.9857 },
  { id: "05c9d7b8-1c0a-4087-b523-fb47ff9c8a45", name: "Malcolm Reed", shop: "125th Street Classics", city: "New York", lat: 40.8093, lng: -73.9485 },
  { id: "6a7b86ab-f558-4608-8e09-fd0bd457262a", name: "Marcus Johnson", shop: "Crown Cuts", city: "New York", lat: 40.7128, lng: -74.006 },
  { id: "cb41afb4-8cc8-4b1e-ae0d-af7761e436fc", name: "Miguel Torres", shop: "Downtown LA Barbershop", city: "Los Angeles", lat: 34.0407, lng: -118.2468 },
  { id: "728e4ff8-c401-402b-adb0-8def64be40da", name: "Omar Hassan", shop: "The Royal Barber", city: "New York", lat: 40.7831, lng: -73.9712 },
  { id: "3dc71c1b-ea13-4756-8d5a-e0f5514c784d", name: "Terrell Jackson", shop: "South Central Sharp", city: "Los Angeles", lat: 33.9425, lng: -118.2551 },
  { id: "d70c8632-9912-49a0-bd7a-8c11078cfd1b", name: "Victor Hernandez", shop: "Corona Kings", city: "Queens", lat: 40.745, lng: -73.8602 },
];

interface GooglePlace {
  id: string;
  displayName?: { text: string };
  photos?: Array<{ name: string }>;
}

async function textSearch(query: string, lat: number, lng: number): Promise<GooglePlace | null> {
  const res = await fetch("https://places.googleapis.com/v1/places:searchText", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Goog-Api-Key": GOOGLE_API_KEY!,
      "X-Goog-FieldMask": "places.id,places.displayName,places.photos",
    },
    body: JSON.stringify({
      textQuery: query,
      locationBias: {
        circle: {
          center: { latitude: lat, longitude: lng },
          radius: 5000.0,
        },
      },
      pageSize: 5,
    }),
  });

  if (!res.ok) {
    const text = await res.text();
    throw new Error(`Text Search failed: ${res.status} ${text}`);
  }

  const data = await res.json();
  // Find first result with photos
  if (data.places) {
    for (const place of data.places) {
      if (place.photos?.length) return place;
    }
  }
  return null;
}

async function getPhotoUrl(photoName: string): Promise<string> {
  const url = `https://places.googleapis.com/v1/${photoName}/media?maxWidthPx=800&skipHttpRedirect=true&key=${GOOGLE_API_KEY}`;
  const res = await fetch(url);
  if (!res.ok) throw new Error(`Place Photos failed: ${res.status}`);
  const data = await res.json();
  return data.photoUri;
}

async function uploadToStorage(barberId: string, imageData: ArrayBuffer): Promise<void> {
  const path = `${barberId}.jpg`;
  const url = `${SUPABASE_URL}/storage/v1/object/barber-avatars/${path}`;
  const res = await fetch(url, {
    method: "POST",
    headers: {
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
      "Content-Type": "image/jpeg",
      "x-upsert": "true",
    },
    body: imageData,
  });
  if (!res.ok) {
    const text = await res.text();
    throw new Error(`Upload failed: ${res.status} ${text}`);
  }
}

async function main() {
  console.log(`=== Retrying ${FAILED_BARBERS.length} failed barbers (Text Search) ===\n`);

  let successes = 0;
  let failures = 0;

  for (const barber of FAILED_BARBERS) {
    process.stdout.write(`  ${barber.name} (${barber.shop}, ${barber.city})... `);

    // Try multiple search queries in order
    const queries = [
      `barbershop near ${barber.city}`,
      `barber shop ${barber.city}`,
      `hair salon ${barber.city}`,
    ];

    let found = false;
    for (const query of queries) {
      try {
        const place = await textSearch(query, barber.lat, barber.lng);
        if (!place || !place.photos?.length) continue;

        const photoUri = await getPhotoUrl(place.photos[0].name);
        const imgRes = await fetch(photoUri);
        if (!imgRes.ok) continue;

        const imageData = await imgRes.arrayBuffer();
        await uploadToStorage(barber.id, imageData);

        console.log(`OK (from "${place.displayName?.text}")`);
        successes++;
        found = true;
        break;
      } catch {
        // Try next query
      }
      await new Promise((r) => setTimeout(r, 150));
    }

    if (!found) {
      console.log("STILL FAILED");
      failures++;
    }

    await new Promise((r) => setTimeout(r, 150));
  }

  console.log(`\n=== Retry Summary ===`);
  console.log(`  Recovered: ${successes}/${FAILED_BARBERS.length}`);
  console.log(`  Still failed: ${failures}`);
}

main().catch((err) => {
  console.error("Fatal error:", err);
  process.exit(1);
});
