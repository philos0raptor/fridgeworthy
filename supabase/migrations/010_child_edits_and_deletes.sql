-- The colour a parent picks for a child was only ever kept on the phone.
alter table public.children
    add column if not exists color_index smallint check (color_index >= 0);

comment on column public.children.color_index is
    'Index into the app''s child palette. Null means the colour follows the child''s position.';

-- Deleting a child must also delete their wallpaper files, but 009 only let parents read them.
-- The files have to go before the child's row, because ownership is checked through it.
drop policy if exists "Users can delete own wallpaper files" on storage.objects;
create policy "Users can delete own wallpaper files"
    on storage.objects for delete to authenticated
    using (
        bucket_id = 'wallpapers'
        and lower((storage.foldername(name))[1]) in (
            select id::text from public.children where profile_id = auth.uid()
        )
    );
