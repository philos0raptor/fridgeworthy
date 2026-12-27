-- Swift UUID.uuidString uses uppercase A-F; Postgres auth.uid()::text uses lowercase.
-- Compare UUID path prefixes without case sensitivity so existing app builds can upload.
alter policy "Users can upload own artworks" on storage.objects
    with check (
        bucket_id = 'artworks'
        and lower((storage.foldername(name))[1]) = auth.uid()::text
    );

alter policy "Users can view own artworks" on storage.objects
    using (
        bucket_id = 'artworks'
        and lower((storage.foldername(name))[1]) = auth.uid()::text
    );

alter policy "Users can delete own artworks" on storage.objects
    using (
        bucket_id = 'artworks'
        and lower((storage.foldername(name))[1]) = auth.uid()::text
    );
