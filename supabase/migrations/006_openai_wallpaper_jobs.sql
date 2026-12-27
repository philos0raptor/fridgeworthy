-- Record the collection used by each image edit and prevent double billing.
alter table public.wallpapers
    add column if not exists period_start timestamptz,
    add column if not exists period_end timestamptz,
    add column if not exists generation_provider text,
    add column if not exists generation_model text,
    add column if not exists generation_input_tokens integer,
    add column if not exists generation_output_tokens integer;

create unique index if not exists wallpapers_one_active_job_per_period
    on public.wallpapers (child_id, style_template_id, period_start, period_end)
    where period_start is not null and status in ('processing', 'complete');

-- The original policy's unconditional true expression also applied to ordinary users.
drop policy if exists "Service role can update wallpapers" on public.wallpapers;
create policy "Service role can update wallpapers"
    on public.wallpapers for update to service_role
    using (true)
    with check (true);
