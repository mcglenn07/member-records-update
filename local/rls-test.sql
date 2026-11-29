-- Row level security tests. Local database only (it adds fake sign-in users).
-- Run after schema.sql and seed.sql. Every line printed should start with PASS.
\set QUIET on
\pset tuples_only on
\pset format unaligned

-- Fake signed-in users (what Google sign-in would create).
insert into auth.users (id, instance_id, aud, role, email, email_confirmed_at, raw_app_meta_data, created_at, updated_at) values
  ('11111111-1111-1111-1111-111111111111', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'clerk@example.test',    now(), '{"provider":"google"}', now(), now()),
  ('22222222-2222-2222-2222-222222222222', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'member@example.test',   now(), '{"provider":"google"}', now(), now()),
  ('33333333-3333-3333-3333-333333333333', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'outsider@example.test', now(), '{"provider":"google"}', now(), now()),
  ('44444444-4444-4444-4444-444444444444', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pending@example.test',  null,  '{"provider":"email"}',  now(), now())
on conflict (id) do nothing;
insert into public.app_users values ('pending@example.test', 'clerk'), ('other@example.test', 'member') on conflict do nothing;

create or replace function pg_temp.ok(cond boolean, label text) returns text language sql as
$$ select case when cond then 'PASS  ' else 'FAIL  ' end || label $$;

-- Runs a statement and reports whether it raised an error.
create or replace function pg_temp.fails(stmt text) returns boolean language plpgsql as
$$ begin execute stmt; return false; exception when others then return true; end $$;

-- Runs a statement and returns how many rows it changed.
create or replace function pg_temp.affected(stmt text) returns int language plpgsql as
$$ declare n int; begin execute stmt; get diagnostics n = row_count; return n; exception when others then return -1; end $$;

grant execute on all functions in schema pg_temp to anon, authenticated;

-- ---------- not signed in ----------
begin;
set local role anon;
select pg_temp.ok(pg_temp.fails('select 1 from public.members'), 'anon: cannot read members');
select pg_temp.ok(pg_temp.fails('select 1 from public.notes'), 'anon: cannot read notes');
select pg_temp.ok(pg_temp.fails('select 1 from public.app_users'), 'anon: cannot read app_users');
rollback;

-- ---------- signed in but not on the list ----------
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"33333333-3333-3333-3333-333333333333","email":"outsider@example.test","role":"authenticated"}';
select pg_temp.ok((select count(*) from public.members) = 0, 'outsider: zero members');
select pg_temp.ok((select count(*) from public.notes) = 0, 'outsider: zero notes');
select pg_temp.ok((select count(*) from public.app_users) = 0, 'outsider: zero app_users');
select pg_temp.ok(pg_temp.fails($q$insert into public.notes (member_id, text, by_name) select id, 'x', 'x' from public.members limit 1$q$)
  or (select count(*) from public.notes) = 0, 'outsider: cannot add a note');
select pg_temp.ok(pg_temp.fails($q$insert into public.notes (member_id, text, by_name) values ('00000000-0000-0000-0000-000000000000', 'x', 'x')$q$), 'outsider: insert note refused');
select pg_temp.ok(pg_temp.fails($q$insert into public.app_users values ('outsider@example.test','clerk')$q$), 'outsider: cannot add self to list');
rollback;

-- ---------- on the list but email never confirmed ----------
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"44444444-4444-4444-4444-444444444444","email":"pending@example.test","role":"authenticated"}';
select pg_temp.ok((select count(*) from public.members) = 0, 'unconfirmed email: zero members even though listed as clerk');
rollback;

