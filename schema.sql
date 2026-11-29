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

-- ---------- access checks ----------
-- security definer lets these read app_users without tripping its own rules.

create or replace function public.is_allowed() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.app_users where email = public.current_email());
$$;

create or replace function public.is_clerk() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.app_users where email = public.current_email() and role = 'clerk');
$$;

-- ---------- table permissions ----------
-- Visitors who are not signed in get nothing. Signed-in users get only the
-- columns they need; the row rules below decide which rows.

revoke all on public.members, public.app_users, public.notes from anon, authenticated;

grant select, insert, update, delete on public.members to authenticated;
grant select, delete on public.notes to authenticated;
grant insert (member_id, text, by_name, by_email) on public.notes to authenticated;
grant update (text, done) on public.notes to authenticated;
grant select, insert, update, delete on public.app_users to authenticated;

revoke all on function public.current_email(), public.is_allowed(), public.is_clerk() from public, anon;
grant execute on function public.current_email(), public.is_allowed(), public.is_clerk() to authenticated;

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
  with check ((select public.is_allowed()) and by_email = (select public.current_email()) and done = false);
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

-- ---------- first clerk (you) ----------
insert into public.app_users (email, role) values ('your_email@gmail.com', 'clerk')
on conflict (email) do update set role = 'clerk';
