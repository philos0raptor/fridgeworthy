import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { periodBounds } from "./period.ts";
import { artworkChanged, artworkFolder } from "./reuse.ts";
import { chooseArtwork, wallpaperPrompt } from "./wallpaper-input.ts";

declare const EdgeRuntime: { waitUntil(promise: Promise<unknown>): void };

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
// Accept the dashboard-created secret name while preferring the conventional name.
const OPENAI_API_KEY = Deno.env.get("OPENAI_API_KEY") || Deno.env.get("Openai");
const MODEL = "gpt-image-2.5-sunburst";
const IMAGE_SIZE = "1024x2208";

interface RequestBody {
  child_id: string;
  style_slug: string;
  period_start?: string;
  period_end?: string;
}

type ArtworkRow = { id: string; image_url: string };
type StyleRow = { id: string; slug: string; name: string; description: string };
type SupabaseClient = ReturnType<typeof createClient>;

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!OPENAI_API_KEY) return json({ error: "Image generation is not configured" }, 503);

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return json({ error: "Missing Authorization" }, 401);

    const { child_id, style_slug, period_start, period_end }: RequestBody = await req.json();
    if (!child_id || !style_slug) {
      return json({ error: "child_id and style_slug are required" }, 400);
    }

    let bounds: ReturnType<typeof periodBounds> | undefined;
    if (period_start !== undefined || period_end !== undefined) {
      try {
        bounds = periodBounds(period_start, period_end);
      } catch (error) {
        return json({ error: String(error) }, 400);
      }
    }

    const supabase = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY);
    const userClient = createClient(SUPABASE_URL, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: authHeader } },
    });

    const { data: child } = await userClient.from("children")
      .select("id, profile_id").eq("id", child_id).maybeSingle();
    if (!child) return json({ error: "Child not found" }, 404);

    const { data: style } = await supabase.from("style_templates")
      .select("id, slug, name, description").eq("slug", style_slug).maybeSingle();
    if (!style) return json({ error: "Style template not found" }, 404);

    let artworkQuery = supabase.from("artworks")
      .select("id, image_url")
      .eq("child_id", child_id)
      .order("created_at", { ascending: Boolean(bounds) });
    if (bounds) {
      artworkQuery = artworkQuery.gte("created_at", bounds.start).lt("created_at", bounds.end);
    } else {
      artworkQuery = artworkQuery.limit(8);
    }
    const { data: artworkRows, error: artworkError } = await artworkQuery;
    if (artworkError) return json({ error: "Could not load artwork" }, 500);
    if (!artworkRows?.length) return json({ error: "No artworks found" }, 400);
    const artworks = chooseArtwork(artworkRows as ArtworkRow[], 16);

    // Reuse a job for the same drawings instead of charging twice.
    if (bounds) {
      const { data: existing } = await supabase.from("wallpapers")
        .select("id, status, created_at, artwork_ids")
        .eq("child_id", child_id)
        .eq("style_template_id", style.id)
        .eq("period_start", bounds.start)
        .eq("period_end", bounds.end)
        .in("status", ["processing", "complete"])
        .maybeSingle();
      if (existing?.status === "processing") {
        if (Date.now() - new Date(existing.created_at).getTime() <= 8 * 60_000) {
          return json({ wallpaper_id: existing.id, status: existing.status });
        }
        await supabase.from("wallpapers").update({
          status: "failed",
          error_message: "Generation stopped before completion. Please try again.",
        }).eq("id", existing.id).eq("status", "processing");
      } else if (existing) {
        const folder = artworkFolder(artworks);
        const { data: files } = folder
          ? await supabase.storage.from("artworks").list(folder, {
            limit: 1000,
            sortBy: { column: "created_at", order: "desc" },
          })
          : { data: [] };
        if (!artworkChanged(existing, artworks, files ?? [])) {
          return json({ wallpaper_id: existing.id, status: existing.status });
        }
        // Keep the old wallpaper, but free its place in wallpapers_one_active_job_per_period.
        const { error: retireError } = await supabase.from("wallpapers")
          .update({ period_start: null }).eq("id", existing.id);
        if (retireError) return json({ error: "Could not replace the previous wallpaper" }, 500);
      }
    }

    const { data: wallpaper, error: insertError } = await supabase.from("wallpapers")
      .insert({
        child_id,
        style_template_id: style.id,
        status: "processing",
        artwork_ids: artworks.map((artwork) => artwork.id),
        period_start: bounds?.start ?? null,
        period_end: bounds?.end ?? null,
        generation_provider: "openai",
        generation_model: MODEL,
        resolution: IMAGE_SIZE,
      })
      .select("id")
      .single();

    if (insertError || !wallpaper) {
      // A concurrent request may have inserted the same period while we prepared ours.
      if (bounds) {
        const { data: existing } = await supabase.from("wallpapers")
          .select("id, status").eq("child_id", child_id)
          .eq("style_template_id", style.id)
          .eq("period_start", bounds.start)
          .eq("period_end", bounds.end)
          .in("status", ["processing", "complete"]).maybeSingle();
        if (existing) return json({ wallpaper_id: existing.id, status: existing.status });
      }
      return json({ error: "Failed to create wallpaper job" }, 500);
    }

    EdgeRuntime.waitUntil(
      renderWallpaper(supabase, userClient, wallpaper.id, child.profile_id, artworks, style as StyleRow),
    );
    return json({ wallpaper_id: wallpaper.id, status: "processing" });
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "Generation failed" }, 500);
  }
});

