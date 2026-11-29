-- Member Records Update: database setup.
-- Run in Supabase: SQL Editor > New query > paste all of this > Run.
-- Before running, put your own Google email on the last line (all lowercase).
-- Safe to run again: it keeps your data and only refreshes the rules.

-- ---------- tables ----------

create table if not exists public.members (
  id uuid primary key default gen_random_uuid(),
  surname text not null check (length(trim(surname)) between 1 and 100),
  first_name text not null default '' check (length(first_name) <= 100),
  barangay text not null check (length(trim(barangay)) between 1 and 100),
  constraint members_unique unique (surname, first_name, barangay)
);

create table if not exists public.app_users (
  email text primary key check (email = lower(trim(email)) and email like '%_@_%'),
  role text not null default 'member' check (role in ('member', 'clerk'))
);

-- Who is signed in, as a lowercase email. Taken from Supabase's own user record,
-- and only when that email has been confirmed, so an unconfirmed sign-up
-- using someone else's address gets no access.
create or replace function public.current_email() returns text
language sql stable security definer set search_path = '' as $$
  select lower(u.email) from auth.users u
  where u.id = auth.uid() and u.email_confirmed_at is not null;
$$;

create table if not exists public.notes (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members(id) on delete cascade,
  text text not null check (length(trim(text)) between 1 and 2000),
  by_name text not null check (length(trim(by_name)) between 1 and 100),
  by_email text not null default public.current_email(),
  created_at timestamptz not null default now(),
  done boolean not null default false
);
create index if not exists notes_member_id_idx on public.notes (member_id);

-- A clerk can send a request back ("needs more info") with a short reason the helper sees.
alter table public.notes add column if not exists needs_info boolean not null default false;
alter table public.notes add column if not exists clerk_note text not null default '';
alter table public.notes drop constraint if exists notes_status_ok;
alter table public.notes add constraint notes_status_ok
  check (not (done and needs_info) and length(clerk_note) <= 300);

-- Blocked emails cannot sign in or see anything, even if they are on app_users.
create table if not exists public.blocked_emails (
  email text primary key check (email = lower(trim(email)) and email like '%_@_%'),
  reason text not null default '' check (length(reason) <= 200),
  blocked_at timestamptz not null default now()
);

-- ---------- access checks ----------
-- security definer lets these read app_users without tripping its own rules.

create or replace function public.is_blocked() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.blocked_emails where email = public.current_email());
$$;

create or replace function public.is_allowed() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.app_users where email = public.current_email())
     and not public.is_blocked();
$$;

create or replace function public.is_clerk() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.app_users where email = public.current_email() and role = 'clerk')
     and not public.is_blocked();
$$;

-- What the page shows after sign in: 'clerk', 'member', 'blocked', or nothing (not on the list).
create or replace function public.my_access() returns text
language sql stable security definer set search_path = '' as $$
  select case when public.is_blocked() then 'blocked'
    else (select role from public.app_users where email = public.current_email()) end;
$$;

-- ---------- table permissions ----------
-- Visitors who are not signed in get nothing. Signed-in users get only the
-- columns they need; the row rules below decide which rows.

revoke all on public.members, public.app_users, public.notes, public.blocked_emails from anon, authenticated;

grant select, insert, update, delete on public.members to authenticated;
grant select, delete on public.notes to authenticated;
grant insert (member_id, text, by_name, by_email) on public.notes to authenticated;
grant update (text, done, needs_info, clerk_note) on public.notes to authenticated;
grant select, insert, update, delete on public.app_users to authenticated;
grant select, delete on public.blocked_emails to authenticated;
grant insert (email, reason) on public.blocked_emails to authenticated;

revoke all on function public.current_email(), public.is_blocked(), public.is_allowed(), public.is_clerk(), public.my_access() from public, anon;
grant execute on function public.current_email(), public.is_blocked(), public.is_allowed(), public.is_clerk(), public.my_access() to authenticated;

-- ---------- row rules ----------

alter table public.members enable row level security;
alter table public.app_users enable row level security;
alter table public.notes enable row level security;

