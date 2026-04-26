alter table public.products
  add column if not exists dte_aliases jsonb not null default '[]'::jsonb,
  add column if not exists dte_pack_sizes jsonb not null default '[]'::jsonb,
  add column if not exists dte_match_key text,
  add column if not exists dte_mapping_enabled boolean not null default true;

create index if not exists idx_products_dte_mapping_enabled
  on public.products (dte_mapping_enabled)
  where dte_mapping_enabled = true;

create index if not exists idx_products_dte_match_key
  on public.products using btree (dte_match_key);

update public.products
set dte_match_key = lower(
  regexp_replace(
    concat_ws(
      ' ',
      nullif(name, ''),
      nullif(sku, ''),
      nullif(barcode, ''),
      nullif(supplier_code, ''),
      nullif(supplier_name, '')
    ),
    '\s+',
    ' ',
    'g'
  )
)
where dte_match_key is null;

with alias_payloads as (
  select
    product_id,
    jsonb_agg(
      jsonb_strip_nulls(
        jsonb_build_object(
          'id', id,
          'name', alias,
          'supplierId', supplier_id,
          'supplier', supplier_name,
          'supplierCode', supplier_code,
          'method', method,
          'isPrimary', is_primary,
          'packSizes', coalesce(pack_sizes, '[]'::jsonb)
        )
      )
      order by is_primary desc, updated_at desc
    ) as aliases
  from public.document_product_aliases
  where alias_type = 'vendor_name'
  group by product_id
)
update public.products p
set dte_aliases = alias_payloads.aliases
from alias_payloads
where p.id = alias_payloads.product_id
  and p.dte_aliases = '[]'::jsonb;

with pack_payloads as (
  select
    product_id,
    jsonb_agg(
      jsonb_strip_nulls(
        jsonb_build_object(
          'alias', alias,
          'unitType', ps.pack_size->>'unitType',
          'quantity', ps.pack_size->'quantity',
          'otrosCostos', coalesce(ps.pack_size->'otrosCostos', '[]'::jsonb)
        )
      )
      order by updated_at desc
    ) as pack_sizes
  from public.document_product_aliases dpa
  cross join lateral jsonb_array_elements(coalesce(dpa.pack_sizes, '[]'::jsonb)) as ps(pack_size)
  where alias_type = 'vendor_name'
  group by product_id
)
update public.products p
set dte_pack_sizes = pack_payloads.pack_sizes
from pack_payloads
where p.id = pack_payloads.product_id
  and p.dte_pack_sizes = '[]'::jsonb;

with alias_text as (
  select product_id, string_agg(alias, ' ') as aliases
  from public.document_product_aliases
  where alias_type = 'vendor_name'
  group by product_id
)
update public.products p
set dte_match_key = lower(
  regexp_replace(
    concat_ws(
      ' ',
      nullif(p.name, ''),
      nullif(p.sku, ''),
      nullif(p.barcode, ''),
      nullif(p.supplier_code, ''),
      nullif(p.supplier_name, ''),
      nullif(alias_text.aliases, '')
    ),
    '\s+',
    ' ',
    'g'
  )
)
from alias_text
where p.id = alias_text.product_id;
