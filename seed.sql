-- Fake test data for a LOCAL or throwaway Supabase project. Do not run on the real one.
-- Run after schema.sql. Safe to run again.

insert into public.app_users (email, role) values
  ('clerk@example.test', 'clerk'),
  ('member@example.test', 'member')
on conflict (email) do update set role = excluded.role;
-- outsider@example.test is left off the list on purpose.

insert into public.members (surname, first_name, barangay) values
  ('Peña', 'Rosalinda', 'Poblacion'),
  ('Muñoz', 'Eduardo', 'Poblacion'),
  ('Santos', 'Juan', 'Poblacion'),
  ('Santos', 'Maria Clara', 'Poblacion'),
  ('Dela Cruz', 'Jose', 'Poblacion'),
  ('Reyes', 'Ana', 'Poblacion'),
  ('Bautista', 'Ramon', 'Poblacion'),
  ('Navarro', 'Liza', 'Poblacion'),
  ('De la Cruz', 'Teresita', 'San Nicolas'),
  ('Nuñez', 'Carlo', 'San Nicolas'),
  ('Nunez', 'Patricia', 'San Nicolas'),
  ('Garcia', 'Miguel', 'San Nicolas'),
  ('Mendoza', 'Grace', 'San Nicolas'),
  ('Aquino', 'Benigno', 'San Nicolas'),
  ('Villanueva', 'Rhea', 'San Nicolas'),
  ('Ordoñez', 'Felipe', 'San Nicolas'),
  ('Ibañez', 'Cristina', 'Santa Rita'),
  ('Añonuevo', 'Mark', 'Santa Rita'),
  ('Castillo', 'Jenny', 'Santa Rita'),
  ('Ramos', 'Danilo', 'Santa Rita'),
  ('Delos Santos', 'Arnel', 'Santa Rita'),
  ('Tolentino', 'Marites', 'Santa Rita'),
  ('Ocampo', 'Rey', 'Santa Rita'),
  ('Lim', 'Joyce', 'Santa Rita'),
  ('Peñaflor', 'Nestor', 'Bagong Silang'),
  ('Ñañez', 'Lourdes', 'Bagong Silang'),
  ('Flores', 'Jun', 'Bagong Silang'),
  ('Gonzales', 'Aileen', 'Bagong Silang'),
  ('Torres', 'Rodel', 'Bagong Silang'),
  ('Domingo', 'Cecilia', 'Bagong Silang'),
  ('Pascual', 'Ernesto', 'Bagong Silang'),
  ('Ng', 'Wilson', 'Bagong Silang'),
  ('Dizon', 'Maricel', 'Malabago'),
  ('Salazar', 'Ronaldo', 'Malabago'),
  ('Cruz', 'Imelda', 'Malabago'),
  ('Del Rosario', 'Noel', 'Malabago'),
  ('Manalo', 'Kristine', 'Malabago'),
  ('Rivera', 'Jomar', 'Malabago'),
  ('Ventura', 'Edna', 'Malabago'),
  ('Ilagan', 'Paolo', 'Malabago')
on conflict (surname, first_name, barangay) do nothing;

-- A few sample requests, only added once.
insert into public.notes (member_id, text, by_name, by_email, done, created_at)
select m.id, v.text, v.by_name, v.by_email, v.done, now() - v.age
from (values
  ('Peña', 'Rosalinda', 'Poblacion', 'New address: Purok 3, near the chapel', 'Liza Navarro', 'member@example.test', false, interval '2 days'),
  ('Santos', 'Juan', 'Poblacion', 'Surname is misspelled in the old list as "Santo"', 'Liza Navarro', 'member@example.test', false, interval '1 day'),
  ('Santos', 'Juan', 'Poblacion', 'New contact number 0917 000 0000', 'Ramon Bautista', 'member@example.test', true, interval '10 days'),
  ('Nuñez', 'Carlo', 'San Nicolas', 'Moved to Barangay Santa Rita', 'Grace Mendoza', 'clerk@example.test', false, interval '3 hours'),
  ('De la Cruz', 'Teresita', 'San Nicolas', '=HYPERLINK("http://example.test","click") should not run in Excel', 'Test Sender', 'member@example.test', false, interval '1 hour')
) as v(surname, first_name, barangay, text, by_name, by_email, done, age)
join public.members m using (surname, first_name, barangay)
where not exists (select 1 from public.notes n where n.member_id = m.id and n.text = v.text);

-- One request a clerk sent back because it was incomplete.
insert into public.notes (member_id, text, by_name, by_email, needs_info, clerk_note, created_at)
select m.id, 'Change address', 'Liza Navarro', 'member@example.test', true, 'Which purok and street is the new address?', now() - interval '5 hours'
from public.members m
where m.surname = 'Garcia' and m.first_name = 'Miguel'
  and not exists (select 1 from public.notes n where n.member_id = m.id and n.text = 'Change address');
