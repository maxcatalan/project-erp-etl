alter table public.document_line_matches
  add column if not exists raw_line jsonb not null default '{}'::jsonb,
  add column if not exists normalized_line jsonb not null default '{}'::jsonb,
  add column if not exists candidate_product_ids jsonb not null default '[]'::jsonb,
  add column if not exists resolved_by uuid references auth.users(id) on delete set null,
  add column if not exists resolved_at timestamp with time zone;
