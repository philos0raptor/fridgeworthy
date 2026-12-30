# MVP working list

From a hands-on test on 2026-12-26: iPhone 18 Pro simulator, Debug build, branch
`feature/settings-theme` including its uncommitted changes.

**How each item was found:** *seen* = happened in the running app. *code* = read in the source,
not reproduced. The backend was paused during the first app test; the full loop was run once after it
was resumed.

Work top to bottom. Phase 1 makes the core loop real, phase 2 makes it submittable, phase 3
makes it pleasant.

## Phase 1: the core loop works

- [x] **1.1 Resume the Supabase project.** Resumed 2026-12-26.
- [ ] **1.1b Stop it pausing again.** Move it to a plan that does not pause before launch.
- [ ] **1.2 Make Sign in with Apple real.** The Debug button skips authentication. The Release
  path has no Sign in with Apple entitlement file in the repo, and the Apple provider is turned
  off with no client ID in the live Supabase project. Done when a real Apple ID signs
  in on a device and a `profiles` row appears. *(code)*
- [x] **1.3 Shrink images before saving and uploading.** Prepared images are now JPEGs of at most
  3 MB and 2560 px. The same photo went from 22 MB to 1.6 MB.
- [x] **1.3b Deploy the updated `describe-artwork`.** Live as version 6 on 2026-12-26, including
  PR 30's colour palette. It starts and rejects bad requests; a real description is still untested.
- [x] **1.4 Strip location data.** Removed before saving and uploading, and when older unsynced
  photos are retried.
- [ ] **1.4b Clean up older photos.** Originals already in the cloud, or saved on phones by earlier
  builds, may still contain a location. Checked the main account on 2026-12-29: of 5 older
  originals, 2 held exact coordinates and were replaced with cleaned copies the same day. 20 uploads
  from 2026-10-29 that no drawing uses have no location; they are kept for now, as they may match
  drawings saved only on a simulator. The cropped versions of the 5 older drawings have no
  location either, so every photo in that account is now clean. Still unchecked: other accounts, and
  copies on simulators.
- [x] **1.5 Restore from the cloud.** A new phone or a reinstall used to show an empty app. Plan approved 2026-12-27:
  `docs/superpowers/specs/2026-12-27-cloud-restore-design.md`. All three parts
  (separate accounts and item 1.7; restoring kids, drawings, dates and notes; past wallpapers) are
  built. Checked against the live project on 2026-12-27: on a wiped simulator, every kid, drawing,
  date and past wallpaper came back. That account had no parent notes, so restoring notes is only
  tested against a local stand-in server. Migration 010 went live the same day.
- [x] **1.6 One note per child.** Built 2026-12-28, tested against a local stand-in server. Each child
  has their own note for each day, and note edits that fail to send are retried at the next launch.
  Plan: `docs/superpowers/specs/2026-12-28-note-per-child-design.md`. Notes already copied between
  children stay as they are.
- [x] **1.6b Retry replaced photos.** Fixed 2026-12-28, tested against a local stand-in server. A
  replacement that failed to upload was never retried, so the cloud kept the old photo. It is now
  retried at launch, when its day is opened and before a wallpaper is made. Replacements that failed
  in earlier builds can't be detected; replacing the photo again fixes them.
- [x] **1.7 Sync child edits and deletes.** Built 2026-12-27; migration 010 went live the same day.
  Tested on an iPhone against the live project on 2026-12-29 with a made-up child: adding, renaming,
  recoloring and deleting all synced, and the delete removed the child's drawing and both photo
  files and nothing else. That child had no wallpaper, so deleting wallpapers is only tested against
  a local stand-in server.
- [x] **1.7b Keep accounts apart on one phone.** Built 2026-12-27. Each account has its own local
  store. The older shared store goes to the first account that signs in.
- [x] **1.8 Get the live wallpaper version onto `main`.** Merged 2026-12-27.
- [x] **1.9 Fix the style picker on existing installs.** An empty server list now counts as a failed
  sync, and missing styles are added.
- [x] **1.9b Sign in and run one real generation.** Done 2026-12-26 with a new email test account:
  upload, description, Watercolor wallpaper (29 seconds, 1024x2208) and Save to Photos all worked.
- [x] **1.9c Use every selected artwork.** Fixed 2026-12-26. The app uploads waiting drawings before
  generating and stops with a message if any can't upload. Collections over 16 say "Using 16 of N".
  Tested live with an interrupted upload, and the "can't upload" message against a local stand-in
  server.
- [x] **1.9d Make a fresh wallpaper when the art changes.** Fixed 2026-12-26, `generate-wallpaper`
  version 9. Added, removed or replaced drawings give a new wallpaper; unchanged ones reuse the old
  one at no cost. Tested live for added and unchanged art; removed and replaced art have only unit
  tests. An outdated wallpaper is kept, with its `period_start` cleared.
- [x] **1.10 Check artwork ownership in `describe-artwork`.** Fixed 2026-12-26, version 7. It now
  works as the signed-in user, so both the drawing's record and its file must be theirs.
