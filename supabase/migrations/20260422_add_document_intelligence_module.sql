create table if not exists public.document_ingestions (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.tenants(id) on delete cascade not null,
  source_type text not null
    check (source_type in ('image', 'pdf', 'xml')),
  status text not null default 'draft'
    check (status in ('draft', 'uploaded', 'analyzed', 'reviewed', 'imported', 'failed')),
  supplier_id uuid references public.suppliers(id) on delete set null,
  supplier_name text,
  supplier_rut text,
  document_number text,
  document_date date,
  document_total numeric(12, 2),
  currency text not null default 'CLP',
  line_count integer not null default 0,
  source_filename text,
  source_mime_type text,
  storage_path text,
  raw_payload jsonb not null default '{}'::jsonb,
  normalized_payload jsonb not null default '{}'::jsonb,
  raw_text text,
  analysis_model text,
  extraction_config_id uuid,
  error_message text,
  linked_purchase_invoice_id uuid references public.purchase_invoices(id) on delete set null,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamp with time zone,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now()
);

create index if not exists idx_document_ingestions_tenant
  on public.document_ingestions(tenant_id, created_at desc);

create index if not exists idx_document_ingestions_supplier
  on public.document_ingestions(tenant_id, supplier_id, created_at desc);

create table if not exists public.document_ingestion_files (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.tenants(id) on delete cascade not null,
  ingestion_id uuid references public.document_ingestions(id) on delete cascade not null,
  file_role text not null default 'source'
    check (file_role in ('source', 'derived', 'preview')),
  filename text not null,
  mime_type text not null,
  storage_path text,
  size_bytes bigint,
  created_at timestamp with time zone not null default now()
);

create index if not exists idx_document_ingestion_files_ingestion
  on public.document_ingestion_files(ingestion_id, created_at desc);

create table if not exists public.supplier_document_configs (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.tenants(id) on delete cascade not null,
  supplier_id uuid references public.suppliers(id) on delete cascade not null,
  method text not null
    check (method in ('image', 'pdf', 'xml')),
  is_active boolean not null default true,
  config_json jsonb not null default '{}'::jsonb,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now(),
  unique (tenant_id, supplier_id, method)
);

create index if not exists idx_supplier_document_configs_supplier
  on public.supplier_document_configs(tenant_id, supplier_id, method);

create table if not exists public.document_line_matches (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.tenants(id) on delete cascade not null,
  ingestion_id uuid references public.document_ingestions(id) on delete cascade not null,
  line_index integer not null,
  raw_description text not null,
  raw_line jsonb not null default '{}'::jsonb,
  normalized_line jsonb not null default '{}'::jsonb,
  matched_product_id uuid references public.products(id) on delete set null,
  match_score numeric(5, 2),
  candidate_product_ids jsonb not null default '[]'::jsonb,
  resolution_status text not null default 'unmatched'
    check (resolution_status in ('unmatched', 'matched', 'ignored', 'created')),
  resolution_notes text,
  resolved_by uuid references auth.users(id) on delete set null,
  resolved_at timestamp with time zone,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now()
);

create index if not exists idx_document_line_matches_ingestion
  on public.document_line_matches(ingestion_id, line_index);

create table if not exists public.document_product_aliases (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.tenants(id) on delete cascade not null,
  supplier_id uuid references public.suppliers(id) on delete cascade,
  product_id uuid references public.products(id) on delete cascade not null,
  alias text not null,
  supplier_code text,
  method text check (method in ('image', 'pdf', 'xml')),
  pack_size numeric(12, 4),
  uom text,
  confidence numeric(5, 2),
  source text not null default 'document_intelligence',
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now(),
  unique (tenant_id, supplier_id, product_id, alias)
);

create index if not exists idx_document_product_aliases_lookup
  on public.document_product_aliases(tenant_id, supplier_id, alias);

alter table public.document_ingestions
  add constraint document_ingestions_extraction_config_fkey
  foreign key (extraction_config_id)
  references public.supplier_document_configs(id)
  on delete set null;

alter table public.document_ingestions enable row level security;
alter table public.document_ingestion_files enable row level security;
alter table public.supplier_document_configs enable row level security;
alter table public.document_line_matches enable row level security;
alter table public.document_product_aliases enable row level security;

drop policy if exists "document_ingestions_select" on public.document_ingestions;
drop policy if exists "document_ingestions_insert" on public.document_ingestions;
drop policy if exists "document_ingestions_update" on public.document_ingestions;
drop policy if exists "document_ingestions_delete" on public.document_ingestions;

