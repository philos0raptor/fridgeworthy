# One note per child: plan for review

Status: **approved and built 2026-12-28**. Covers working-list item 1.6.

## What a parent should get

Each child has their own note for each day. Switching from Kaia to Emma switches the note along with
the photos, and editing one never changes the other.

A successful change:

- never shows or saves one child's note under another child
- keeps everything already written
- gets every note edit to the cloud eventually, even if it was made offline

## This changes an earlier decision

The approved daily memory plan (`2026-10-20-daily-memory-entry.md`) made the note **one shared message
for the whole day**. This plan replaces that rule.

The cost: a note about the whole family ("beach day!") has to be written once per child. That is worth
it, because a repeated note is a small nuisance and an overwritten one is gone.

## What happens today

Found by reading the code; the overwriting was also seen in the app.

| Finding | Where |
|---|---|
| The day screen shows the note from the day's earliest drawing, whichever child is selected. | `DailyMemoryView.swift`, `refreshNote()` |
| Editing the note writes it to every drawing that day, for every child. | `DailyMemoryView.swift`, `commitCurrentNote()` |
| **Adding a photo also copies notes.** A new drawing takes the note on screen, so Emma's first photo of the day gets Kaia's note. | `persistPendingImagesIfNeeded()` |
| The note editor is identified by date only, so it can't tell two children apart on the same day. | `noteSessionID` |
| **A note edit that fails to reach the cloud is never sent again.** It stays on this phone, but a new phone restores the old note. The same can happen to an edit made while the photo is still uploading. | `CaptureViewModel.swift`, `updateMemoryNote()` |

Notes are already stored on each drawing, on the phone and in the cloud, and each drawing already
belongs to a child. So **this needs no database change**, and restore keeps working as it is.

## Approaches

1. **Keep notes on the drawings, but group them by child and day (recommended).** Every drawing a child
   has that day carries that child's note. Only the app changes, existing notes stay where they are,
   and deleting one photo keeps the note while the child has another that day.
2. **Store notes in their own table, one per child per day.** Tidier, and a note could exist without a
   drawing. It needs a live database change, moving existing notes, and new sync and restore code, with
   nothing extra for the parent to see.
3. **A note for each drawing.** The most detailed, but the note would change with every photo swipe, and
   parents would have more to fill in.

## The design

### Part 1: separate the notes

**One rule for finding a note.** A child's note for a day is the first non-empty note among that child's
drawings that day, earliest first. It goes in one small, tested helper that every place below uses.

**Showing.** The note follows the selected child. The screen looks the same: the child names above the
photos already show whose day it is, so the note card gets no new label.

**Editing.** A save writes only to the drawings of the child whose note was opened.

**Switching mid-edit.** The current note is saved to its own child before the screen moves to another
child, moves to another day, or opens the photo picker. The editor is identified by day and child, so a
late message from the previous child's editor is ignored.

**Adding a photo.** A new drawing takes the note its own child already has that day, or none. It no
longer uses whatever is on screen.

**Replacing a photo** already keeps that drawing's own note. No change.

### Part 2: make sure edits reach the cloud

This uses the approach already built for children's names and colours:

- An edited note is marked on the phone as waiting to be sent.
- Edits to the same drawing are sent one at a time, in order. The mark clears only if the note hasn't
  changed since it was sent.
- Waiting notes are sent again at the next launch.
- After a photo finishes uploading, a note edited in the meantime is sent too.
- A failed send no longer shows an "Upload issue" alert, because it is retried.

The mark is one new field on the phone's drawing record, off by default. Existing drawings open normally.

## Existing notes

Notes already copied between children stay as they are. The app can't tell which child a copied note was
meant for, and removing one could delete the only correct copy. After the update a parent can correct
each child's note separately.

Edits that failed to send before this update weren't recorded, so they can't be found automatically.
Editing that note again will send it.

## Not included

- A separate family note for the whole day. It can be added later if parents ask for it.
- Notes on days without a drawing.
- Showing an edit made on one phone on another phone that already has that drawing. Restore only adds
  what is missing.
- Changes to the note card's look, or to the older capture screens.

## Testing

All on the stand-in server and the separate test simulator. No live data, paid calls or real sign-in.

| Check | Expected |
|---|---|
| Two children, same day, different notes | Each child shows their own |
| Edit Emma's note | Kaia's is unchanged on the phone and the server |
| Switch child, day, or open the photo picker while typing | The text is saved to the right child |
| Add Emma's first photo on a day Kaia has a note | Emma's note is empty |
| Add Emma's second photo that day | It takes Emma's note |
| Clear Emma's note | Only Emma's is cleared, and it stays empty after a relaunch |
| Edit with the server off, then relaunch with it on | The note reaches the server |
| Edit while the photo is uploading | The final text reaches the server |
| Reinstall and restore | Each child's note comes back to the right child |
| Open data saved by the current version | Nothing is lost, and copied notes are still there |

The note-finding rule gets its own offline test. The design checks that describe a "shared" note are
updated to the new rule. Three unrelated design checks already fail (item 4.2) and stay out of scope.

## Delivery

One new branch from `main`, with a commit for each part. Nothing to deploy. The same change marks 1.6
as done, ticks 3.7 (wallpaper history, already finished), and notes in the October plan that its
shared-note rule has been replaced.
