alter table public.products
  add column if not exists supplier_name text;