create policy "document_ingestions_select" on public.document_ingestions
  for select to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_ingestions_insert" on public.document_ingestions
  for insert to authenticated
  with check (tenant_id = public.user_tenant_id());

create policy "document_ingestions_update" on public.document_ingestions
  for update to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_ingestions_delete" on public.document_ingestions
  for delete to authenticated
  using (tenant_id = public.user_tenant_id());

drop policy if exists "document_ingestion_files_select" on public.document_ingestion_files;
drop policy if exists "document_ingestion_files_insert" on public.document_ingestion_files;
drop policy if exists "document_ingestion_files_update" on public.document_ingestion_files;
drop policy if exists "document_ingestion_files_delete" on public.document_ingestion_files;

create policy "document_ingestion_files_select" on public.document_ingestion_files
  for select to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_ingestion_files_insert" on public.document_ingestion_files
  for insert to authenticated
  with check (tenant_id = public.user_tenant_id());

create policy "document_ingestion_files_update" on public.document_ingestion_files
  for update to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_ingestion_files_delete" on public.document_ingestion_files
  for delete to authenticated
  using (tenant_id = public.user_tenant_id());

drop policy if exists "supplier_document_configs_select" on public.supplier_document_configs;
drop policy if exists "supplier_document_configs_insert" on public.supplier_document_configs;
drop policy if exists "supplier_document_configs_update" on public.supplier_document_configs;
drop policy if exists "supplier_document_configs_delete" on public.supplier_document_configs;

create policy "supplier_document_configs_select" on public.supplier_document_configs
  for select to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "supplier_document_configs_insert" on public.supplier_document_configs
  for insert to authenticated
  with check (tenant_id = public.user_tenant_id());

create policy "supplier_document_configs_update" on public.supplier_document_configs
  for update to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "supplier_document_configs_delete" on public.supplier_document_configs
  for delete to authenticated
  using (tenant_id = public.user_tenant_id());

drop policy if exists "document_line_matches_select" on public.document_line_matches;
drop policy if exists "document_line_matches_insert" on public.document_line_matches;
drop policy if exists "document_line_matches_update" on public.document_line_matches;
drop policy if exists "document_line_matches_delete" on public.document_line_matches;

create policy "document_line_matches_select" on public.document_line_matches
  for select to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_line_matches_insert" on public.document_line_matches
  for insert to authenticated
  with check (tenant_id = public.user_tenant_id());

create policy "document_line_matches_update" on public.document_line_matches
  for update to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_line_matches_delete" on public.document_line_matches
  for delete to authenticated
  using (tenant_id = public.user_tenant_id());

drop policy if exists "document_product_aliases_select" on public.document_product_aliases;
drop policy if exists "document_product_aliases_insert" on public.document_product_aliases;
drop policy if exists "document_product_aliases_update" on public.document_product_aliases;
drop policy if exists "document_product_aliases_delete" on public.document_product_aliases;

create policy "document_product_aliases_select" on public.document_product_aliases
  for select to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_product_aliases_insert" on public.document_product_aliases
  for insert to authenticated
  with check (tenant_id = public.user_tenant_id());

create policy "document_product_aliases_update" on public.document_product_aliases
  for update to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_product_aliases_delete" on public.document_product_aliases
  for delete to authenticated
  using (tenant_id = public.user_tenant_id());

insert into storage.buckets (id, name, public)
values ('document-intelligence', 'document-intelligence', false)
on conflict (id) do nothing;

drop policy if exists "document_intelligence_storage_select" on storage.objects;
drop policy if exists "document_intelligence_storage_insert" on storage.objects;
drop policy if exists "document_intelligence_storage_update" on storage.objects;
drop policy if exists "document_intelligence_storage_delete" on storage.objects;

create policy "document_intelligence_storage_select" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'document-intelligence'
    and (storage.foldername(name))[1] = public.user_tenant_id()::text
  );

create policy "document_intelligence_storage_insert" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'document-intelligence'
    and (storage.foldername(name))[1] = public.user_tenant_id()::text
  );

create policy "document_intelligence_storage_update" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'document-intelligence'
    and (storage.foldername(name))[1] = public.user_tenant_id()::text
  );

create policy "document_intelligence_storage_delete" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'document-intelligence'
    and (storage.foldername(name))[1] = public.user_tenant_id()::text
  );
