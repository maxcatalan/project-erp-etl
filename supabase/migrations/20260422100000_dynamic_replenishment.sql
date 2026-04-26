-- Dynamic Inventory Replenishment System
-- Adds service-level-based min/max calculation to products

-- 1. Add replenishment fields to products
alter table products
  add column if not exists lead_time_days        integer       not null default 7,
  add column if not exists service_level_target  numeric(4,2)  not null default 0.95
    check (service_level_target > 0 and service_level_target < 1),
  add column if not exists review_period_days    integer       not null default 30,
  add column if not exists avg_daily_sales       numeric(12,4) not null default 0,
  add column if not exists std_dev_sales         numeric(12,4) not null default 0,
  add column if not exists is_replenishment_enabled boolean    not null default false,
  add column if not exists replenishment_override   boolean    not null default false,
  add column if not exists replenishment_last_updated timestamp with time zone;

comment on column products.lead_time_days           is 'Days from order to delivery for this product';
comment on column products.service_level_target     is '0.95 = 95% in-stock rate target';
comment on column products.is_replenishment_enabled is 'Opt-in per product. False = manual min/max only';
comment on column products.replenishment_override   is 'True = skip this SKU in automation runs';

-- 2. Staging table for suggestions (human reviews before commit)
create table if not exists replenishment_suggestions (
  id                  uuid primary key default gen_random_uuid(),
  tenant_id           uuid references tenants(id) on delete cascade not null,
  product_id          uuid references products(id) on delete cascade not null,
  product_name        text not null,
  product_sku         text,
  current_min         integer not null default 0,
  current_max         integer not null default 0,
  suggested_min       integer not null,
  suggested_max       integer not null,
  avg_daily_sales     numeric(12,4) not null,
  std_dev_sales       numeric(12,4) not null,
  lead_time_days      integer not null,
  service_level_z     numeric(6,4) not null,
  safety_stock        integer not null,
  lookback_days       integer not null,
  status              text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  created_at          timestamp with time zone not null default now(),
  reviewed_at         timestamp with time zone,
  reviewed_by         uuid references user_profiles(id) on delete set null
);

create index if not exists idx_replenishment_tenant_status
  on replenishment_suggestions(tenant_id, status);

create index if not exists idx_replenishment_product
  on replenishment_suggestions(product_id);

-- RLS
alter table replenishment_suggestions enable row level security;

create policy "tenant isolation" on replenishment_suggestions
  using (tenant_id = (select tenant_id from user_profiles where id = auth.uid()))
  with check (tenant_id = (select tenant_id from user_profiles where id = auth.uid()));

-- 3. Helper: Z-score from service level target
create or replace function z_score_from_service_level(p_service_level numeric)
returns numeric language plpgsql immutable as $$
begin
  -- Common service levels mapped to Z-scores
  return case
    when p_service_level >= 0.99 then 2.326
    when p_service_level >= 0.98 then 2.054
    when p_service_level >= 0.97 then 1.881
    when p_service_level >= 0.95 then 1.645
    when p_service_level >= 0.90 then 1.282
    when p_service_level >= 0.85 then 1.036
    when p_service_level >= 0.80 then 0.842
    else 1.282
  end;
end;
$$;

