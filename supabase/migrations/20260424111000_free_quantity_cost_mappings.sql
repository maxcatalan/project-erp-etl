create or replace function public.document_intelligence_free_qty_cost_mappings(
  p_config jsonb
)
returns jsonb
language plpgsql
immutable
as $$
declare
  next_mappings jsonb;
begin
  select coalesce(
    jsonb_agg(
      case
        when elem->>'erpColumn' = 'Cantidad'
             and elem->>'type' = 'formula'
             and elem->>'formula' ~ '^\{invoice\.[^}]+\} \* \{mapping\.vendorPackSize\}$' then
          jsonb_build_object(
            'erpColumn', 'Cantidad',
            'type', 'invoice',
            'invoiceColumn', substring(elem->>'formula' from '^\{invoice\.([^}]+)\} \* \{mapping\.vendorPackSize\}$')
          )
        when elem->>'erpColumn' = 'Costo Unitario'
             and elem->>'type' = 'formula'
             and elem->>'formula' ~ '^\{invoice\.[^}]+\} / \{mapping\.vendorPackSize\}$' then
          jsonb_build_object(
            'erpColumn', 'Costo Unitario',
            'type', 'invoice',
            'invoiceColumn', substring(elem->>'formula' from '^\{invoice\.([^}]+)\} / \{mapping\.vendorPackSize\}$')
          )
        when elem->>'erpColumn' = 'Costo Unitario'
             and elem->>'type' = 'formula'
             and elem->>'formula' ~ '^\{invoice\.[^}]+\} / \{invoice\.[^}]+\} / \{mapping\.vendorPackSize\}$' then
          jsonb_set(
            elem,
            '{formula}',
            to_jsonb(regexp_replace(elem->>'formula', ' / \{mapping\.vendorPackSize\}$', '')),
            true
          )
        else elem
      end
      order by ord
    ),
    '[]'::jsonb
  )
  into next_mappings
  from jsonb_array_elements(coalesce(p_config->'columnMappings', '[]'::jsonb))
    with ordinality as t(elem, ord);

  return jsonb_set(p_config, '{columnMappings}', next_mappings, true);
end;
$$;

update public.supplier_document_configs
set
  config_json = public.document_intelligence_free_qty_cost_mappings(config_json),
  updated_at = now()
where config_json ? 'columnMappings';