drop policy if exists members_read on public.members;
drop policy if exists members_write on public.members;
drop policy if exists members_add on public.members;
drop policy if exists members_edit on public.members;
drop policy if exists members_del on public.members;
drop policy if exists notes_read on public.notes;
drop policy if exists notes_add on public.notes;
drop policy if exists notes_edit on public.notes;
drop policy if exists notes_del on public.notes;
drop policy if exists users_read on public.app_users;
drop policy if exists users_write on public.app_users;
drop policy if exists users_add on public.app_users;
drop policy if exists users_edit on public.app_users;
drop policy if exists users_del on public.app_users;

-- "(select ...)" makes Postgres run each check once per query, not once per row.

-- Members: everyone on the list reads, only clerks add, change or remove.
create policy members_read on public.members for select to authenticated using ((select public.is_allowed()));
create policy members_add  on public.members for insert to authenticated with check ((select public.is_clerk()));
create policy members_edit on public.members for update to authenticated using ((select public.is_clerk())) with check ((select public.is_clerk()));
create policy members_del  on public.members for delete to authenticated using ((select public.is_clerk()));

-- Notes: everyone on the list reads and adds (always under their own email),
-- only clerks edit or delete.
create policy notes_read on public.notes for select to authenticated using ((select public.is_allowed()));
create policy notes_add  on public.notes for insert to authenticated
  with check ((select public.is_allowed()) and by_email = (select public.current_email())
              and done = false and needs_info = false and clerk_note = '');
create policy notes_edit on public.notes for update to authenticated using ((select public.is_clerk())) with check ((select public.is_clerk()));
create policy notes_del  on public.notes for delete to authenticated using ((select public.is_clerk()));

-- Access list: a person sees their own row, clerks see and manage everyone.
-- A clerk cannot change or remove their own row, so nobody locks themselves out.
create policy users_read on public.app_users for select to authenticated
  using (email = (select public.current_email()) or (select public.is_clerk()));
create policy users_add  on public.app_users for insert to authenticated with check ((select public.is_clerk()));
create policy users_edit on public.app_users for update to authenticated
  using ((select public.is_clerk()) and email <> (select public.current_email()))
  with check ((select public.is_clerk()) and email <> (select public.current_email()));
create policy users_del  on public.app_users for delete to authenticated
  using ((select public.is_clerk()) and email <> (select public.current_email()));

-- Blocklist: only clerks see, add or remove. A clerk cannot block themselves.
alter table public.blocked_emails enable row level security;
drop policy if exists blocked_read on public.blocked_emails;
drop policy if exists blocked_add on public.blocked_emails;
drop policy if exists blocked_del on public.blocked_emails;
drop policy if exists blocked_auth_read on public.blocked_emails;
create policy blocked_read on public.blocked_emails for select to authenticated using ((select public.is_clerk()));
create policy blocked_add  on public.blocked_emails for insert to authenticated
  with check ((select public.is_clerk()) and email <> (select public.current_email()));
create policy blocked_del  on public.blocked_emails for delete to authenticated using ((select public.is_clerk()));

-- ---------- sign-in check (Supabase "Custom Access Token" hook) ----------
-- Supabase calls this every time it is about to hand out a sign-in token,
-- including the hourly refresh. A blocked email gets an error instead of a token.
-- Turn it on once in the dashboard: Authentication > Hooks (see README).
create or replace function public.custom_access_token_hook(event jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  if exists (select 1 from public.blocked_emails b where b.email = lower(event->'claims'->>'email')) then
    return jsonb_build_object('error', jsonb_build_object(
      'http_code', 403, 'message', 'This Google account is blocked. Ask the clerk if you think this is a mistake.'));
  end if;
  return event;
end;
$$;
grant usage on schema public to supabase_auth_admin;
grant execute on function public.custom_access_token_hook(jsonb) to supabase_auth_admin;
revoke execute on function public.custom_access_token_hook(jsonb) from authenticated, anon, public;
grant select on public.blocked_emails to supabase_auth_admin;
create policy blocked_auth_read on public.blocked_emails for select to supabase_auth_admin using (true);

-- ---------- first clerk (you) ----------
insert into public.app_users (email, role) values ('your_email@gmail.com', 'clerk')
on conflict (email) do update set role = 'clerk';