async function renderWallpaper(
  supabase: SupabaseClient,
  userClient: SupabaseClient,
  wallpaperID: string,
  profileID: string,
  artworks: ArtworkRow[],
  style: StyleRow,
): Promise<void> {
  try {
    const form = new FormData();
    form.set("model", MODEL);
    form.set("prompt", wallpaperPrompt(style, artworks.length));
    form.set("size", IMAGE_SIZE);
    form.set("quality", "high");
    form.set("output_format", "png");
    form.set("n", "1");
    let totalInputBytes = 0;
    const profileHash = await crypto.subtle.digest(
      "SHA-256", new TextEncoder().encode(profileID)
    );
    form.set("safety_identifier", Array.from(new Uint8Array(profileHash))
      .map((byte) => byte.toString(16).padStart(2, "0")).join(""));

    for (const [index, artwork] of artworks.entries()) {
      // Read as the caller: users write their own artwork rows, so a row's path could name
      // another family's photo. The storage policy refuses anything outside their folder.
      const { data: blob, error } = await userClient.storage.from("artworks")
        .download(artwork.image_url);
      if (error || !blob) throw new Error(`Could not read artwork ${index + 1}`);
      if (blob.size > 50_000_000) throw new Error("An artwork image is too large");
      totalInputBytes += blob.size;
      if (totalInputBytes > 48_000_000) {
        throw new Error("This collection is too large to generate from. Please use smaller artwork images.");
      }
      const mime = blob.type || "image/png";
      const ext = mime === "image/jpeg" ? "jpg" : mime === "image/webp" ? "webp" : "png";
      form.append("image[]", blob, `artwork-${index + 1}.${ext}`);
    }

    const response = await fetch("https://api.openai.com/v1/images/edits", {
      method: "POST",
      headers: { Authorization: `Bearer ${OPENAI_API_KEY}` },
      body: form,
    });
    const result = await response.json();
    if (!response.ok) {
      throw new Error(result.error?.message ?? `OpenAI image edit failed (${response.status})`);
    }
    const encoded = result.data?.[0]?.b64_json;
    if (typeof encoded !== "string") throw new Error("OpenAI returned no image");
    const bytes = Uint8Array.from(atob(encoded), (character) => character.charCodeAt(0));

    const { data: row } = await supabase.from("wallpapers")
      .select("child_id").eq("id", wallpaperID).single();
    if (!row) throw new Error("Wallpaper job was removed");
    const storagePath = `${row.child_id}/${wallpaperID}.png`;
    const { error: uploadError } = await supabase.storage.from("wallpapers")
      .upload(storagePath, bytes, { contentType: "image/png", upsert: true });
    if (uploadError) throw new Error(`Could not store wallpaper: ${uploadError.message}`);

    const { data: publicURL } = supabase.storage.from("wallpapers").getPublicUrl(storagePath);
    const { data: saved, error: updateError } = await supabase.from("wallpapers").update({
      status: "complete",
      image_url: publicURL.publicUrl,
      completed_at: new Date().toISOString(),
      generation_input_tokens: result.usage?.input_tokens ?? null,
      generation_output_tokens: result.usage?.output_tokens ?? null,
    }).eq("id", wallpaperID).select("id");
    if (updateError) throw new Error(`Could not finish wallpaper: ${updateError.message}`);
    if (!saved.length) {
      // The child or account was deleted while this was uploading, so nothing points to the file.
      const { error: cleanupError } = await supabase.storage.from("wallpapers").remove([storagePath]);
      if (cleanupError) console.error("Could not remove an unused wallpaper:", cleanupError.message);
    }
  } catch (error) {
    const message = error instanceof Error ? error.message : "Generation failed";
    await supabase.from("wallpapers").update({
      status: "failed",
      error_message: message.slice(0, 500),
    }).eq("id", wallpaperID);
  }
}
