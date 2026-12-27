# OpenAI wallpaper setup

The iOS app calls `generate-wallpaper` and polls `check-wallpaper`. The first function now edits the selected period's prepared artwork images with OpenAI GPT Image 2.5 Sunburst. The result is saved in the `wallpapers` bucket and returned through the existing wallpaper status response. The app waits up to six minutes for generation before showing a delayed status message.

## Deployment

1. Use the Supabase project whose URL is configured in the iOS app's gitignored `Secrets.swift`. Link this checkout with `supabase link --project-ref <project-ref>`.
2. Run `supabase db push` to apply `006_openai_wallpaper_jobs.sql`.
3. Set `OPENAI_API_KEY` as a Supabase Edge Function secret for that project in the Supabase dashboard. The function also accepts the existing `Openai` secret name. Never put the key in the iOS app, repository, or a command saved in shell history. The project may need OpenAI API organization verification for GPT Image access.
4. Deploy both functions: `supabase functions deploy generate-wallpaper check-wallpaper`.
5. In a signed-in build, add a new child and two or three artworks, open Hand up art, choose that period and Watercolor Garden, and generate. Check that the wallpaper row transitions `processing → complete`, the preview loads, and Save to Photos works. Repeat with a period containing no artwork; it should show a clear error. The debug "Preview without signing in" mode does not upload children or artwork; use its visible email sign-in control for this test.

The original collage is rendered by the app and does not call OpenAI. The server selects at most 16 artworks, evenly spread through a larger collection, because the Image Edits API accepts at most 16 input images. The database records the exact IDs sent to OpenAI. A second request for the same child, style, and period reuses a processing or complete job. A failed job can be retried.

## Current limits

- This changes the existing generation path. Weekly or monthly automatic scheduling is a separate feature; the current UI still starts generation when the parent taps Generate.
- The prompt asks the model to preserve handwriting, but model output is not a pixel-exact copy. Exact lettering will require a later compositing pass from the untouched photo.
- Usage columns store the API's input and output token counts. Measure real request charges before setting production budgets.
- The wallpaper bucket currently serves public, hard-to-guess URLs. Review storage privacy before production launch.
