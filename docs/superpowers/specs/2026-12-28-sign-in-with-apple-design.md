# Sign in with Apple: plan for review

Status: **approved 2026-12-28. Part 1 is built; part 2 has not started**. Covers working-list item 1.2, and 2.6 (issue 29).

## What a parent should get

Tap **Continue with Apple**, confirm with Face ID, and land in their own fridge. No password to make.
On a new phone, the same tap brings the art back.

Done when a real Apple Account signs in on a real iPhone, a new account appears in the live project,
and signing out and back in opens the same art.

## What happens today

| Finding | Where |
|---|---|
| The Release build has Apple's button, but the app has no permission to use it: there is no entitlements file. | Xcode project |
| The Debug build replaces the button with "Preview without signing in", so the real path has never run. | `SignInView.swift` |
| Apple sign-in is off in the live project, with no app IDs listed. | Live settings, read 2026-12-28 |
| **The app is signed by what looks like a free Apple team.** Its profile lasts 7 days. Apple offers Sign in with Apple only to paid members. | Local signing profile; [Apple's capability table](https://developer.apple.com/help/account/reference/supported-capabilities-ios/) |
| Release has no team set, and uses a different app ID (`com.fridgeworthy.app`) from Debug (`com.philippetrinh.fridgeworthy.dev`). | Xcode project |
| The sign-in request has no one-time code (nonce) tying Apple's reply to this attempt. | `AuthService.swift` |
| Cancelling Apple's sheet shows a red error. | `SignInView.swift` |
| After every sign-in the app rewrites the profile, blanking the name unless Apple just sent one. If that write fails, the parent is signed in but the app treats it as a failure. | `AuthService.adopt`, `upsertProfile` |
| **Anyone can register an email address they don't own**, because new email accounts are confirmed automatically. | `mailer_autoconfirm`, issue 29 |

### Why the last one matters here

Supabase joins an Apple sign-in to an existing account with the same email. It protects against
strangers by dropping *unconfirmed* sign-ins from that account, but today every email account counts as
confirmed. Someone could register a parent's address first, wait for the parent to use Apple, and share
the account that holds their children's art. This must be closed **before** Apple sign-in goes live.

## Approaches

1. **Apple's built-in sheet, and nothing else for version 1 (recommended).** Uses the code already
   started. No passwords, emails to send, or reset screens. Android or web would need another option
   later.
2. **Apple plus email.** Reaches parents who don't want to use Apple, but needs a designed sign-up,
   an email sender, and password reset. It can be added later without changing approach 1.
3. **Apple through a web page.** Works on other platforms, but it is clumsier on iPhone and Supabase says
   its secret key must be replaced every 6 months.

## The design

### Part 1: the app

- **Permission.** Add an entitlements file with Sign in with Apple, used by Debug and Release, and set
  the team for Release.
- **One-time code.** Make a fresh random code for each attempt. Apple gets its hash and Supabase gets
  the original, so a captured reply can't be reused.
- **Ask only for email.** The parent's name isn't shown anywhere, so the app stops asking for it.
- **Stop rewriting the profile.** The database already creates a profile for each new account. Removing
  the app's extra write also removes the blanked name and the false failure.
- **Clear outcomes.** Cancelling does nothing. The button is disabled while signing in. Being offline or
  a failure gets a short, plain message.
- **Debug builds show the real button.** "Preview without signing in" and "Sign in with email for
  testing" stay below it as small links, in Debug only.

The look otherwise stays the same. If you want to redesign this screen, try it in Claude design first.

### Part 2: Apple and Supabase settings

In this order. Each live change needs a separate go-ahead.

| Step | Who |
|---|---|
| 1. Confirm a paid Apple Developer Program membership, or join, and get its team ID | You |
| 2. Turn on Sign in with Apple for both app IDs, with Debug grouped under Release | You |
| 3. Turn off automatic confirmation of new email accounts | Me, live change |
| 4. Turn on the Apple provider and list both app IDs. No secret key is needed for the built-in sheet | Me, live change |
| 5. Sign in on the iPhone | You |

Step 3 also finishes item 2.6. Issue 29 says to set up an email sender and email sign-up first, but
version 1 won't offer email sign-up. The 3 existing accounts are already confirmed, so they should keep
working. New email test accounts would have to be created from the Supabase dashboard.

If the membership belongs to a different team, Debug's app ID may have to change, because an ID belongs
to one team. A changed ID installs as a **separate app**, and drawings saved only in the old one stay there.

## Your existing art

The live project has 3 accounts, all using email.

- **If you share your email with Apple's sheet** and it matches your current account, Supabase should
  join the two and your art should appear.
- **If you choose Hide My Email**, or the addresses differ, you get a new, empty account. Nothing is
  deleted: signing in with email in a Debug build still opens the old one.

So for your own first sign-in, choose **Share My Email**. If the addresses don't match, tell me before
signing in, and I'll plan a one-time link between the accounts.

**Don't try this first on your main simulator.** Its family drawings are saved only there, and drawings
from before accounts were separated go to the first account that signs in. Use the iPhone.

## Not included

- Email sign-up and password reset.
- Deleting an account (2.1). Apple also expects the app to cancel its Apple sign-in at that point, which
  will need a private key from your developer account. Reacting when a parent removes the app in their
  Apple settings belongs with that work.
- The Terms and Privacy links (2.2) and the typos on this screen (3.10).
- The wider real-phone test (1.11), which comes next.

## Testing

| Check | Where | Expected |
|---|---|---|
| One-time code is new each time and hashed correctly | Offline test | Pass |
| The app sends the original code and no name | Stand-in server | Correct request |
| Supabase refuses or can't be reached | Stand-in server | Plain message, still signed out |
| Cancel Apple's sheet | iPhone | No error |
| Debug and Release builds | Mac | Both build, and both contain the permission |
| Email account made with someone else's address | Live settings | No longer confirmed automatically |
| First real sign-in | iPhone, live | New account and profile, or your old art if the emails match |
| Sign out, then in again | iPhone, live | Same account, same art |
| Sign in with email in Debug | Simulator, live | Existing accounts still work |

Only you can do the Apple sign-in itself. None of this uses paid AI calls.

## Delivery

One branch from `main`. Part 1 can be built and mostly tested before the membership is sorted out. But a
free team can't sign an app with this permission, so **Part 1 shouldn't be merged until step 1 is
done**, or iPhone builds would stop working.

## Calls I made for you to check

- Apple only for version 1, with no email sign-up.
- The app stops asking for the parent's name.
- Automatic email confirmation goes off before Apple goes on.
