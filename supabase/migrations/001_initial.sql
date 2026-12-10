-- ============================================================
-- IOU Tracker — Supabase Schema
-- Run this in your Supabase SQL Editor (Dashboard → SQL Editor)
-- ============================================================

-- Enable UUID generation
create extension if not exists "uuid-ossp";

-- ── People ───────────────────────────────────────────────────
create table public.people (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  phone text,
  avatar_color_index int not null default 0,
  created_at timestamptz not null default now()
);

alter table public.people enable row level security;

create policy "Users can view own people"
  on public.people for select
  using (auth.uid() = user_id);

create policy "Users can insert own people"
  on public.people for insert
  with check (auth.uid() = user_id);

create policy "Users can update own people"
  on public.people for update
  using (auth.uid() = user_id);

create policy "Users can delete own people"
  on public.people for delete
  using (auth.uid() = user_id);

-- ── Debts ────────────────────────────────────────────────────
create table public.debts (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  person_id uuid not null references public.people(id) on delete cascade,
  amount numeric(12,2) not null check (amount > 0),
  amount_paid numeric(12,2) not null default 0 check (amount_paid >= 0),
  description text,
  type text not null check (type in ('lent', 'borrowed')),
  status text not null default 'pending' check (status in ('pending', 'partially_paid', 'paid')),
  created_at timestamptz not null default now(),
  due_date timestamptz,
  split_group_id uuid
);

alter table public.debts enable row level security;

create policy "Users can view own debts"
  on public.debts for select
  using (auth.uid() = user_id);

create policy "Users can insert own debts"
  on public.debts for insert
  with check (auth.uid() = user_id);

create policy "Users can update own debts"
  on public.debts for update
  using (auth.uid() = user_id);

create policy "Users can delete own debts"
  on public.debts for delete
  using (auth.uid() = user_id);

-- ── Payments ─────────────────────────────────────────────────
create table public.payments (
  id uuid primary key default uuid_generate_v4(),
  debt_id uuid not null references public.debts(id) on delete cascade,
  amount numeric(12,2) not null check (amount > 0),
  note text,
  created_at timestamptz not null default now()
);

alter table public.payments enable row level security;

create policy "Users can view payments on own debts"
  on public.payments for select
  using (
    exists (
      select 1 from public.debts
      where debts.id = payments.debt_id
        and debts.user_id = auth.uid()
    )
  );

create policy "Users can insert payments on own debts"
  on public.payments for insert
  with check (
    exists (
      select 1 from public.debts
      where debts.id = payments.debt_id
        and debts.user_id = auth.uid()
    )
  );

create policy "Users can delete payments on own debts"
  on public.payments for delete
  using (
    exists (
      select 1 from public.debts
      where debts.id = payments.debt_id
        and debts.user_id = auth.uid()
    )
  );

-- ── Indexes ──────────────────────────────────────────────────
create index idx_people_user on public.people(user_id);
create index idx_debts_user on public.debts(user_id);
create index idx_debts_person on public.debts(person_id);
create index idx_debts_status on public.debts(status);
create index idx_payments_debt on public.payments(debt_id);

-- ── Realtime ─────────────────────────────────────────────────
alter publication supabase_realtime add table public.people;
alter publication supabase_realtime add table public.debts;
alter publication supabase_realtime add table public.payments;
