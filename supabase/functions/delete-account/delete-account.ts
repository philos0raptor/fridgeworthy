type Failure = { code?: string; message: string } | null;
type Entry = { id: string | null; name: string };
type Bucket = {
  list(folder: string, options: { limit: number }): PromiseLike<{ data: Entry[] | null; error: Failure }>;
  remove(paths: string[]): PromiseLike<{ data: unknown[] | null; error: Failure }>;
};

/** The parts of the service-role client this uses. */
export type AdminClient = {
  storage: { from(bucket: string): Bucket };
  // deno-lint-ignore no-explicit-any
  from(table: string): any;
  auth: { admin: { deleteUser(id: string): PromiseLike<{ error: Failure }> } };
};

const PAGE = 1000;
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

/**
 * Deletes every file the account has, then its login, which takes the database records with it.
 * Throws if anything is left. Until the login goes the parent can still sign in and try again,
 * so the files must go first. Safe to repeat, including after the login is gone.
 */
export async function deleteAccount(admin: AdminClient, accountID: string): Promise<void> {
  // An empty folder name would mean the whole bucket.
  if (!UUID.test(accountID)) throw new Error("Not an account ID");

  // Wallpaper folders are named after children, whose records go with the login.
  const childIDs = await children(admin, accountID);
  await clearFiles(admin, accountID, childIDs);

  const { error } = await admin.auth.admin.deleteUser(accountID);
  if (error && error.code !== "user_not_found") throw new Error(`Could not delete login: ${error.message}`);

  // An upload or wallpaper may have finished while the rest was being deleted.
  await clearFiles(admin, accountID, childIDs);
}

/**
 * The account a sign-in belonged to, when the login service says that account is gone. It only
 * gives that answer after checking the token's signature, so the ID inside can be trusted.
 */
export function goneAccountID(token: string, error: { code?: string } | null): string | null {
  if (error?.code !== "user_not_found") return null;
  try {
    const payload = token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    const { sub } = JSON.parse(atob(payload));
    return typeof sub === "string" && UUID.test(sub) ? sub : null;
  } catch {
    return null;
  }
}

async function children(admin: AdminClient, accountID: string): Promise<string[]> {
  const ids: string[] = [];
  while (true) {
    const { data, error } = await admin.from("children").select("id")
      .eq("profile_id", accountID).order("id").range(ids.length, ids.length + PAGE - 1);
    if (error) throw new Error(`Could not list children: ${error.message}`);
    if (!data?.length) return ids;
    ids.push(...data.map((child: { id: string }) => child.id));
  }
}

async function clearFiles(admin: AdminClient, accountID: string, childIDs: string[]): Promise<void> {
  // Older versions of the app used uppercase folder names.
  const bothCases = (id: string) => [id.toLowerCase(), id.toUpperCase()];
  for (const folder of bothCases(accountID)) await clearFolder(admin.storage.from("artworks"), folder);
  for (const folder of childIDs.flatMap(bothCases)) await clearFolder(admin.storage.from("wallpapers"), folder);
}

/** Deletes everything under a folder. Returns only once a listing comes back empty. */
async function clearFolder(bucket: Bucket, folder: string): Promise<number> {
  let total = 0;
  while (true) {
    const { data: entries, error } = await bucket.list(folder, { limit: PAGE });
    if (error || !entries) throw new Error(`Could not list files: ${error?.message}`);
    if (!entries.length) return total;

    let removed = 0;
    // Storage lists folders without an id.
    const files = entries.filter((entry) => entry.id !== null);
    if (files.length) {
      const result = await bucket.remove(files.map((file) => `${folder}/${file.name}`));
      if (result.error) throw new Error(`Could not delete files: ${result.error.message}`);
      removed += result.data?.length ?? 0;
    }
    for (const entry of entries) {
      if (entry.id === null) removed += await clearFolder(bucket, `${folder}/${entry.name}`);
    }
    // Storage skips files it can't delete instead of reporting an error.
    if (!removed) throw new Error("Some files could not be deleted");
    total += removed;
  }
}
