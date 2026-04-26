alter table public.supplier_document_configs
  add column if not exists erp_id uuid references public.document_intelligence_erps(id) on delete cascade;

do $$
begin
  if exists (
    select 1
    from pg_constraint
    where conname = 'supplier_document_configs_tenant_id_supplier_id_method_key'
      and conrelid = 'public.supplier_document_configs'::regclass
  ) then
    alter table public.supplier_document_configs
      drop constraint supplier_document_configs_tenant_id_supplier_id_method_key;
  end if;
end $$;

drop index if exists idx_supplier_document_configs_unique_pair;

create unique index if not exists idx_supplier_document_configs_unique_pair
  on public.supplier_document_configs (
    tenant_id,
    supplier_id,
    coalesce(erp_id, '00000000-0000-0000-0000-000000000000'::uuid),
    method
  );