- [x] **1.10b Make wallpapers private.** Fixed 2026-12-26: migration 009 and `check-wallpaper`
  version 6. Before this, anyone with the app's public key could list, download and upload
  wallpapers. Now only the child's account can open them, through links that last an hour, and
  sharing sends the image. App builds from before this share a link that stops working.
- [x] **1.10c Check file ownership in `generate-wallpaper`.** Fixed 2026-12-26, version 10. It reads
  photos as the signed-in user, so another account's file is refused.
- [x] **1.11 Test the whole loop on a real phone:** capture, describe, generate, save,
  reinstall, restore. *Done 2026-12-28 on an iPhone 13 Pro, from `main` at `d7779fe`. After
  deleting and reinstalling the app, all 8 drawings came back identical, with their notes.*
- [x] **1.12 Stop describing every photo.** Removed from the app 2026-12-29. Each saved or replaced
  photo made a paid Claude call, but neither the app nor `generate-wallpaper` used the result. Saving
  and replacing were tested against a local stand-in server. `describe-artwork` is still deployed, so
  installed builds from before this keep calling it, and descriptions can return if search or
  captions need them.

## Phase 2: ready to submit

- [ ] **2.1 Account deletion in the app.** Apple requires it for apps with accounts. *(seen)* Plan
  approved 2026-12-29: `docs/superpowers/specs/2026-12-29-account-deletion-design.md`. The server part
  is built and passes offline tests. Still to do: the warning screen and app part, then going live
  (migration 011, `delete-account`, `generate-wallpaper`) and a test with a throwaway account.
- [ ] **2.2 Terms and Privacy Policy.** Both links do nothing. This app stores children's names
  and artwork, so get the policy reviewed properly. *(seen)*
- [ ] **2.3 App icon.** The icon set has no images. *(code)*
- [ ] **2.4 Privacy manifest** for the main app. *(code)*
- [ ] **2.5 Decide on Pro for v1.** The paywall is unreachable, and it hard-codes prices and
  promises free shipping. Recommendation: ship v1 free with a server-side generation limit, and
  add the paywall later (issue 15). *(code)*
- [ ] **2.6 Turn off `mailer_autoconfirm`** (issue 29). Confirmed still on.
- [ ] **2.7 Working Help screen** with a contact address. *(seen)*

## Phase 3: pleasant to use

- [ ] **3.1 Quiet sync status.** Replace "Auth session missing." pop-ups, which return every time
  an unsynced day is opened, with a small "not backed up yet" state and automatic retry. *(seen)*
- [ ] **3.2 Tap art to view it full size.** Tapping does nothing, and cards crop the art. *(seen)*
- [ ] **3.3 Dark mode contrast.** The month picker is close to unreadable; also tab icons, the
  "All" chip, today's date, and the add and Hand up art buttons. *(seen)*
- [ ] **3.4 Large text.** Child names are cut in half and notes truncate to one line. *(seen)*
- [ ] **3.5 Camera screen layout.** White bars, and controls cut off. *(seen)*
- [x] **3.5b Wallpaper result layout.** Fixed 2026-12-26, with the "a Original" wording. A failed
  download now offers a free retry; that message has not been seen on screen.
- [ ] **3.6 Collage result.** It appears below the fold so the button seems dead, two pieces leave
  mostly blank cards, and there is no share button. *(seen)*
- [x] **3.7 Wallpaper history.** Done 2026-12-27: Past wallpapers in Hand Up Art.
- [ ] **3.8 Child names.** Autocorrect rewrote a name, blank names are accepted, and delete is
  hidden behind a long press. *(seen)*
- [ ] **3.9 Date rail** is off-centre and does not show today. *(seen)*
- [ ] **3.10 Small fixes.** "sepcial", "art,stories", no confirmation on sign-out, reminder time
  defaults to the current time, month picker stays open after a choice, system-blue buttons in
  the crop editor. *(seen)*
- [ ] **3.11 Sharper wallpapers.** The live version asks for 1024x2208, up from 640x1440 on `main`. Check
  it on a phone before closing issue 27.

## Phase 4: keep it working

- [ ] **4.1 Run the offline tests in CI.** They exist, but CI only builds the app and runs the
  backend checks. All 12 Swift logic tests and 3 Node tests pass.
- [ ] **4.1b Turn the backend tests on.** The repo has no secrets, so CI skips them and still shows
  a pass. Add `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `TEST_ACCOUNT_EMAIL` and
  `TEST_ACCOUNT_PASSWORD`.
- [ ] **4.2 Fix or update the 3 failing UI contract checks.** Two also fail on the last commit;
  `check_settings` fails only with the current uncommitted changes.
- [ ] **4.3 Add an Xcode test target** (issue 18).
- [ ] **4.4 Remove unreachable screens:** GalleryTabView, GalleryView, ChildDetailView,
  CaptureView, ShopPlaceholderView. Confirm each first.
- [ ] **4.5 Update CLAUDE.md.** It still says there are no tests or CI and that issues 9–14 are open.

## Not tested

Sign in with Apple; purchases; a real camera capture; reminder delivery; memory fonts; monthly
collections; wallpapers from more than two drawings; VoiceOver navigation; landscape and iPad; a real
phone.
