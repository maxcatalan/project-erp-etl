create table if not exists public.supplier_document_configs_erp_migration_backup (
  id uuid primary key,
  backed_up_at timestamptz not null default now(),
  row_data jsonb not null
);

insert into public.supplier_document_configs_erp_migration_backup (id, row_data)
select id, to_jsonb(supplier_document_configs.*)
from public.supplier_document_configs
on conflict (id) do nothing;

create or replace function public.document_intelligence_normalized_erp_key(
  p_value text
)
returns text
language sql
immutable
as $$
  select regexp_replace(
    translate(lower(coalesce(p_value, '')), 'áéíóúñ', 'aeioun'),
    '[^a-z0-9]',
    '',
    'g'
  );
$$;

create or replace function public.document_intelligence_first_mapping(
  p_mappings jsonb,
  p_keys text[]
)
returns jsonb
language sql
immutable
as $$
  select elem
  from jsonb_array_elements(coalesce(p_mappings, '[]'::jsonb)) elem
  where public.document_intelligence_normalized_erp_key(elem->>'erpColumn') = any(p_keys)
  limit 1;
$$;

create or replace function public.document_intelligence_retarget_mapping(
  p_mapping jsonb,
  p_erp_column text
)
returns jsonb
language sql
immutable
as $$
  select case
    when p_mapping is null then null
    else jsonb_set(p_mapping, '{erpColumn}', to_jsonb(p_erp_column), true)
  end;
$$;

create or replace function public.document_intelligence_config_to_integrated_erp(
  p_config jsonb
)
returns jsonb
language plpgsql
immutable
as $$
declare
  mappings jsonb := coalesce(p_config->'columnMappings', '[]'::jsonb);
  qty jsonb;
  unit_cost jsonb;
  line_total jsonb;
  next_mappings jsonb;
begin
  qty := public.document_intelligence_first_mapping(
    mappings,
    array['quantity', 'cantidad', 'qty']
  );
  unit_cost := public.document_intelligence_first_mapping(
    mappings,
    array['unitprice', 'unitcost', 'costounitario', 'preciounitario', 'cost', 'precio']
  );
  line_total := public.document_intelligence_first_mapping(
    mappings,
    array['linetotal', 'total', 'totalneto']
  );

  next_mappings := jsonb_build_array(
    jsonb_build_object(
      'erpColumn', 'SKU',
      'type', 'mapping',
      'mappingColumn', 'sku'
    ),
    jsonb_build_object(
      'erpColumn', 'Nombre Interno',
      'type', 'mapping',
      'mappingColumn', 'name'
    ),
    case
      when qty is not null and coalesce(qty->>'type', '') <> 'invoice' then
        public.document_intelligence_retarget_mapping(qty, 'Cantidad')
      when qty is not null and coalesce(qty->>'invoiceColumn', '') <> '' then
        jsonb_build_object(
          'erpColumn', 'Cantidad',
          'type', 'formula',
          'formula', format('{invoice.%s} * {mapping.vendorPackSize}', qty->>'invoiceColumn'),
          'decimals', 4
        )
      else
        jsonb_build_object('erpColumn', 'Cantidad', 'type', 'blank')
    end,
    case
      when unit_cost is not null and coalesce(unit_cost->>'type', '') <> 'invoice' then
        public.document_intelligence_retarget_mapping(unit_cost, 'Costo Unitario')
      when unit_cost is not null and coalesce(unit_cost->>'invoiceColumn', '') <> '' then
        jsonb_build_object(
          'erpColumn', 'Costo Unitario',
          'type', 'formula',
          'formula', format('{invoice.%s} / {mapping.vendorPackSize}', unit_cost->>'invoiceColumn'),
          'decimals', 4
        )
      when line_total is not null
           and qty is not null
           and coalesce(line_total->>'invoiceColumn', '') <> ''
           and coalesce(qty->>'invoiceColumn', '') <> '' then
        jsonb_build_object(
          'erpColumn', 'Costo Unitario',
          'type', 'formula',
          'formula', format(
            '{invoice.%s} / {invoice.%s} / {mapping.vendorPackSize}',
            line_total->>'invoiceColumn',
            qty->>'invoiceColumn'
          ),
          'decimals', 4
        )
      else
        jsonb_build_object('erpColumn', 'Costo Unitario', 'type', 'blank')
    end
  );

  return jsonb_set(
    jsonb_set(p_config, '{columnMappings}', next_mappings, true),
    '{erpId}',
    'null'::jsonb,
    true
  );
end;
$$;

with ranked as (
  select
    id,
    row_number() over (
      partition by tenant_id, supplier_id, method
      order by is_active desc, updated_at desc, created_at desc, id desc
    ) as rn
  from public.supplier_document_configs
)
delete from public.supplier_document_configs c
using ranked r
where c.id = r.id
  and r.rn > 1;

update public.supplier_document_configs
set
  erp_id = null,
  config_json = public.document_intelligence_config_to_integrated_erp(config_json),
  updated_at = now();
