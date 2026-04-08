import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

interface PushPayload {
  user_ids: string[];
  title: string;
  body: string;
  data?: Record<string, string>;
}

Deno.serve(async (req: Request) => {
  try {
    const payload: PushPayload = await req.json();
    const { user_ids, title, body, data } = payload;

    if (!user_ids?.length || !title || !body) {
      return new Response(JSON.stringify({ error: "Missing required fields" }), {
        status: 400,
        headers: { "Content-Type": "application/json" },
      });
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    // Fetch device tokens for the target users
    const { data: tokens, error } = await supabase
      .from("device_tokens")
      .select("token")
      .in("user_id", user_ids)
      .eq("platform", "ios");

    if (error) {
      return new Response(JSON.stringify({ error: error.message }), {
        status: 500,
        headers: { "Content-Type": "application/json" },
      });
    }

    if (!tokens?.length) {
      return new Response(JSON.stringify({ sent: 0, message: "No tokens found" }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    // Build APNs JWT
    const apnsKeyId = Deno.env.get("APNS_KEY_ID")!;
    const apnsTeamId = Deno.env.get("APNS_TEAM_ID")!;
    const apnsPrivateKey = atob(Deno.env.get("APNS_PRIVATE_KEY")!);
    const apnsBundleId = Deno.env.get("APNS_BUNDLE_ID") || "com.bhh.app";

    const jwt = await createApnsJwt(apnsKeyId, apnsTeamId, apnsPrivateKey);

    // Send to each device token
    let sent = 0;
    let failed = 0;

    for (const { token: deviceToken } of tokens) {
      const apnsPayload = {
        aps: {
          alert: { title, body },
          sound: "default",
          badge: 1,
        },
        ...data,
      };

      const apnsUrl = `https://api.push.apple.com/3/device/${deviceToken}`;

      try {
        const response = await fetch(apnsUrl, {
          method: "POST",
          headers: {
            "authorization": `bearer ${jwt}`,
            "apns-topic": apnsBundleId,
            "apns-push-type": "alert",
            "apns-priority": "10",
          },
          body: JSON.stringify(apnsPayload),
        });

        if (response.ok) {
          sent++;
        } else {
          failed++;
          console.error(`APNs error for token ${deviceToken.substring(0, 8)}...: ${response.status}`);
        }
      } catch (e) {
        failed++;
        console.error(`Failed to send to token: ${e}`);
      }
    }

    return new Response(JSON.stringify({ sent, failed }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: String(e) }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
});

async function createApnsJwt(keyId: string, teamId: string, privateKey: string): Promise<string> {
  const header = btoa(JSON.stringify({ alg: "ES256", kid: keyId }))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

  const now = Math.floor(Date.now() / 1000);
  const claims = btoa(JSON.stringify({ iss: teamId, iat: now }))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

  const unsignedToken = `${header}.${claims}`;

  // Import the private key
  const pemContents = privateKey
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replace(/\s/g, "");

  const keyData = Uint8Array.from(atob(pemContents), (c) => c.charCodeAt(0));

  const key = await crypto.subtle.importKey(
    "pkcs8",
    keyData,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"]
  );

  const signature = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    new TextEncoder().encode(unsignedToken)
  );

  const sig = btoa(String.fromCharCode(...new Uint8Array(signature)))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

  return `${unsignedToken}.${sig}`;
}
