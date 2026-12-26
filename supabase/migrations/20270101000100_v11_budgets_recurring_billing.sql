-- V1.1 schema: budgets, recurring rules, premium status, billing idempotency.
-- Additive dan kompatibel mundur dengan klien MVP.

create table public.budgets (
  user_id uuid not null default auth.uid()
    references public.profiles(id) on delete cascade,
  category_id uuid not null references public.categories(id) on delete cascade,
  month date not null,
  limit_amount bigint not null
    check (limit_amount > 0 and limit_amount < 100000000000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, category_id, month),
  constraint budgets_month_first_day check (extract(day from month) = 1)
);

create table public.recurring_rules (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references public.profiles(id) on delete cascade,
  category_id uuid references public.categories(id) on delete set null,
  wallet_id uuid references public.wallets(id) on delete set null,
  kind text not null check (kind in ('expense', 'income')),
  amount bigint not null
    check (amount > 0 and amount < 100000000000),
  note text check (char_length(note) <= 120),
  freq text not null check (freq in ('weekly', 'monthly')),
  start_date date not null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.transactions
  add column recurring_rule_id uuid
    references public.recurring_rules(id) on delete set null,
  add column recurring_due_date date,
  add constraint transactions_recurring_pair_check
    check (
      (recurring_rule_id is null) = (recurring_due_date is null)
    );

-- Sengaja tidak memfilter deleted_at: transaksi berulang yang dihapus pengguna
-- tetap menempati slot due date agar generator tidak membuatnya lagi.
create unique index transactions_recurring_unique
  on public.transactions (recurring_rule_id, recurring_due_date)
  where recurring_rule_id is not null;

alter table public.profiles add column premium_until timestamptz;

create table public.billing_events (
  id text primary key,
  user_id uuid references public.profiles(id) on delete set null,
  type text not null,
  payload jsonb not null,
  processed_at timestamptz not null default now()
);

alter table public.budgets enable row level security;
alter table public.recurring_rules enable row level security;
alter table public.billing_events enable row level security;

create policy "own budget"
  on public.budgets for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "own recurring"
  on public.recurring_rules for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- Hanya service role (webhook) yang boleh membaca/menulis billing_events.
revoke all on public.billing_events from anon, authenticated;

create trigger trg_budget_updated
before update on public.budgets
for each row execute function public.set_updated_at();

create trigger trg_recurring_updated
before update on public.recurring_rules
for each row execute function public.set_updated_at();

create or replace function public.validate_budget_refs()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (
    select 1 from categories
    where id = new.category_id
      and (user_id = new.user_id or user_id is null)
      and deleted_at is null
  ) then
    raise exception 'invalid_category';
  end if;

  return new;
end $$;

create trigger trg_validate_budget_refs
before insert or update on public.budgets
for each row execute function public.validate_budget_refs();

revoke execute on function public.validate_budget_refs()
  from public, anon, authenticated;

create or replace function public.validate_recurring_rule_refs()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.category_id is not null and not exists (
    select 1 from categories
    where id = new.category_id
      and (user_id = new.user_id or user_id is null)
      and kind = new.kind
      and deleted_at is null
  ) then
    raise exception 'invalid_category';
  end if;

  if new.wallet_id is not null and not exists (
    select 1 from wallets
    where id = new.wallet_id
      and user_id = new.user_id
      and deleted_at is null
  ) then
    raise exception 'invalid_wallet';
  end if;

  return new;
end $$;

create trigger trg_validate_recurring_rule_refs
before insert or update on public.recurring_rules
for each row execute function public.validate_recurring_rule_refs();

revoke execute on function public.validate_recurring_rule_refs()
  from public, anon, authenticated;

create or replace function public.validate_transaction_refs()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.wallet_id is not null and not exists (
    select 1 from wallets
    where id = new.wallet_id
      and user_id = new.user_id
      and deleted_at is null
  ) then
    raise exception 'invalid_wallet';
  end if;

  if new.category_id is not null and not exists (
    select 1 from categories
    where id = new.category_id
      and (user_id = new.user_id or user_id is null)
      and kind = new.kind
      and deleted_at is null
  ) then
    raise exception 'invalid_category';
  end if;

  if new.recurring_rule_id is not null and not exists (
    select 1 from recurring_rules
    where id = new.recurring_rule_id
      and user_id = new.user_id
  ) then
    raise exception 'invalid_recurring_rule';
  end if;

  return new;
end $$;

revoke execute on function public.validate_transaction_refs()
  from public, anon, authenticated;
