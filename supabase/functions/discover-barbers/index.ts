import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
let googleApiKey = Deno.env.get("GOOGLE_PLACES_API_KEY") ?? "";

// Fallback: read API key from app_config table if not set as env secret
async function getGoogleApiKey(): Promise<string> {
  if (googleApiKey) return googleApiKey;
  const supabase = createClient(supabaseUrl, supabaseServiceKey);
  const { data } = await supabase
    .from("app_config")
    .select("value")
    .eq("key", "GOOGLE_PLACES_API_KEY")
    .single();
  if (data?.value) {
    googleApiKey = data.value;
    return googleApiKey;
  }
  return "";
}

interface PlaceResult {
  id: string;
  displayName?: { text: string };
  formattedAddress?: string;
  shortFormattedAddress?: string;
  addressComponents?: Array<{
    longText: string;
    types: string[];
  }>;
  location?: { latitude: number; longitude: number };
  nationalPhoneNumber?: string;
  internationalPhoneNumber?: string;
  photos?: Array<{ name: string; widthPx: number; heightPx: number }>;
  types?: string[];
  primaryType?: string;
  googleMapsUri?: string;
}

interface NearbySearchResponse {
  places?: PlaceResult[];
}

const BARBER_TYPE_MAP: Record<string, string> = {
  barber_shop: "Classic Cuts",
  beauty_salon: "Styling",
  hair_salon: "Hair Styling",
  hair_care: "Hair Care",
};

function extractCity(place: PlaceResult): string {
  if (!place.addressComponents) return "";
  const locality = place.addressComponents.find((c) =>
    c.types.includes("locality")
  );
  return locality?.longText ?? "";
}

function extractNeighborhood(place: PlaceResult): string {
  if (!place.addressComponents) {
    return place.shortFormattedAddress?.split(",")[1]?.trim() ?? "";
  }
  const neighborhood = place.addressComponents.find(
    (c) =>
      c.types.includes("neighborhood") || c.types.includes("sublocality"),
  );
  if (neighborhood) return neighborhood.longText;
  const locality = place.addressComponents.find((c) =>
    c.types.includes("locality")
  );
  return locality?.longText ?? "";
}

function extractStreetAddress(place: PlaceResult): string {
  if (!place.formattedAddress) return "";
  // Take everything before the city portion
  const parts = place.formattedAddress.split(",");
  return parts[0]?.trim() ?? place.formattedAddress;
}

function mapSpecialties(place: PlaceResult): string[] {
  const specialties: string[] = [];
  const types = place.types ?? [];
  if (types.includes("barber_shop")) {
    specialties.push("Fades", "Lineups", "Beard Trim");
  }
  if (types.includes("beauty_salon")) {
    specialties.push("Styling", "Coloring");
  }
  if (types.includes("hair_salon") || types.includes("hair_care")) {
    specialties.push("Hair Styling");
  }
  // Ensure at least a default if no recognized types
  if (specialties.length === 0) {
    specialties.push("Haircuts");
  }
  return [...new Set(specialties)];
}

async function getPhotoUrl(photoName: string, apiKey: string): Promise<string | null> {
  try {
    const url = `https://places.googleapis.com/v1/${photoName}/media?maxWidthPx=800&skipHttpRedirect=true&key=${apiKey}`;
    const res = await fetch(url, { signal: AbortSignal.timeout(5000) });
    if (!res.ok) return null;
    const data = await res.json();
    return data.photoUri ?? null;
  } catch {
    return null;
  }
}

