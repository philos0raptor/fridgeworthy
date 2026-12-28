-- Wallpapers are made from children's drawings, but 001 left their bucket public and its
-- policies open to everyone: anyone holding the app's public key could list, download and
-- upload files. Only the child's own account may read them now, through signed URLs.
-- The generator writes with the service role, which bypasses these policies.
update storage.buckets set public = false where id = 'wallpapers';

drop policy if exists "Anyone can view wallpapers" on storage.objects;
drop policy if exists "Service can upload wallpapers" on storage.objects;

-- Paths are {child_id}/{wallpaper_id}.{extension}.
drop policy if exists "Users can view own wallpaper files" on storage.objects;
create policy "Users can view own wallpaper files"
    on storage.objects for select to authenticated
    using (
        bucket_id = 'wallpapers'
        and lower((storage.foldername(name))[1]) in (
            select id::text from public.children where profile_id = auth.uid()
        )
    );
