-- A deleted account's sign-in keeps working until it expires, up to an hour later, and this rule
-- checked only the folder name. Another phone could still upload a photo that nobody owns.
-- Every account has a profile, and it is deleted with the account.
alter policy "Users can upload own artworks" on storage.objects
    with check (
        bucket_id = 'artworks'
        and lower((storage.foldername(name))[1]) = auth.uid()::text
        and exists (select 1 from public.profiles where id = auth.uid())
    );