Deno.serve(async (req: Request) => {
  // Handle CORS preflight
  if (req.method === "OPTIONS") {
    return new Response("ok", {
      headers: {
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Methods": "POST, OPTIONS",
        "Access-Control-Allow-Headers":
          "authorization, x-client-info, apikey, content-type",
      },
    });
  }

  try {
    // Verify the caller is authenticated
    const authHeader = req.headers.get("Authorization");
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
      return new Response(
        JSON.stringify({ error: "Missing or invalid Authorization header" }),
        { status: 401, headers: { "Content-Type": "application/json" } },
      );
    }

    // Validate the JWT by fetching the user from Supabase Auth
    const supabaseAuth = createClient(supabaseUrl, authHeader.replace("Bearer ", ""));
    const { data: { user }, error: authError } = await supabaseAuth.auth.getUser();
    if (authError || !user) {
      return new Response(
        JSON.stringify({ error: "Unauthorized — invalid or expired token" }),
        { status: 401, headers: { "Content-Type": "application/json" } },
      );
    }

    const { lat, lng, radius_meters = 16000 } = await req.json();

    if (lat == null || lng == null) {
      return new Response(
        JSON.stringify({ error: "lat and lng are required" }),
        { status: 400, headers: { "Content-Type": "application/json" } },
      );
    }

    const apiKey = await getGoogleApiKey();
    if (!apiKey) {
      return new Response(
        JSON.stringify({ error: "Google Places API key not configured" }),
        { status: 500, headers: { "Content-Type": "application/json" } },
      );
    }

    // 1. Call Google Places Nearby Search (New)
    const searchRes = await fetch(
      "https://places.googleapis.com/v1/places:searchNearby",
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Goog-Api-Key": apiKey,
          "X-Goog-FieldMask": [
            "places.id",
            "places.displayName",
            "places.formattedAddress",
            "places.shortFormattedAddress",
            "places.addressComponents",
            "places.location",
            "places.nationalPhoneNumber",
            "places.internationalPhoneNumber",
            "places.photos",
            "places.types",
            "places.primaryType",
          ].join(","),
        },
        body: JSON.stringify({
          includedTypes: ["barber_shop"],
          maxResultCount: 20,
          rankPreference: "DISTANCE",
          locationRestriction: {
            circle: {
              center: { latitude: lat, longitude: lng },
              radius: Math.max(100, Math.min(radius_meters, 50000)),
            },
          },
        }),
      },
    );

    if (!searchRes.ok) {
      const errText = await searchRes.text();
      console.error("Google Places error:", searchRes.status, errText);
      return new Response(
        JSON.stringify({
          error: "Google Places API error",
          detail: errText,
        }),
        { status: 502, headers: { "Content-Type": "application/json" } },
      );
    }

    const searchData: NearbySearchResponse = await searchRes.json();
    const places = searchData.places ?? [];

    if (places.length === 0) {
      return new Response(JSON.stringify([]), {
        headers: { "Content-Type": "application/json" },
      });
    }

    // 2. Fetch photo URLs in parallel (first photo per place)
    const photoPromises = places.map((place) =>
      place.photos?.length ? getPhotoUrl(place.photos[0].name, apiKey) : Promise.resolve(null)
    );
    const photoUrls = await Promise.all(photoPromises);

    // 3. Map to barber records
    const barberRows = places.map((place, i) => ({
      place_id: place.id,
      name: place.displayName?.text ?? "Unknown Barbershop",
      shop_name: extractNeighborhood(place),
      bio: null,
      photo_url: photoUrls[i] ?? null,
      photo_name: place.photos?.[0]?.name ?? null,
      latitude: place.location?.latitude ?? 0,
      longitude: place.location?.longitude ?? 0,
      address: extractStreetAddress(place),
      city: extractCity(place),
      phone: place.nationalPhoneNumber ?? null,
      instagram: null,
      specialties: mapSpecialties(place),
    }));

    // 4. Upsert into Supabase
    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    // Use ignoreDuplicates: true so existing barbers (with curated bio/specialties)
    // are not overwritten. Only new barbers (by place_id) are inserted.
    const { data: inserted, error: insertError } = await supabase
      .from("barbers")
      .upsert(barberRows, { onConflict: "place_id", ignoreDuplicates: true })
      .select();

    // Also fetch existing barbers that were skipped by ignoreDuplicates
    const placeIds = barberRows.map((r) => r.place_id);
    const { data: allMatching, error: fetchError } = await supabase
      .from("barbers")
      .select("*")
      .in("place_id", placeIds);

    const upserted = allMatching ?? inserted ?? [];
    const upsertError = insertError || fetchError;

    if (upsertError) {
      console.error("Upsert error:", upsertError);
      return new Response(
        JSON.stringify({ error: "Database upsert failed", detail: upsertError.message }),
        { status: 500, headers: { "Content-Type": "application/json" } },
      );
    }

    // 5. Calculate distance and return in expected format
    const results = (upserted ?? []).map((barber: Record<string, unknown>) => {
      const dLat = ((barber.latitude as number) - lat) * Math.PI / 180;
      const dLng = ((barber.longitude as number) - lng) * Math.PI / 180;
      const a =
        Math.sin(dLat / 2) ** 2 +
        Math.cos(lat * Math.PI / 180) *
          Math.cos((barber.latitude as number) * Math.PI / 180) *
          Math.sin(dLng / 2) ** 2;
      const distMiles = (2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a)) * 3959);

      return {
        ...barber,
        distance_miles: Math.round(distMiles * 100) / 100,
      };
    });

    // Sort by distance
    results.sort((a: { distance_miles: number }, b: { distance_miles: number }) =>
      a.distance_miles - b.distance_miles
    );

    return new Response(JSON.stringify(results), {
      headers: {
        "Content-Type": "application/json",
        "Access-Control-Allow-Origin": "*",
      },
    });
  } catch (err) {
    console.error("Unexpected error:", err);
    return new Response(
      JSON.stringify({ error: "Internal server error" }),
      { status: 500, headers: { "Content-Type": "application/json" } },
    );
  }
});
