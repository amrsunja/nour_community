-- =============================================================================
-- Zakat calculator: live gold / silver prices cache
-- Why: the Zakat calculator used EsakoAPI (esakoapi.org), whose domain no
--      longer resolves, so every calculation fell back to "offline" and showed
--      "Below Nisab" for any amount. The Nisab now comes from our own edge
--      function `zakat-nisab`, which fetches the spot prices of gold and silver
--      and the USD exchange rates, caches them here, and serves the last known
--      prices when the providers are down.
--
-- One row (id = 1). RLS on with NO client policy: only the edge function
-- (service role) reads and writes it.
-- =============================================================================

create table if not exists public.zakat_metal_prices (
  id                   smallint primary key default 1 check (id = 1),
  gold_usd_per_gram    numeric not null check (gold_usd_per_gram > 0),
  silver_usd_per_gram  numeric not null check (silver_usd_per_gram > 0),
  usd_rates            jsonb not null default '{}'::jsonb,   -- {"EUR": 0.93, "MAD": 10.2, ...} (1 USD = x)
  source               text not null default '',
  fetched_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);

alter table public.zakat_metal_prices enable row level security;
revoke all on table public.zakat_metal_prices from anon, authenticated;

drop trigger if exists trg_zakat_metal_prices_updated_at on public.zakat_metal_prices;
create trigger trg_zakat_metal_prices_updated_at
  before update on public.zakat_metal_prices
  for each row execute function public.set_updated_at();
