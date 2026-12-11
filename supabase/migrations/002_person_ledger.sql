-- Email accounts only. Google accounts store their ledger on-device / in Drive.
begin;

create table public.account_ledgers (
  user_id uuid primary key references auth.users on delete cascade,
  version uuid not null,
  book jsonb not null check (book @> '{"schema":1}'::jsonb)
);
alter table public.account_ledgers enable row level security;
create policy own_ledger on public.account_ledgers to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);
-- Supabase installations may grant table privileges by default. Writes must
-- take the same version lock as the legacy guard, including on those projects.
revoke all on table public.account_ledgers from public, anon, authenticated;
grant select on table public.account_ledgers to authenticated;

-- One consistent, unpaginated snapshot, including v1 accounts that have never
-- opened this version. Reading (including a copy to Google) performs no writes.
create function public.iou_read_ledger() returns jsonb
language sql stable security invoker set search_path = '' as $$
  select coalesce(
    (select jsonb_build_object('version', version, 'book', book)
     from public.account_ledgers where user_id = auth.uid()),
     (select jsonb_build_object('version', 'legacy:' || md5(auth.uid()::text || data::text), 'legacy', data)
     from (select jsonb_build_object(
       'people', coalesce((select jsonb_agg(to_jsonb(p) order by p.id) from public.people p where p.user_id = auth.uid()), '[]'),
       'debts', coalesce((select jsonb_agg(to_jsonb(d) order by d.id) from public.debts d where d.user_id = auth.uid()), '[]'),
       'payments', coalesce((select jsonb_agg(to_jsonb(p) order by p.id) from public.payments p join public.debts d on d.id = p.debt_id where d.user_id = auth.uid()), '[]')
     ) as data) legacy)
  );
$$;

create function public.iou_save_ledger(expected text, next_version uuid, next_book jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare owner_id uuid := auth.uid();
begin
  if owner_id is null then raise exception 'Sign in first'; end if;
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text, 0));
  if exists(select 1 from public.account_ledgers where user_id = owner_id and version = next_version and book = next_book) then
    return; -- Retry after a committed write whose response was lost.
  end if;
  if public.iou_read_ledger()->>'version' is distinct from expected then
    raise exception 'Ledger changed' using errcode = '40001';
  end if;
  insert into public.account_ledgers(user_id, version, book) values(owner_id, next_version, next_book)
  on conflict (user_id) do update set version = excluded.version, book = excluded.book;
end;
$$;

-- v1 can continue writing until this account's first new-format edit. After
-- that, reject old-client writes rather than silently fork the user's history.
create function public.iou_guard_legacy_write() returns trigger
language plpgsql security invoker set search_path = '' as $$
declare owner_id uuid := auth.uid();
begin
  if owner_id is not null then
    perform pg_advisory_xact_lock(hashtextextended(owner_id::text, 0));
    if exists(select 1 from public.account_ledgers where user_id = owner_id) then
      raise exception 'This ledger was upgraded. Please update IOU Tracker.';
    end if;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;
create trigger iou_guard_write before insert or update or delete on public.people for each row execute function public.iou_guard_legacy_write();
create trigger iou_guard_write before insert or update or delete on public.debts for each row execute function public.iou_guard_legacy_write();
create trigger iou_guard_write before insert or update or delete on public.payments for each row execute function public.iou_guard_legacy_write();
revoke all on function public.iou_read_ledger(), public.iou_save_ledger(text, uuid, jsonb) from public, anon;
grant execute on function public.iou_read_ledger(), public.iou_save_ledger(text, uuid, jsonb) to authenticated;
commit;
