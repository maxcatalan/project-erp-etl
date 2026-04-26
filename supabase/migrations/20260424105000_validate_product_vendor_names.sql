create or replace function public.validate_product_vendor_names(
  p_vendor_names jsonb
)
returns boolean
language plpgsql
immutable
as $$
declare
  alias jsonb;
  pack_size jsonb;
  tax jsonb;
  cost jsonb;
  alias_name text;
  supplier_name text;
  method_name text;
  alias_key text;
  alias_keys text[] := array[]::text[];
  unit_type text;
  uom_keys text[];
  default_count integer;
  tax_code text;
  tax_keys text[];
  quantity_text text;
  cost_name text;
  rate_text text;
begin
  if p_vendor_names is null or jsonb_typeof(p_vendor_names) <> 'array' then
    return false;
  end if;

  for alias in select value from jsonb_array_elements(p_vendor_names)
  loop
    uom_keys := array[]::text[];
    tax_keys := array[]::text[];
    default_count := 0;

    if jsonb_typeof(alias) = 'string' then
      alias_name := btrim(alias #>> '{}');
      supplier_name := '';
      method_name := '';
    elsif jsonb_typeof(alias) = 'object' then
      alias_name := btrim(coalesce(alias->>'name', ''));
      supplier_name := btrim(coalesce(alias->>'supplier', alias->>'supplier_name', ''));
      method_name := btrim(coalesce(alias->>'method', ''));
    else
      return false;
    end if;

    if alias_name = '' then
      return false;
    end if;

    if method_name <> '' and method_name not in ('image', 'pdf', 'xml') then
      return false;
    end if;

    alias_key := lower(alias_name) || '|' || lower(supplier_name) || '|' || lower(method_name);
    if alias_key = any(alias_keys) then
      return false;
    end if;
    alias_keys := array_append(alias_keys, alias_key);

    if jsonb_typeof(alias) = 'object' then
      if alias ? 'impuestosAdicionales' then
        if jsonb_typeof(alias->'impuestosAdicionales') <> 'array' then
          return false;
        end if;
        for tax in select value from jsonb_array_elements(alias->'impuestosAdicionales')
        loop
          tax_code := coalesce(tax->>'tipoImp', tax->>'tipo_imp');
          if tax_code is null or tax_code !~ '^[0-9]+$' then
            return false;
          end if;
          if tax_code = any(tax_keys) then
            return false;
          end if;
          tax_keys := array_append(tax_keys, tax_code);
        end loop;
      end if;

      if not (alias ? 'packSizes') or jsonb_typeof(alias->'packSizes') <> 'array' then
        return false;
      end if;

      for pack_size in select value from jsonb_array_elements(alias->'packSizes')
      loop
        if jsonb_typeof(pack_size) <> 'object' then
          return false;
        end if;

        unit_type := btrim(coalesce(pack_size->>'unitType', pack_size->>'unit_type', ''));
        if unit_type = '' then
          default_count := default_count + 1;
        elsif lower(unit_type) = any(uom_keys) then
          return false;
        else
          uom_keys := array_append(uom_keys, lower(unit_type));
        end if;

        quantity_text := pack_size->>'quantity';
        if quantity_text is not null and btrim(quantity_text) <> '' then
          if quantity_text !~ '^[0-9]+(\.[0-9]+)?$' or quantity_text::numeric <= 0 then
            return false;
          end if;
        end if;

        if pack_size ? 'otrosCostos' then
          if jsonb_typeof(pack_size->'otrosCostos') <> 'array' then
            return false;
          end if;
          for cost in select value from jsonb_array_elements(pack_size->'otrosCostos')
          loop
            if jsonb_typeof(cost) <> 'object' then
              return false;
            end if;
            cost_name := btrim(coalesce(cost->>'name', ''));
            rate_text := cost->>'rate';
            if cost_name = '' then
              return false;
            end if;
            if rate_text is not null
               and btrim(rate_text) <> ''
               and rate_text !~ '^-?[0-9]+(\.[0-9]+)?$' then
              return false;
            end if;
          end loop;
        end if;
      end loop;

      if default_count <> 1 then
        return false;
      end if;
    end if;
  end loop;

  return true;
end;
$$;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.products'::regclass
      and conname = 'products_vendor_names_test2_shape_check'
  ) then
    alter table public.products
      add constraint products_vendor_names_test2_shape_check
      check (public.validate_product_vendor_names(vendor_names))
      not valid;
  end if;
end $$;

create or replace function public.sync_product_dte_mapping_cache()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  alias_text text;
begin
  if new.vendor_names is null then
    new.vendor_names := '[]'::jsonb;
  end if;

  select string_agg(coalesce(alias_item->>'name', alias_item #>> '{}'), ' ')
    into alias_text
  from jsonb_array_elements(new.vendor_names) alias_item;

  new.dte_aliases := coalesce(new.vendor_names, '[]'::jsonb);

  select coalesce(
           jsonb_agg(
             jsonb_strip_nulls(
               jsonb_build_object(
                 'alias', coalesce(alias_item->>'name', alias_item #>> '{}'),
                 'unitType', pack_item->>'unitType',
                 'quantity', pack_item->'quantity',
                 'otrosCostos', coalesce(pack_item->'otrosCostos', '[]'::jsonb)
               )
             )
           ),
           '[]'::jsonb
         )
    into new.dte_pack_sizes
  from jsonb_array_elements(new.vendor_names) alias_item
  cross join lateral jsonb_array_elements(
    case
      when jsonb_typeof(alias_item) = 'object'
       and jsonb_typeof(alias_item->'packSizes') = 'array'
        then alias_item->'packSizes'
      else '[]'::jsonb
    end
  ) pack_item;

  new.dte_match_key := lower(
    regexp_replace(
      concat_ws(
        ' ',
        nullif(new.name, ''),
        nullif(new.sku, ''),
        nullif(new.barcode, ''),
        nullif(new.supplier_code, ''),
        nullif(new.supplier_name, ''),
        nullif(alias_text, '')
      ),
      '\s+',
      ' ',
      'g'
    )
  );

  return new;
end;
$$;

drop trigger if exists trg_sync_product_dte_mapping_cache
  on public.products;

create trigger trg_sync_product_dte_mapping_cache
before insert or update of name, sku, barcode, supplier_code, supplier_name, vendor_names
on public.products
for each row
execute function public.sync_product_dte_mapping_cache();
