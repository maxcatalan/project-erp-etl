alter table public.products
  add column if not exists vendor_names jsonb not null default '[]'::jsonb,
  add column if not exists impuestos_adicionales jsonb not null default '[]'::jsonb,
  add column if not exists otros_costos jsonb not null default '[]'::jsonb,
  add column if not exists document_intelligence_metadata jsonb not null default '{}'::jsonb;

alter table public.document_product_aliases
  add column if not exists supplier_name text,
  add column if not exists alias_type text not null default 'vendor_name',
  add column if not exists pack_sizes jsonb not null default '[]'::jsonb,
  add column if not exists impuestos_adicionales jsonb not null default '[]'::jsonb,
  add column if not exists otros_costos jsonb not null default '[]'::jsonb,
  add column if not exists alias_payload jsonb not null default '{}'::jsonb,
  add column if not exists is_primary boolean not null default false;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.document_product_aliases'::regclass
      and conname = 'document_product_aliases_alias_type_check'
  ) then
    alter table public.document_product_aliases
      add constraint document_product_aliases_alias_type_check
      check (alias_type in ('vendor_name'));
  end if;
end $$;

update public.document_product_aliases alias
set supplier_name = suppliers.name
from public.suppliers suppliers
where alias.supplier_id = suppliers.id
  and coalesce(alias.supplier_name, '') = '';

update public.document_product_aliases
set pack_sizes = jsonb_build_array(
  jsonb_build_object(
    'unitType', coalesce(uom, ''),
    'quantity', pack_size,
    'otrosCostos', coalesce(otros_costos, '[]'::jsonb)
  )
)
where (
    pack_sizes is null
    or jsonb_typeof(pack_sizes) <> 'array'
    or pack_sizes = '[]'::jsonb
  )
  and (pack_size is not null or coalesce(uom, '') <> '');

update public.document_product_aliases
set alias_payload = jsonb_strip_nulls(
  jsonb_build_object(
    'name', alias,
    'supplier', coalesce(supplier_name, ''),
    'method', method,
    'impuestosAdicionales', coalesce(impuestos_adicionales, '[]'::jsonb),
    'packSizes', coalesce(pack_sizes, '[]'::jsonb)
  )
)
where alias_payload = '{}'::jsonb;

create or replace function public.refresh_document_product_test2_compat(
  p_product_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_vendor_names jsonb := '[]'::jsonb;
begin
  if p_product_id is null then
    return;
  end if;

  select coalesce(
           jsonb_agg(
             jsonb_strip_nulls(
               jsonb_build_object(
                 'id', alias.id,
                 'name', alias.alias,
                 'supplierId', alias.supplier_id,
                 'supplier', coalesce(alias.supplier_name, supplier.name, ''),
                 'supplierCode', alias.supplier_code,
                 'method', coalesce(alias.method, ''),
                 'isPrimary', coalesce(alias.is_primary, false),
                 'impuestosAdicionales', coalesce(alias.impuestos_adicionales, '[]'::jsonb),
                 'packSizes', coalesce(alias.pack_sizes, '[]'::jsonb),
                 'otrosCostos', coalesce(alias.otros_costos, '[]'::jsonb)
               )
             )
             order by alias.is_primary desc, alias.updated_at desc, alias.created_at desc, alias.alias asc
           ),
           '[]'::jsonb
         )
    into v_vendor_names
  from public.document_product_aliases alias
  left join public.suppliers supplier
    on supplier.id = alias.supplier_id
  where alias.product_id = p_product_id
    and alias.alias_type = 'vendor_name';

  update public.products
     set vendor_names = v_vendor_names
   where id = p_product_id;
end;
$$;

create or replace function public.trg_refresh_document_product_test2_compat()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.refresh_document_product_test2_compat(
    case when tg_op = 'DELETE' then old.product_id else new.product_id end
  );

  if tg_op = 'UPDATE'
     and old.product_id is distinct from new.product_id then
    perform public.refresh_document_product_test2_compat(old.product_id);
  end if;

  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_refresh_document_product_test2_compat
  on public.document_product_aliases;

create trigger trg_refresh_document_product_test2_compat
after insert or update or delete
on public.document_product_aliases
for each row
execute function public.trg_refresh_document_product_test2_compat();

do $$
declare
  product_row record;
begin
  for product_row in
    select id from public.products
  loop
    perform public.refresh_document_product_test2_compat(product_row.id);
  end loop;
end $$;

create or replace view public.document_intelligence_test2_products_v as
select
  products.id,
  products.tenant_id,
  products.name,
  products.sku,
  products.barcode,
  products.price,
  products.cost,
  products.supplier_id,
  products.supplier_name,
  products.supplier_code,
  products.manufacturer_sku,
  products.purchase_treatment,
  products.product_type,
  products.is_active,
  coalesce(products.vendor_names, '[]'::jsonb) as "vendorNames",
  coalesce(products.impuestos_adicionales, '[]'::jsonb) as "impuestosAdicionales",
  coalesce(products.otros_costos, '[]'::jsonb) as "otrosCostos",
  coalesce(products.document_intelligence_metadata, '{}'::jsonb) as "documentIntelligenceMetadata",
  products.created_at,
  products.updated_at
from public.products;

create or replace view public.document_intelligence_test2_vendors_v as
select
  suppliers.id,
  suppliers.tenant_id,
  suppliers.id as "supplierId",
  suppliers.name,
  coalesce(profiles.invoice_name, suppliers.name) as "invoiceName",
  coalesce(profiles.rut, suppliers.rut) as rut,
  coalesce(profiles.methods, '{}'::jsonb) as methods,
  suppliers.created_at,
  suppliers.updated_at
from public.suppliers suppliers
left join public.document_intelligence_vendor_profiles profiles
  on profiles.supplier_id = suppliers.id;

create or replace view public.document_intelligence_test2_erps_v as
select
  id,
  tenant_id,
  name,
  columns,
  is_default as "isDefault",
  created_at,
  updated_at
from public.document_intelligence_erps;

create or replace view public.document_intelligence_test2_extraction_configs_v as
select
  configs.id,
  configs.tenant_id,
  configs.supplier_id as "vendorId",
  configs.erp_id as "erpId",
  configs.method,
  configs.is_active as "isActive",
  coalesce(configs.config_json, '{}'::jsonb) as config,
  configs.config_json->'fields' as fields,
  configs.config_json->'columnConfig' as "columnConfig",
  configs.config_json->'rowFilters' as "rowFilters",
  configs.config_json->'matchingColumn' as "matchingColumn",
  configs.config_json->'uomMatchingColumn' as "uomMatchingColumn",
  configs.config_json->'variables' as variables,
  configs.config_json->'columnMappings' as "columnMappings",
  configs.config_json->'totalValueColumns' as "totalValueColumns",
  configs.config_json->'matchingConfig' as "matchingConfig",
  configs.created_at,
  configs.updated_at
from public.supplier_document_configs configs;

grant select on public.document_intelligence_test2_products_v to authenticated;
grant select on public.document_intelligence_test2_vendors_v to authenticated;
grant select on public.document_intelligence_test2_erps_v to authenticated;
grant select on public.document_intelligence_test2_extraction_configs_v to authenticated;
