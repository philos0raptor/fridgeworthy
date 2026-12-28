# Restore from the cloud: plan for review

Status: **approved 2026-12-27, all three parts**. All three parts are built. Covers working-list item 1.5, plus the
parts of 1.7 it depends on.

## What a parent should get

Sign in on a new phone, or after reinstalling, and the kids, drawings, dates and notes are back.
Past wallpapers can be opened again without paying to make them twice.

A successful restore:

- brings back everything that reached the cloud, and says so plainly when it can't
- never overwrites or deletes anything already on the phone
- never shows one account's children to another account
- never brings back a child or drawing the parent deleted

## What happens today

| Finding | Where |
|---|---|
| Nothing loads children after sign-in. `fetchChildren()` is only used to check a child before making a wallpaper. | `WallpaperGenerationViewModel.swift` |
| Drawings missing from the phone load only when Hand Up Art opens, and only for a child already on the phone. Their images are links that expire after 8 hours, so the calendar's day view later goes blank. | `GalleryViewModel.swift`, `DailyMemoryView.swift` |
| **All accounts on a phone share one local store.** Sign-out keeps the data, and the next account sees it. Opening a day with a waiting drawing can upload it to the wrong account. | `fridgeworthyApp.swift`, `CaptureViewModel.swift` |
| **Deleting a child only happens on the phone**, although the message says artwork and wallpapers are deleted too. Restore would bring the child back. | `MeView.swift`, `deleteChild()` |
| Renaming a child is never sent to the cloud. The chosen colour has no cloud column. | `MeView.swift`, `EditChildSheet` |
| **No reachable screen shows past wallpapers.** The app saves a record, but nothing lists it, and that record doesn't keep the cloud ID. | `ChildDetailView.swift` is never opened |
| Sign-in is stored in the iPhone keychain, which normally survives deleting the app. A reinstall may open already signed in, so restore can't depend on the sign-in screen. | Supabase library default |

Live data, checked read-only on 2026-12-27: all 10 drawing records and all 9 finished wallpapers
still have their image files, so everything recorded in the cloud can be restored.

## Approaches

**Where restored drawings live**

1. **Copy them to the phone (recommended).** Records first, then images in the background. Works
   offline and fits how every screen already reads images. Costs some storage and a first download.
2. **Show them from the cloud each time.** Less to store, but slow, blank offline, and every screen
   would need to renew expiring links.

**Keeping accounts apart**

1. **One local store per account (recommended).** The app opens the store for whoever is signed in.
   No screen can forget to filter.
2. **Label each child with an account and filter everywhere.** Every current and future query needs
   the filter, and one miss shows a family's drawings to someone else.
3. **Erase the phone's data at sign-out.** Simple, but loses drawings that haven't uploaded yet.

## The design

### Part 1: make restore safe

**Separate accounts.** Each account gets its own store, named by its user ID. Debug preview mode
gets its own too. Signing out closes the store without erasing it, so waiting drawings are there on
the next sign-in. Uploads still running at sign-out are cancelled, so they can't land in the next
account.

The existing store goes to the first account that signs in after the update. That is fine for test
devices, but would need more care if other families were already using the app.

**Delete a child everywhere.** Needs a connection, as deleting a photo that's in the cloud does now.
In order:

1. Wait for the child's uploads to finish, because a late upload would recreate the child.
2. Delete the wallpaper files, then the child's cloud record, which removes its drawing and
   wallpaper records, then the drawing files.
3. Delete the phone's copies.

If a step before the record is deleted fails, the child stays and the parent can try again.

**Save name and colour.** Sent when the edit sheet closes. If that fails, it is marked and retried at
the next launch. The first launch after the update sends the current names and colours once, because
the cloud copies may be old.

**Database change (migration 010):** a `color_index` column on `children`, and a rule letting parents
delete their own wallpaper files. This changes the live project, so it needs a separate go-ahead.

### Part 2: restore kids and drawings

Runs after every sign-in and every launch with a saved session.

1. **Confirm the session** and that it matches the open store. Without a session the server returns
   an empty list rather than an error, which would look like a family with no art.
2. **Fetch all children and drawings**, in pages, because the server limits rows per request (1,000
   by default).
3. **Add only what's missing**, matched by ID. Existing phone records are left alone, except to fill
   in a missing cloud path. Anything deleted while the fetch was running is not added back.
4. **Download display images**, newest first, two at a time, and save them on the phone. A record
   with a cloud path but no local file is still waiting, so an interrupted restore continues at the
   next launch. Original photos stay in the cloud.

Hand Up Art's existing sync will use the same code. Today it replaces the phone's note with the
cloud's, which can undo a note edited offline.

**What the parent sees on an empty phone:**

| Moment | Home shows |
|---|---|
| Checking | "Looking for your family's art…" and no "Add your first little artist" |
| Records found | Kids and calendar dots straight away, with "Bringing back 12 of 40 drawings" |
| Nothing saved | Today's "Add your first little artist" |
| Couldn't check | "We couldn't check for saved art." with Try Again. Adding a child stays possible. |
| Some images failed | "3 drawings still to download", retried at the next launch |

The add button at the bottom also waits for the check, so nobody creates a second copy of a child.

### Part 3: past wallpapers

Add a **Past wallpapers** row to Hand Up Art for the selected child. It reads the finished
wallpapers from the cloud when opened. Tapping one shows it with Save and Share, using the result
layout from `WallpaperView.swift`, which has to be separated from the generation steps first.
Nothing is generated or charged.

It isn't available offline. In return, it needs no second set of local records and no matching of
older records that lack a cloud ID.

## What restore can't bring back

- **Drawings that never uploaded.** Today a waiting drawing retries only when its day is opened or
  its wallpaper is made. Automatic retry is item 3.1, and I'd do it next.
- **A replacement photo or note whose upload failed.** The cloud still has the older version, and
  the app doesn't retry these today.
- **App settings**, such as font, theme and reminder time.

## Not included

Live sync between two phones, sharing between two parents, and account deletion (item 2.1, which can
reuse the child-delete steps).

## How I'll check it

- **Logic tests:** add only what's missing, never overwrite, don't re-add deletions, continue after
  an interruption, more than 1,000 drawings.
- **In the app, on a separate clean simulator**, so the local-only family drawings in the current one
  aren't touched. You sign in to the test account, then I check:
  - its 1 child, 4 drawings and 4 wallpapers come back
  - reinstall, connection lost partway, and offline relaunch
  - sign out and into a second account: nothing carries over
  - delete a throwaway child, then restore: it stays deleted
- No paid AI calls are needed. The real-phone test stays as item 1.11.

## Order of work

Part 1, then 2, then 3, each built and tested before the next. Part 2 shouldn't ship without Part 1.
Part 3 can wait without affecting the others.

The first thing to prove is switching stores at sign-in, because the rest depends on it. If it turns
out unreliable, the fallback is labelling and filtering, and I'd check with you before switching.
