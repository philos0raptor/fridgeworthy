import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { wallpaperStoragePath } from "./storage-path.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
// Long enough to download on a slow connection; the app keeps the image, not the link.
const LINK_SECONDS = 60 * 60;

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
    if (wallpaper.status !== "complete") return response(wallpaper);

    // Sign as the caller, not the service role: users can insert their own wallpaper rows,
    // so a row's path alone does not prove the file is theirs. Storage policies do.
    const path = wallpaperStoragePath(wallpaper.image_url);
    const { data: signed } = path
      ? await userClient.storage.from("wallpapers").createSignedUrl(path, LINK_SECONDS)
      : { data: null };
    if (!signed) return response({ error: "Could not open wallpaper" }, 500);
    return response({ ...wallpaper, image_url: signed.signedUrl });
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
