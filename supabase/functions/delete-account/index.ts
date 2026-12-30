import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { deleteAccount, goneAccountID } from "./delete-account.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

serve(async (req) => {
  if (req.method !== "POST") return response({ error: "Method not allowed" }, 405);
  try {
    const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
    if (!token) return response({ error: "Missing Authorization" }, 401);

    const admin = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    // The account comes only from the caller's own sign-in, never from the request.
    const { data, error } = await admin.auth.getUser(token);
    const accountID = data.user?.id ?? goneAccountID(token, error);
    if (!accountID) {
      // Only a refusal means "not signed in". The login service may just be unreachable.
      if (!error?.status || error.status >= 500) throw new Error(`Could not check sign-in: ${error?.message}`);
      return response({ error: "Not signed in" }, 401);
    }

    await deleteAccount(admin, accountID);
    return response({ deleted: true });
  } catch (error) {
    console.error("delete-account failed:", error instanceof Error ? error.message : error);
    return response({ error: "Account could not be fully deleted" }, 500);
  }
});

function response(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
