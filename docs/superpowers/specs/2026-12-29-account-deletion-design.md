# Delete my account: plan for review

Status: **approved 2026-12-29. Parts 1 and 2 are built and tested offline, but nothing is live**. Covers
working-list item 2.1. The new upload rule has not run on a real database yet.

## What a parent should get

A **Delete account** row in Settings. After one clear warning, the account and everything in it is gone:
every child, drawing, note, wallpaper and photo file, in the cloud and on that phone. The app returns to
the sign-in screen.

A successful change:

- deletes everything, including leftover files that no drawing uses
- never says "deleted" when something is still there
- can be safely tried again after a failure
- never touches another account, on the server or on the same phone

## What Apple asks for

From [Apple's page on account deletion](https://developer.apple.com/support/offering-account-deletion-in-your-app/):

- It must start inside the app and be easy to find. Only disabling the account isn't enough.
- Asking the parent to confirm is fine. Making it needlessly hard is not.
- If anything has to be kept, or deletion takes time, the app must say so.
- Apps with Sign in with Apple should also cancel that sign-in with Apple.

## What happens today

| Finding | Where |
|---|---|
| There is no way to delete an account. Settings ends with Sign Out. | `MeView.swift` |
| Deleting the login already deletes the profile, children, drawings and wallpaper **records**. | Live database, checked 2026-12-29 |
| **It does not delete any photo files.** They would stay in storage with no owner. | Live database |
| The app can't delete a login. Only the server can. | Supabase |
| Supabase says it refuses to delete a login that still owns files, so files must go first. | [Supabase guide](https://supabase.com/docs/guides/auth/managing-user-data) |
| Files sit in folders with uppercase names (older builds) and lowercase names (now). The main account has 20 files no drawing uses, so deleting drawing by drawing would miss them. | Live storage |
| **A deleted account's sign-in pass keeps working for up to an hour**, and the upload rule checks only the folder name. A second phone could still upload a photo after deletion. | Live rules, `config.toml` |
| A wallpaper still being made could save its image just after the account is deleted. | `generate-wallpaper` |
| Each account has its own database on the phone, but all accounts share one photo folder. | `AccountStores.swift` |

## Approaches

1. **One server function does it all (recommended).** The app makes one request. The server deletes the
   files, checks they are gone, then deletes the login. It doesn't depend on the app staying open for
   each step, and it can clear whole folders, leftovers included.
2. **The app deletes everything, then asks the server to remove the login.** Reuses the child-delete code,
   but closing the app halfway leaves a half-deleted account, and it still needs a server function.
3. **Mark the account and delete it after, say, 14 days.** Gives parents time to change their mind. It
   needs a scheduled job, a "waiting to be deleted" state everywhere, and keeps children's photos longer
   after a parent asked for them to go.

## The design

### Part 1: the server

A new function, `delete-account`. It takes no account ID: it only ever deletes the account that is signed
in and asking. In order:

1. Note the account's children, because wallpaper folders are named after them.
2. Delete every file in the account's photo folders and its children's wallpaper folders, both uppercase
   and lowercase, however many there are.
3. List the folders again. If anything is left, stop and report a failure. **The login stays, so the parent
   can try again.**
4. Delete the login. The database removes the profile, children, drawings and wallpapers with it.
5. Clear the folders once more, to catch a file that arrived during steps 2 to 4.

Asking again is always safe. If the account is already gone, the function clears any remaining photo
files and answers "deleted".

Two small fixes close the gaps in the table above:

- **Uploads need a live account.** A migration changes the photo upload rule to also require that the
  account's profile exists.
- **Late wallpapers are thrown away.** If `generate-wallpaper` finishes and its record is gone, it deletes
  the image it just saved.

### Part 2: the app

**Where.** A quiet "Delete account" row below Sign Out. It is hidden in the Debug preview, which has no
account.

**What it says.** A new full screen. The parent holds the button for about 3 seconds while the drawings
leave the fridge one by one; letting go puts them all back and sends nothing:

```
  Delete your account?

  This permanently deletes:
    3 children
    8 drawings, with their notes
    3 wallpapers
    Your sign-in

  2 drawings are saved only on this phone.        <- only when true
  They will be deleted too.

  Wallpapers you saved to Photos will stay there.
  On other phones, delete the app to remove its copy.
  We can't undo this or bring anything back.

  [ Hold to delete account ]
  [ Keep my account ]
```

VoiceOver, Switch Control and Voice Control can't easily hold, so for them the button is a tap, then
"Delete everything?" with Delete / Cancel. With Reduce Motion on, things fade instead of moving.

**What it does.**

1. Renews the sign-in, then stops uploads and saves and waits until none can still write to the cloud.
2. Remembers on the phone that this account asked to be deleted.
3. Calls the server and shows "Deleting…". The screen can't be dismissed.
4. After "deleted": signs out, then removes that account's database, its photo files, temporary wallpaper
   copies and its restore record from the phone, and turns off the daily reminder. It finds photo files
   through that account's own database, so another account's photos stay.

**If something goes wrong.**

| What happens | What the parent sees |
|---|---|
| No connection before it starts | "Couldn't reach the server. Nothing was deleted." The phone's copy is untouched. |
| It stops partway, or the reply never arrives | "We couldn't confirm your account was deleted. Some items may already be gone. Please try again." |
| It worked, but the reply was lost | Trying again within the hour confirms it and clears the phone. After that the sign-in has expired and the app can't be sure, so it says so and offers "Remove this phone's copy" instead of guessing. |
| The phone's files can't be removed | The app tries again at the next launch. |

The app only says "Nothing was deleted" when the request never left the phone.

### Part 3: later, with the Apple membership

Cancelling the Apple sign-in needs a private key from a paid developer account, so it can't be built yet.
Apple's sheet would appear once more before deletion, which also proves it's the parent asking. **It must
be done before Sign in with Apple ships.** Parts 1 and 2 don't depend on it.

## What isn't removed

- Images already saved to Photos or shared with someone.
- Copies on another phone. That phone loses its sign-in within about an hour, but its files stay until the
  app is deleted there. The warning screen says so.
- Drawings already sent to OpenAI to make wallpapers, and to Anthropic for descriptions before 2026-12-29.
  I haven't checked how long each keeps them. Do that with the privacy policy (2.2), and add it to the
  screen if parents need to know.
- Any Supabase backups. Check how long they last when choosing the plan (1.1b).

## Not included

- An undo period, or a download of everything first.
- Subscriptions. Pro can't be bought today. If it ships, this screen must say that deleting the account
  doesn't cancel billing, and link to Apple's subscription settings.
- Deleting an account from a website.

## Testing

**Your real account is never used for a deletion test.**

| Check | Where | Expected |
|---|---|---|
| Finds every folder, in both name styles, past 1,000 files | Offline test | Nothing missed |
| Normal deletion | Stand-in server | Cloud and phone empty, sign-in screen shown |
| Two accounts on one phone, delete one | Stand-in server | The other keeps every drawing and photo |
| Files fail, login fails, reply lost, offline | Stand-in server | The right message, and trying again finishes |
| Reply lost and the sign-in expired | Stand-in server | Offers to remove the phone's copy; deletes nothing on its own |
| Upload running when deletion starts | Stand-in server | No file or record comes back |
| Drawings that never uploaded | Stand-in server | Counted in the warning, then deleted |
| Request with no sign-in | Live | Refused |
| Throwaway account with a child, a drawing and a leftover file | Live | Everything gone; every other account's counts unchanged |
| Late upload from the deleted account | Live | Refused |

You'd create the throwaway account yourself from the Debug sign-in screen. Testing the late wallpaper live
would need one paid image, so I'd test that part offline.

## Delivery

One branch from `main`: Part 1, then Part 2, each its own commit. Going live needs your separate go-ahead,
in this order: the migration, the two functions, the throwaway-account test, then the app.

## Calls I made for you to check

- Deletion is immediate, with no undo period.
- One warning screen, and a 3-second hold as the confirmation. No typing "DELETE" and no emailed code.
- If any file can't be deleted, the account stays until a retry succeeds, rather than leaving a child's
  photo behind with no owner.
- The app's theme and font choices stay on the phone, since they aren't tied to the account.