-- ---------- plain member ----------
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"22222222-2222-2222-2222-222222222222","email":"member@example.test","role":"authenticated"}';
select pg_temp.ok((select count(*) from public.members) = 40, 'member: reads all 40 members');
select pg_temp.ok((select count(*) from public.notes) = 6, 'member: reads all 6 notes');
select pg_temp.ok((select count(*) from public.app_users) = 1, 'member: sees only own access row');
select pg_temp.ok(pg_temp.affected($q$insert into public.notes (member_id, text, by_name) select id, 'New address', 'Tester' from public.members where surname = 'Ng'$q$) = 1, 'member: can add a note');
select pg_temp.ok((select by_email from public.notes where text = 'New address') = 'member@example.test', 'member: note saved under own email');
select pg_temp.ok(pg_temp.fails($q$insert into public.notes (member_id, text, by_name, by_email) select id, 'x', 'x', 'clerk@example.test' from public.members limit 1$q$), 'member: cannot add a note under another email');
select pg_temp.ok(pg_temp.fails($q$insert into public.notes (member_id, text, by_name, done) select id, 'x', 'x', true from public.members limit 1$q$), 'member: cannot add a note already marked done');
select pg_temp.ok(pg_temp.fails($q$insert into public.notes (member_id, text, by_name, created_at) select id, 'x', 'x', '2000-01-01' from public.members limit 1$q$), 'member: cannot back-date a note');
select pg_temp.ok(pg_temp.affected($q$update public.notes set done = true$q$) = 0, 'member: cannot update notes');
select pg_temp.ok(pg_temp.affected($q$delete from public.notes$q$) = 0, 'member: cannot delete notes');
select pg_temp.ok(pg_temp.fails($q$insert into public.members (surname, first_name, barangay) values ('Hacker', 'X', 'Poblacion')$q$), 'member: cannot import members');
select pg_temp.ok(pg_temp.fails($q$insert into public.members (surname, first_name, barangay) values ('Peña', 'Rosalinda', 'Poblacion') on conflict do nothing$q$), 'member: cannot import even when rows already exist');
select pg_temp.ok(pg_temp.affected($q$update public.members set surname = 'X'$q$) = 0, 'member: cannot edit members');
select pg_temp.ok(pg_temp.affected($q$delete from public.members$q$) = 0, 'member: cannot delete members');
select pg_temp.ok(pg_temp.fails($q$insert into public.app_users values ('friend@example.test','member')$q$), 'member: cannot add to access list');
select pg_temp.ok(pg_temp.affected($q$update public.app_users set role = 'clerk'$q$) = 0, 'member: cannot promote self');
select pg_temp.ok(pg_temp.affected($q$delete from public.app_users$q$) = 0, 'member: cannot remove anyone');
rollback;

-- ---------- forged email claim (member pretending to be clerk) ----------
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"22222222-2222-2222-2222-222222222222","email":"clerk@example.test","role":"authenticated"}';
select pg_temp.ok(pg_temp.affected($q$update public.notes set done = true$q$) = 0, 'forged email claim: still only member rights');
rollback;

-- ---------- clerk ----------
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"11111111-1111-1111-1111-111111111111","email":"clerk@example.test","role":"authenticated"}';
select pg_temp.ok((select count(*) from public.app_users) >= 4, 'clerk: sees whole access list');
select pg_temp.ok(pg_temp.affected($q$update public.notes set done = true where not done and not needs_info$q$) = 4, 'clerk: can mark notes done');
select pg_temp.ok(pg_temp.fails($q$update public.notes set by_email = 'someone@example.test'$q$), 'clerk: cannot change who sent a note');
select pg_temp.ok(pg_temp.affected($q$delete from public.notes where by_name = 'Test Sender'$q$) = 1, 'clerk: can delete a note');
select pg_temp.ok(pg_temp.affected($q$insert into public.members (surname, first_name, barangay) values ('Bago', 'Tao', 'Poblacion'), ('Peña', 'Rosalinda', 'Poblacion') on conflict (surname, first_name, barangay) do nothing$q$) = 1, 'clerk: re-import adds only the new row');
select pg_temp.ok((select count(*) from public.notes n join public.members m on m.id = n.member_id where m.surname = 'Peña') = 1, 'clerk: re-import kept the existing note');
select pg_temp.ok(pg_temp.affected($q$insert into public.app_users values ('new@example.test','member')$q$) = 1, 'clerk: can add an email');
select pg_temp.ok(pg_temp.affected($q$delete from public.app_users where email = 'other@example.test'$q$) = 1, 'clerk: can remove someone else');
select pg_temp.ok(pg_temp.affected($q$delete from public.app_users where email = 'clerk@example.test'$q$) = 0, 'clerk: cannot remove own row');
select pg_temp.ok(pg_temp.affected($q$update public.app_users set role = 'member' where email = 'clerk@example.test'$q$) = 0, 'clerk: cannot demote self');
rollback;

