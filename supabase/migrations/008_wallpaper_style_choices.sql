-- Keep historical style rows for wallpapers already generated with them.
-- The current iOS picker shows only the four approved slugs.
update public.style_templates
set name = 'Watercolor',
    description = 'Soft color washes around the child''s original shapes and lines',
    sort_order = 1
where slug = 'watercolor-garden';

update public.style_templates
set name = 'Pencil Sketch',
    description = 'Graphite lines and gentle shading on warm paper',
    sort_order = 2
where slug = 'pencil-sketch';

insert into public.style_templates
    (slug, name, description, prompt_template, negative_prompt, tier, sort_order)
values
    (
        'original', 'Original',
        'One composition from all the artwork, keeping the child''s marks and colors',
        'Combine the artwork into one cohesive portrait composition without applying a new art style.',
        'watermark, logo, photographed tabletop', 'free', 0
    ),
    (
        'muted-oil-paint', 'Muted Oil Paint',
        'Soft brushwork in muted blues, dusty pinks, ochre, sage, and terracotta',
        'Combine the artwork into one cohesive portrait oil painting with expressive brushwork and a muted palette of blues, dusty pinks, ochre, sage, and terracotta.',
        'watermark, logo, photographed tabletop', 'free', 3
    )
on conflict (slug) do update set
    name = excluded.name,
    description = excluded.description,
    prompt_template = excluded.prompt_template,
    negative_prompt = excluded.negative_prompt,
    tier = excluded.tier,
    sort_order = excluded.sort_order;