-- 4. Core calculation function
create or replace function calculate_replenishment(
  p_tenant_id    uuid,
  p_lookback_days integer default 90
)
returns table (
  product_id      uuid,
  product_name    text,
  product_sku     text,
  current_min     integer,
  current_max     integer,
  avg_daily_sales numeric,
  std_dev_sales   numeric,
  lead_time_days  integer,
  service_level_z numeric,
  safety_stock    integer,
  suggested_min   integer,
  suggested_max   integer
)
language plpgsql security definer as $$
begin
  return query
  with
  -- Daily sales per product from stock_movements (OUT = sale)
  daily_sales as (
    select
      sm.product_id,
      date_trunc('day', sm.date)::date as sale_date,
      sum(sm.quantity)                  as qty_sold
    from stock_movements sm
    where sm.tenant_id = p_tenant_id
      and sm.type = 'OUT'
      and sm.date >= now() - (p_lookback_days || ' days')::interval
    group by sm.product_id, date_trunc('day', sm.date)::date
  ),
  -- Fill missing days with 0 so stddev is realistic
  date_series as (
    select generate_series(
      (now() - (p_lookback_days || ' days')::interval)::date,
      now()::date,
      '1 day'
    )::date as d
  ),
  -- Stats per product
  stats as (
    select
      ds.product_id,
      coalesce(avg(ds.qty_sold), 0)    as avg_daily,
      coalesce(stddev(ds.qty_sold), 0) as std_daily
    from daily_sales ds
    group by ds.product_id
    having avg(ds.qty_sold) > 0.01  -- ignore dead stock
  ),
  -- Join with product config
  result as (
    select
      p.id                                          as product_id,
      p.name                                        as product_name,
      p.sku                                         as product_sku,
      coalesce(p.min_stock_level, 0)                as current_min,
      coalesce(p.max_stock_level, 0)                as current_max,
      round(s.avg_daily::numeric, 4)                as avg_daily_sales,
      round(s.std_daily::numeric, 4)                as std_dev_sales,
      p.lead_time_days,
      z_score_from_service_level(p.service_level_target) as z,
      -- Safety Stock = Z * sqrt(lead_time) * stddev
      greatest(
        ceil(z_score_from_service_level(p.service_level_target)
             * sqrt(p.lead_time_days::numeric)
             * s.std_daily),
        1
      )::integer                                    as safety_stock,
      -- Min (ROP) = avg_daily * lead_time + safety_stock
      ceil(s.avg_daily * p.lead_time_days
           + z_score_from_service_level(p.service_level_target)
           * sqrt(p.lead_time_days::numeric) * s.std_daily
      )::integer                                    as suggested_min,
      -- Max = min + review_period * avg_daily + safety_stock
      ceil(s.avg_daily * p.lead_time_days
           + z_score_from_service_level(p.service_level_target)
           * sqrt(p.lead_time_days::numeric) * s.std_daily
           + p.review_period_days * s.avg_daily
           + z_score_from_service_level(p.service_level_target)
           * sqrt(p.lead_time_days::numeric) * s.std_daily
      )::integer                                    as suggested_max
    from stats s
    join products p on p.id = s.product_id
    where p.tenant_id = p_tenant_id
      and p.is_replenishment_enabled = true
      and p.replenishment_override = false
      and p.purchase_treatment = 'inventory'
  )
  select * from result;
end;
$$;

-- 5. Generate suggestions (writes to staging table)
create or replace function generate_replenishment_suggestions(
  p_tenant_id     uuid,
  p_lookback_days integer default 90
)
returns integer language plpgsql security definer as $$
declare
  v_count integer := 0;
begin
  -- Clear previous pending suggestions for this tenant
  delete from replenishment_suggestions
  where tenant_id = p_tenant_id and status = 'pending';

  -- Insert fresh suggestions
  insert into replenishment_suggestions (
    tenant_id, product_id, product_name, product_sku,
    current_min, current_max,
    avg_daily_sales, std_dev_sales,
    lead_time_days, service_level_z, safety_stock,
    suggested_min, suggested_max,
    lookback_days
  )
  select
    p_tenant_id,
    product_id, product_name, product_sku,
    current_min, current_max,
    avg_daily_sales, std_dev_sales,
    lead_time_days, service_level_z, safety_stock,
    suggested_min, suggested_max,
    p_lookback_days
  from calculate_replenishment(p_tenant_id, p_lookback_days)
  -- Only suggest if values actually changed meaningfully (>10% diff)
  where abs(suggested_min - current_min) > greatest(current_min * 0.1, 1)
     or abs(suggested_max - current_max) > greatest(current_max * 0.1, 1);

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

-- 6. Approve a suggestion (applies to products table)
create or replace function approve_replenishment_suggestion(
  p_suggestion_id uuid,
  p_user_id       uuid
)
returns void language plpgsql security definer as $$
declare
  v_sug replenishment_suggestions%rowtype;
begin
  select * into v_sug from replenishment_suggestions where id = p_suggestion_id;

  if not found then
    raise exception 'Suggestion not found';
  end if;

  if v_sug.status != 'pending' then
    raise exception 'Suggestion already %', v_sug.status;
  end if;

  -- Apply to product
  update products set
    min_stock_level              = v_sug.suggested_min,
    max_stock_level              = v_sug.suggested_max,
    avg_daily_sales              = v_sug.avg_daily_sales,
    std_dev_sales                = v_sug.std_dev_sales,
    replenishment_last_updated   = now()
  where id = v_sug.product_id;

  -- Mark suggestion approved
  update replenishment_suggestions set
    status      = 'approved',
    reviewed_at = now(),
    reviewed_by = p_user_id
  where id = p_suggestion_id;
end;
$$;

-- 7. Bulk approve all pending for tenant
create or replace function approve_all_replenishment_suggestions(
  p_tenant_id uuid,
  p_user_id   uuid
)
returns integer language plpgsql security definer as $$
declare
  v_sug  replenishment_suggestions%rowtype;
  v_count integer := 0;
begin
  for v_sug in
    select * from replenishment_suggestions
    where tenant_id = p_tenant_id and status = 'pending'
  loop
    perform approve_replenishment_suggestion(v_sug.id, p_user_id);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;
