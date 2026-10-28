import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;

serve(async (req) => {
  if (req.method !== "POST") {
    return response({ error: "Method not allowed" }, 405);
  }
  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return response({ error: "Missing Authorization" }, 401);
    const { wallpaper_id } = await req.json();
    if (!wallpaper_id) return response({ error: "wallpaper_id is required" }, 400);

    // Read through the caller's JWT so wallpaper RLS enforces child ownership.
    const userClient = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: wallpaper, error } = await userClient.from("wallpapers")
      .select("id, status, image_url, error_message")
      .eq("id", wallpaper_id)
      .maybeSingle();
    if (error) return response({ error: "Could not read wallpaper" }, 500);
    if (!wallpaper) return response({ error: "Wallpaper not found" }, 404);
    return response(wallpaper);
  } catch (error) {
    return response({ error: error instanceof Error ? error.message : "Status check failed" }, 500);
  }
});

function response(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
