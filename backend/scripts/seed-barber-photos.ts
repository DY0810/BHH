/**
 * One-off script to seed barber profile photos from real barbershops
 * using Google Places API (New).
 *
 * Usage:
 *   GOOGLE_PLACES_API_KEY=<your-key> npx tsx seed-barber-photos.ts
 *
 * What it does:
 *   1. Fetches all barbers (with coordinates) from Supabase
 *   2. For each barber, finds the nearest real barbershop via Google Places Nearby Search
 *   3. Downloads the barbershop's photo via Place Photos endpoint
 *   4. Uploads to Supabase Storage (barber-avatars bucket)
 *   5. Prints summary of results
 */

const GOOGLE_API_KEY = process.env.GOOGLE_PLACES_API_KEY;
const SUPABASE_URL = process.env.SUPABASE_URL;
const SUPABASE_ANON_KEY = process.env.SUPABASE_ANON_KEY;

if (!GOOGLE_API_KEY || !SUPABASE_URL || !SUPABASE_ANON_KEY) {
  console.error(
    "Error: GOOGLE_PLACES_API_KEY, SUPABASE_URL, and SUPABASE_ANON_KEY environment variables are required.",
  );
  console.error("Setup:");
  console.error("  1. Go to https://console.cloud.google.com/");
  console.error('  2. Enable "Places API (New)"');
  console.error("  3. Create an API key in Credentials");
  console.error("  4. Copy backend/.env.example to backend/.env and fill in values");
  process.exit(1);
}

interface Barber {
  id: string;
  name: string;
  shop_name: string;
  city: string;
  latitude: number;
  longitude: number;
}

interface GooglePlace {
  id: string;
  displayName?: { text: string };
  photos?: Array<{
    name: string;
    widthPx: number;
    heightPx: number;
  }>;
}

interface NearbySearchResponse {
  places?: GooglePlace[];
}

interface PhotoMediaResponse {
  photoUri: string;
}

// Radius tiers to try if no barbershop found nearby
const RADIUS_TIERS = [1000, 3000, 5000];

async function fetchBarbers(): Promise<Barber[]> {
  const res = await fetch(
    `${SUPABASE_URL}/rest/v1/barbers?select=id,name,shop_name,city,latitude,longitude&order=name`,
    {
      headers: {
        apikey: SUPABASE_ANON_KEY,
        Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
      },
    },
  );
  if (!res.ok) throw new Error(`Failed to fetch barbers: ${res.status}`);
  return res.json();
}

async function findNearbyBarbershop(
  lat: number,
  lng: number,
): Promise<GooglePlace | null> {
  for (const radius of RADIUS_TIERS) {
    const res = await fetch(
      "https://places.googleapis.com/v1/places:searchNearby",
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Goog-Api-Key": GOOGLE_API_KEY!,
          "X-Goog-FieldMask":
            "places.id,places.displayName,places.photos",
        },
        body: JSON.stringify({
          includedTypes: ["barber_shop"],
          maxResultCount: 1,
          rankPreference: "DISTANCE",
          locationRestriction: {
            circle: {
              center: { latitude: lat, longitude: lng },
              radius: radius,
            },
          },
        }),
      },
    );

    if (!res.ok) {
      const text = await res.text();
      throw new Error(`Nearby Search failed: ${res.status} ${text}`);
    }

    const data: NearbySearchResponse = await res.json();
    if (data.places && data.places.length > 0 && data.places[0].photos?.length) {
      return data.places[0];
    }

    // No results at this radius, try wider
  }

  return null;
}

async function getPhotoUrl(photoName: string): Promise<string> {
  const url = `https://places.googleapis.com/v1/${photoName}/media?maxWidthPx=800&skipHttpRedirect=true&key=${GOOGLE_API_KEY}`;
  const res = await fetch(url);

  if (!res.ok) {
    const text = await res.text();
    throw new Error(`Place Photos failed: ${res.status} ${text}`);
  }

  const data: PhotoMediaResponse = await res.json();
  return data.photoUri;
}

async function downloadImage(url: string): Promise<ArrayBuffer> {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`Failed to download image: ${res.status}`);
  return res.arrayBuffer();
}

async function uploadToStorage(
  barberId: string,
  imageData: ArrayBuffer,
): Promise<string> {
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
    throw new Error(
      `Storage upload failed for ${barberId}: ${res.status} ${text}`,
    );
  }

  return `${SUPABASE_URL}/storage/v1/object/public/barber-avatars/${path}`;
}

async function main() {
  console.log("=== Barber Photo Seed Script (Google Places) ===\n");

  // Step 1: Fetch barbers
  console.log("1. Fetching barbers from Supabase...");
  const barbers = await fetchBarbers();
  console.log(`   Found ${barbers.length} barbers.\n`);

  // Step 2: For each barber, find nearby barbershop and get photo
  console.log("2. Finding real barbershops and downloading photos...\n");
  const successes: { name: string; shopName: string; realShop: string }[] = [];
  const errors: { name: string; error: string }[] = [];

  for (let i = 0; i < barbers.length; i++) {
    const barber = barbers[i];
    try {
      process.stdout.write(
        `   [${i + 1}/${barbers.length}] ${barber.name} (${barber.shop_name}, ${barber.city})... `,
      );

      // Find nearest real barbershop
      const place = await findNearbyBarbershop(
        barber.latitude,
        barber.longitude,
      );
      if (!place || !place.photos?.length) {
        throw new Error("No barbershop with photos found within 5km");
      }

      const realShopName = place.displayName?.text || "Unknown";

      // Get photo URL
      const photoUri = await getPhotoUrl(place.photos[0].name);

      // Download the image
      const imageData = await downloadImage(photoUri);

      // Upload to Supabase Storage (overwrites existing)
      await uploadToStorage(barber.id, imageData);

      successes.push({
        name: barber.name,
        shopName: barber.shop_name,
        realShop: realShopName,
      });
      console.log(`OK (from "${realShopName}")`);

      // Small delay between API calls to be respectful
      await new Promise((r) => setTimeout(r, 150));
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      errors.push({ name: barber.name, error: msg });
      console.log(`FAILED: ${msg}`);
    }
  }

  // Summary
  console.log("\n=== Summary ===");
  console.log(`  Uploaded: ${successes.length}/${barbers.length}`);
  if (errors.length > 0) {
    console.log(`  Failed: ${errors.length}`);
    for (const e of errors) {
      console.log(`    - ${e.name}: ${e.error}`);
    }
  }

  console.log("\n=== Source Mapping ===");
  for (const s of successes) {
    console.log(`  ${s.name} (${s.shopName}) <- "${s.realShop}"`);
  }

  console.log(
    "\nDone! Photos uploaded to Supabase Storage. DB photo_url already points to these files.",
  );
}

main().catch((err) => {
  console.error("Fatal error:", err);
  process.exit(1);
});