-- ---------- needs more info ----------
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}';
select pg_temp.ok(pg_temp.fails($q$insert into public.notes (member_id, text, by_name, needs_info) select id, 'x', 'x', true from public.members limit 1$q$), 'needs info: member cannot add a note already sent back');
select pg_temp.ok(pg_temp.fails($q$insert into public.notes (member_id, text, by_name, clerk_note) select id, 'x', 'x', 'ok' from public.members limit 1$q$), 'needs info: member cannot write a clerk note');
select pg_temp.ok(pg_temp.affected($q$update public.notes set needs_info = true, clerk_note = 'x'$q$) = 0, 'needs info: member cannot send requests back');
set local request.jwt.claims = '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';
select pg_temp.ok(pg_temp.affected($q$update public.notes set needs_info = true, clerk_note = 'Which purok?' where text like 'New address: Purok 3%'$q$) = 1, 'needs info: clerk can send a request back with a reason');
select pg_temp.ok(pg_temp.fails($q$update public.notes set done = true, needs_info = true where text like 'New address: Purok 3%'$q$), 'needs info: a request cannot be done and sent back at once');
select pg_temp.ok(pg_temp.fails($q$update public.notes set clerk_note = repeat('x', 301) where text like 'New address: Purok 3%'$q$), 'needs info: reason is limited to 300 characters');
set local request.jwt.claims = '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}';
select pg_temp.ok((select clerk_note from public.notes where text like 'New address: Purok 3%') = 'Which purok?', 'needs info: helper can read the clerk reason');
rollback;

-- ---------- blocklist ----------
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}';
select pg_temp.ok(public.my_access() = 'member', 'blocklist: member sees own access as member');
select pg_temp.ok(pg_temp.fails($q$insert into public.blocked_emails (email) values ('outsider@example.test')$q$), 'blocklist: member cannot block anyone');
select pg_temp.ok((select count(*) from public.blocked_emails) = 0, 'blocklist: member cannot read the blocklist');
set local request.jwt.claims = '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';
select pg_temp.ok(public.my_access() = 'clerk', 'blocklist: clerk sees own access as clerk');
select pg_temp.ok(pg_temp.fails($q$insert into public.blocked_emails (email) values ('clerk@example.test')$q$), 'blocklist: clerk cannot block self');
select pg_temp.ok(pg_temp.affected($q$insert into public.blocked_emails (email, reason) values ('member@example.test', 'Left the office')$q$) = 1, 'blocklist: clerk can block an email');
select pg_temp.ok(pg_temp.fails($q$insert into public.blocked_emails (email, blocked_at) values ('x@example.test', '2000-01-01')$q$), 'blocklist: clerk cannot back-date a block');
set local request.jwt.claims = '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}';
select pg_temp.ok(public.my_access() = 'blocked', 'blocklist: blocked member sees access as blocked');
select pg_temp.ok((select count(*) from public.members) = 0, 'blocklist: blocked member gets zero members');
select pg_temp.ok((select count(*) from public.notes) = 0, 'blocklist: blocked member gets zero notes');
select pg_temp.ok(pg_temp.fails($q$insert into public.notes (member_id, text, by_name) select id, 'x', 'x' from public.members limit 1$q$)
  or (select count(*) from public.notes) = 0, 'blocklist: blocked member cannot add notes');
set local request.jwt.claims = '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
select pg_temp.ok(public.my_access() is null, 'blocklist: outsider access is empty (not on the list)');
reset role;
set local role supabase_auth_admin;
select pg_temp.ok(public.custom_access_token_hook('{"user_id":"x","claims":{"email":"Member@Example.test"}}') -> 'error' ->> 'http_code' = '403', 'sign-in hook: refuses a blocked email (any capitals)');
select pg_temp.ok(public.custom_access_token_hook('{"user_id":"x","claims":{"email":"clerk@example.test"}}') ? 'claims', 'sign-in hook: lets others through unchanged');
reset role;
set local role authenticated;
set local request.jwt.claims = '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';
select pg_temp.ok(pg_temp.affected($q$delete from public.blocked_emails where email = 'member@example.test'$q$) = 1, 'blocklist: clerk can unblock');
set local request.jwt.claims = '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}';
select pg_temp.ok((select count(*) from public.members) > 0, 'blocklist: unblocked member sees members again');
rollback;
select pg_temp.ok(pg_temp.fails($q$set role authenticated; select public.custom_access_token_hook('{}')$q$), 'sign-in hook: signed-in users cannot call it');
reset role;

delete from public.app_users where email in ('pending@example.test', 'other@example.test');
