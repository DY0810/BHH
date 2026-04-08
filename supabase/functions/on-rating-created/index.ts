import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

interface WebhookPayload {
  type: "INSERT";
  table: string;
  record: {
    id: string;
    user_id: string;
    barber_id: string;
    score: number;
    sentiment: string;
  };
}

Deno.serve(async (req: Request) => {
  try {
    const payload: WebhookPayload = await req.json();
    const { record } = payload;

    if (!record?.user_id || !record?.barber_id) {
      return new Response(JSON.stringify({ error: "Invalid payload" }), {
        status: 400,
        headers: { "Content-Type": "application/json" },
      });
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    // Get the rating user's profile
    const { data: rater } = await supabase
      .from("profiles")
      .select("username, display_name")
      .eq("id", record.user_id)
      .single();

    // Get the barber's name
    const { data: barber } = await supabase
      .from("barbers")
      .select("name")
      .eq("id", record.barber_id)
      .single();

    if (!rater || !barber) {
      return new Response(JSON.stringify({ error: "User or barber not found" }), {
        status: 404,
        headers: { "Content-Type": "application/json" },
      });
    }

    // Find followers of the rating user
    const { data: followers } = await supabase
      .from("follows")
      .select("follower_id")
      .eq("following_id", record.user_id);

    if (!followers?.length) {
      return new Response(JSON.stringify({ sent: 0, message: "No followers" }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    const followerIds = followers.map((f) => f.follower_id);
    const displayName = rater.display_name || rater.username;

    // Call send-push function
    const pushResponse = await fetch(`${supabaseUrl}/functions/v1/send-push`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": `Bearer ${supabaseServiceKey}`,
      },
      body: JSON.stringify({
        user_ids: followerIds,
        title: "New Rating",
        body: `${displayName} rated ${barber.name}`,
        data: {
          type: "rating",
          barber_id: record.barber_id,
          user_id: record.user_id,
        },
      }),
    });

    const result = await pushResponse.json();

    return new Response(JSON.stringify(result), {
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
