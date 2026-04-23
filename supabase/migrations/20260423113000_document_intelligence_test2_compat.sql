create table if not exists public.document_intelligence_erps (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.tenants(id) on delete cascade not null,
  name text not null,
  columns jsonb not null default '[]'::jsonb,
  is_default boolean not null default false,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now()
);

create index if not exists idx_document_intelligence_erps_tenant
  on public.document_intelligence_erps(tenant_id, name);

create table if not exists public.document_intelligence_vendor_profiles (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.tenants(id) on delete cascade not null,
  supplier_id uuid references public.suppliers(id) on delete cascade not null,
  name text not null,
  invoice_name text,
  rut text,
  methods jsonb not null default '{}'::jsonb,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now(),
  unique (tenant_id, supplier_id)
);

create index if not exists idx_document_intelligence_vendor_profiles_supplier
  on public.document_intelligence_vendor_profiles(tenant_id, supplier_id);

alter table public.supplier_document_configs
  add column if not exists erp_id uuid references public.document_intelligence_erps(id) on delete cascade;

alter table public.document_ingestions
  add column if not exists erp_id uuid references public.document_intelligence_erps(id) on delete set null;

drop index if exists idx_supplier_document_configs_unique_pair;

do $$
begin
  if exists (
    select 1
    from pg_constraint
    where conname = 'supplier_document_configs_tenant_id_supplier_id_method_key'
  ) then
    alter table public.supplier_document_configs
      drop constraint supplier_document_configs_tenant_id_supplier_id_method_key;
  end if;
end $$;

create unique index if not exists idx_supplier_document_configs_unique_pair
  on public.supplier_document_configs(
    tenant_id,
    supplier_id,
    coalesce(erp_id, '00000000-0000-0000-0000-000000000000'::uuid),
    method
  );

drop index if exists idx_supplier_document_configs_supplier;
create index if not exists idx_supplier_document_configs_supplier
  on public.supplier_document_configs(tenant_id, supplier_id, erp_id, method);

create index if not exists idx_document_ingestions_erp
  on public.document_ingestions(tenant_id, erp_id, created_at desc);

alter table public.document_intelligence_erps enable row level security;
alter table public.document_intelligence_vendor_profiles enable row level security;

drop policy if exists "document_intelligence_erps_select" on public.document_intelligence_erps;
drop policy if exists "document_intelligence_erps_insert" on public.document_intelligence_erps;
drop policy if exists "document_intelligence_erps_update" on public.document_intelligence_erps;
drop policy if exists "document_intelligence_erps_delete" on public.document_intelligence_erps;

create policy "document_intelligence_erps_select" on public.document_intelligence_erps
  for select to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_intelligence_erps_insert" on public.document_intelligence_erps
  for insert to authenticated
  with check (tenant_id = public.user_tenant_id());

create policy "document_intelligence_erps_update" on public.document_intelligence_erps
  for update to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_intelligence_erps_delete" on public.document_intelligence_erps
  for delete to authenticated
  using (tenant_id = public.user_tenant_id());

drop policy if exists "document_intelligence_vendor_profiles_select" on public.document_intelligence_vendor_profiles;
drop policy if exists "document_intelligence_vendor_profiles_insert" on public.document_intelligence_vendor_profiles;
drop policy if exists "document_intelligence_vendor_profiles_update" on public.document_intelligence_vendor_profiles;
drop policy if exists "document_intelligence_vendor_profiles_delete" on public.document_intelligence_vendor_profiles;

create policy "document_intelligence_vendor_profiles_select" on public.document_intelligence_vendor_profiles
  for select to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_intelligence_vendor_profiles_insert" on public.document_intelligence_vendor_profiles
  for insert to authenticated
  with check (tenant_id = public.user_tenant_id());

create policy "document_intelligence_vendor_profiles_update" on public.document_intelligence_vendor_profiles
  for update to authenticated
  using (tenant_id = public.user_tenant_id());

create policy "document_intelligence_vendor_profiles_delete" on public.document_intelligence_vendor_profiles
  for delete to authenticated
  using (tenant_id = public.user_tenant_id());
