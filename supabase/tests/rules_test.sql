-- Uruchomienie: supabase test db   (albo tools/test_db.sh z samym Postgresem)
begin;
create extension if not exists pgtap;
select no_plan();

insert into auth.users (id) select ('00000000-0000-0000-0000-00000000000' || i)::uuid from generate_series(1, 6) i;

create schema help;
create function help.login(i int) returns void language plpgsql as $$
begin
  if i = 0 then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('request.jwt.claim.sub', '', true);
    set local role anon;
  else
    perform set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-00000000000' || i, 'role', 'authenticated')::text, true);
    perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000' || i, true);
    set local role authenticated;
  end if;
end $$;
create function help.u(i int) returns uuid language sql as $$ select ('00000000-0000-0000-0000-00000000000' || i)::uuid $$;
create function help.doc(marks jsonb, name text default 'Tokio', nt numeric default 1000, route jsonb default null, rt numeric default 0)
returns jsonb language sql as $$
  select jsonb_build_object('name', name, 'nt', nt, 'city', 'tokyo', 'created', 1, 'subs', '["ramen"]'::jsonb, 'marks', marks, 'route', route, 'rt', rt)
$$;
grant usage on schema help to anon, authenticated;
grant execute on all functions in schema help to anon, authenticated;

-- Brak bezpośredniego dostępu
select help.login(0);
select throws_ok('select * from public.reviews', '42501', null, 'anon nie czyta tabel');
select throws_ok('select public.me()', '42501', null, 'anon nie ma konta');
select lives_ok($$ select * from public.city_stats('tokyo') $$, 'anon widzi średnie');
select help.login(1);
select throws_ok('select * from public.profiles', '42501', null, 'zalogowany nie czyta tabel');
select throws_ok('insert into public.reviews (user_id, place_id, city, stars) values (auth.uid(), ''n1'', ''tokyo'', 5)', '42501', null, 'zalogowany nie pisze do tabel');
select throws_ok('select private.writer()', '42501', null, 'funkcje pomocnicze są ukryte');

-- Konto
select is(public.me(), null, 'nowy użytkownik nie ma profilu');
select throws_ok($$ select public.save_review('n1', 'tokyo', 5, '', '{}') $$, 'P0001', 'no_profile', 'bez profilu nie ma ocen');
select throws_ok($$ select public.save_profile('Ania') $$, 'P0001', 'terms_required', 'zasady trzeba przyjąć');
select is(public.save_profile('  Ania ', true) ->> 'nick', 'Ania', 'profil powstaje');
select throws_ok($$ select public.save_profile('ab') $$, 'P0001', 'nick_invalid', 'za krótki pseudonim');
select help.login(2);
select throws_ok($$ select public.save_profile('ANIA', true) $$, 'P0001', 'nick_taken', 'pseudonim jest zajęty');
select lives_ok($$ select public.save_profile('Bartek', true) $$);
select help.login(3); select lives_ok($$ select public.save_profile('Celina', true) $$);
select help.login(4); select lives_ok($$ select public.save_profile('Darek', true) $$);

-- Oceny
select help.login(1);
select lives_ok($$ select public.save_review('n1', 'tokyo', 5, ' Super ', array['must']) $$);
select lives_ok($$ select public.save_review('n1', 'tokyo', 4, 'Super', array['must', 'queue']) $$, 'ocenę można zmienić');
select throws_ok($$ select public.save_review('n1', 'tokyo', 6, '', '{}') $$, 'P0001', 'review_invalid');
select throws_ok($$ select public.save_review('drop', 'tokyo', 5, '', '{}') $$, 'P0001', 'review_invalid');
select throws_ok($$ select public.save_review('n1', 'tokyo', 5, '', array['zle']) $$, 'P0001', 'review_invalid');
select throws_ok($$ select public.save_review('n1', 'tokyo', 5, repeat('a', 601), '{}') $$, 'P0001', 'review_invalid');
select help.login(2);
select lives_ok($$ select public.save_review('n1', 'tokyo', 1, 'Brzydkie słowa', '{}') $$);
select results_eq($$ select n, avg from public.city_stats('tokyo') where place_id = 'n1' $$, $$ values (2::bigint, 2.50) $$, 'średnia');
select help.login(0);
select is(jsonb_array_length(public.place_reviews('n1')), 2, 'opinie widać bez konta');
select is(public.place_reviews('n1') -> 0 ->> 'mine', 'false');
select help.login(1);
select is(public.place_reviews('n1') -> 0 ->> 'nick', 'Ania', 'własna opinia jest pierwsza');
select is(public.place_reviews('n1') -> 0 ->> 'stars', '4');

-- Blokowanie
select lives_ok($$ select public.block_user(help.u(2)) $$);
select is(jsonb_array_length(public.place_reviews('n1')), 1, 'zablokowany znika z opinii');
select is(public.my_blocks() -> 0 ->> 'nick', 'Bartek');
select lives_ok($$ select public.block_user(help.u(2), false) $$);
select is(jsonb_array_length(public.place_reviews('n1')), 2, 'odblokowany wraca');

-- Zgłoszenia
select throws_ok($$ select public.report_review(help.u(1), 'n1', 'spam') $$, 'P0001', 'own_review');
select lives_ok($$ select public.report_review(help.u(2), 'n1', 'offensive') $$);
select lives_ok($$ select public.report_review(help.u(2), 'n1', 'offensive') $$, 'powtórka nic nie zmienia');
select help.login(3); select lives_ok($$ select public.report_review(help.u(2), 'n1', 'spam') $$);
select is(jsonb_array_length(public.place_reviews('n1')), 2, 'dwa zgłoszenia nie wystarczą');
select help.login(4); select lives_ok($$ select public.report_review(help.u(2), 'n1', 'spam') $$);
select is(jsonb_array_length(public.place_reviews('n1')), 1, 'trzecie ukrywa opinię');
select results_eq($$ select n from public.city_stats('tokyo') where place_id = 'n1' $$, $$ values (1::bigint) $$, 'ukryta nie liczy się do średniej');
select help.login(2);
select is(public.place_reviews('n1') -> 0 ->> 'hidden', 'true', 'autor widzi, że jest ukryta');
select public.delete_review('n1');
select public.save_review('n1', 'tokyo', 5, 'Nowa', '{}');
select is(public.place_reviews('n1') -> 0 ->> 'hidden', 'true', 'nie da się obejść ukrycia');

-- Ban
reset role; update public.profiles set banned = true where nick = 'Darek';
select help.login(4);
select throws_ok($$ select public.save_review('n2', 'tokyo', 5, '', '{}') $$, 'P0001', 'banned');
select throws_ok($$ select public.save_profile('Nowy') $$, 'P0001', 'banned');

-- Podróże
\set trip '\'aaaaaaaa-0000-4000-8000-000000000001\''
select help.login(1);
select is(public.sync_trip(:trip, help.doc('{"n1": [1, 100], "n2": [1, 100]}')) -> 'members', '["Ania"]', 'podróż powstaje');
select help.login(2);
select throws_ok($$ select public.sync_trip('aaaaaaaa-0000-4000-8000-000000000001', help.doc('{}')) $$, 'P0001', 'not_member', 'obcy nie widzi podróży');
select throws_ok($$ select public.share_trip('aaaaaaaa-0000-4000-8000-000000000001') $$, 'P0001', 'not_member');
select throws_ok($$ select public.join_trip('') $$, 'P0001', 'bad_code');
select throws_ok($$ select public.join_trip(null) $$, 'P0001', 'bad_code');
select is(public.my_trips(), '[]', 'cudzych podróży nie ma na liście');
select help.login(1);
select matches(public.share_trip(:trip) ->> 'code', '^[A-HJKMNP-Z2-9]{8}$', 'kod zaproszenia');
select is(public.share_trip(:trip) ->> 'code', public.share_trip(:trip) ->> 'code', 'kod się nie zmienia');
select set_config('test.code', lower(left(public.share_trip(:trip) ->> 'code', 4)) || '-' || right(public.share_trip(:trip) ->> 'code', 4), true);
select help.login(2);
select is(public.join_trip(current_setting('test.code')) -> 'members', '["Ania", "Bartek"]', 'dołączenie kodem z myślnikiem i małymi literami');
select is(
  public.sync_trip(:trip, help.doc('{"n1": [2, 200], "n3": [1, 50]}', 'Stara nazwa', 10)) -> 'doc' -> 'marks',
  '{"n1": [2, 200], "n2": [1, 100], "n3": [1, 50]}', 'zmiany się łączą');
select help.login(1);
select is(
  (public.sync_trip(:trip, help.doc('{"n1": [1, 100], "n2": [0, 300]}', 'Nowa', 2000, '{"stops": ["n1"]}', 5)) -> 'doc') - array['created', 'city', 'subs'],
  '{"name": "Nowa", "nt": 2000, "marks": {"n1": [2, 200], "n2": [0, 300], "n3": [1, 50]}, "route": {"stops": ["n1"]}, "rt": 5}',
  'nowsze wygrywa, starsze nie cofa zmian');
select ok((public.sync_trip(:trip, help.doc('{"n9": [1, 99999999999999]}')) -> 'doc' -> 'marks' -> 'n9' ->> 1)::numeric < extract(epoch from now()) * 1000 + 120000, 'zegar z przyszłości jest przycinany');
select throws_ok($$ select public.sync_trip('aaaaaaaa-0000-4000-8000-000000000002', '{"marks": []}') $$, 'P0001', 'trip_invalid');
select throws_ok($$ select public.sync_trip('aaaaaaaa-0000-4000-8000-000000000002', help.doc('{"zly klucz": [1, 1]}')) $$, 'P0001', 'trip_invalid');
select throws_ok($$ select public.sync_trip('aaaaaaaa-0000-4000-8000-000000000002', help.doc('{"n1": [7, 1]}')) $$, 'P0001', 'trip_invalid');
select throws_ok($$ select public.sync_trip('aaaaaaaa-0000-4000-8000-000000000002', help.doc('{"n1": []}')) $$, 'P0001', 'trip_invalid');
select throws_ok($$ select public.sync_trip('aaaaaaaa-0000-4000-8000-000000000002', null) $$, 'P0001', 'trip_invalid');

-- Wyjście i usunięcie konta
select help.login(1); select public.leave_trip(:trip);
select throws_ok($$ select public.sync_trip('aaaaaaaa-0000-4000-8000-000000000001', help.doc('{}')) $$, 'P0001', 'not_member', 'drugi telefon nie odtworzy usuniętej podróży');
select help.login(2);
select is(public.my_trips() -> 0 -> 'members', '["Bartek"]', 'druga osoba nadal ma podróż');
select lives_ok('select public.delete_account()');
reset role;
select is((select count(*) from public.profiles where nick = 'Bartek'), 0::bigint, 'profil usunięty');
select is((select count(*) from auth.users where id = help.u(2)), 0::bigint, 'konto usunięte');
select is((select count(*) from public.reviews where user_id = help.u(2)), 0::bigint, 'oceny usunięte');
select is((select count(*) from public.trips), 0::bigint, 'osierocona podróż usunięta');

-- Zdjęcia
create function help.pic(i int, n int, small boolean default false) returns text language sql as $$
  select help.u(i) || '/00000000-0000-0000-0000-00000000000' || n || case when small then '_s' else '' end || '.jpg'
$$;
create function help.send(name text) returns void language sql as $$
  insert into storage.objects (bucket_id, name) values ('review-photos', name)
$$;
grant execute on all functions in schema help to anon, authenticated;
reset role;
insert into auth.users (id) values ('00000000-0000-0000-0000-000000000007'), ('00000000-0000-0000-0000-000000000008'), ('00000000-0000-0000-0000-000000000009');
select help.login(7);
select throws_ok($$ select help.send(help.pic(7, 1)) $$, '42501', null, 'bez profilu nie ma zdjęć');
select lives_ok($$ select public.save_profile('Fotograf', true) $$);
select lives_ok($$ select help.send(help.pic(7, n)) from generate_series(1, 4) n $$, 'własny folder');
select lives_ok($$ select help.send(help.pic(7, 1, true)) $$, 'miniatura');
select throws_ok($$ select help.send(help.pic(8, 1)) $$, '42501', null, 'cudzy folder');
select throws_ok($$ select help.send(help.u(7) || '/wirus.exe') $$, '42501', null, 'zła nazwa');
select throws_ok($$ select help.send(help.u(7) || '/../' || help.pic(8, 1)) $$, '42501', null, 'wyjście z folderu');
select lives_ok($$ select public.save_review('n9', 'tokyo', 5, '', '{}', array[help.pic(7, 1), help.pic(7, 2)]) $$, 'ocena ze zdjęciami');
select is(jsonb_array_length(public.place_reviews('n9') -> 0 -> 'photos'), 2, 'zdjęcia widać przy opinii');
select lives_ok($$ select public.save_review('n9', 'tokyo', 4, 'x', '{}') $$, 'stara wersja aplikacji');
select is(jsonb_array_length(public.place_reviews('n9') -> 0 -> 'photos'), 2, 'nie gubi zdjęć');
select throws_ok($$ select public.save_review('n9', 'tokyo', 5, '', '{}', array(select help.pic(7, n) from generate_series(1, 4) n)) $$, 'P0001', 'review_invalid', 'najwyżej trzy');
select throws_ok($$ select public.save_review('n9', 'tokyo', 5, '', '{}', array[help.pic(7, 9)]) $$, 'P0001', 'review_invalid', 'plik musi istnieć');
select throws_ok($$ select public.save_review('n9', 'tokyo', 5, '', '{}', array[help.pic(7, 1), help.pic(7, 1)]) $$, 'P0001', 'review_invalid', 'bez powtórek');
select throws_ok($$ select public.save_review('n9', 'tokyo', 5, '', '{}', array[help.pic(7, 1, true)]) $$, 'P0001', 'review_invalid', 'miniatura to nie zdjęcie');
select throws_ok($$ select public.save_review('n9', 'tokyo', 5, '', '{}', array[null]) $$, 'P0001', 'review_invalid');
select throws_ok($$ select public.delete_account() $$, 'P0001', 'photos_left', 'najpierw znikają pliki');
select help.login(8);
select lives_ok($$ select public.save_profile('Ciekawski', true) $$);
select throws_ok($$ select public.save_review('n9', 'tokyo', 5, '', '{}', array[help.pic(7, 1)]) $$, 'P0001', 'review_invalid', 'cudze zdjęcie');
select is((select count(*)::int from storage.objects), 0, 'cudzych plików nie widać na liście');
select help.login(0);
select throws_ok($$ select help.send(help.pic(7, 5)) $$, '42501', null, 'anon nie wysyła');
select is(jsonb_array_length(public.place_reviews('n9') -> 0 -> 'photos'), 2, 'anon widzi zdjęcia');
select help.login(7);
select lives_ok($$ select public.save_review('n9', 'tokyo', 4, '', '{}', '{}') $$, 'odpięcie zdjęć');
select is(public.place_reviews('n9') -> 0 -> 'photos', '[]'::jsonb);
reset role;
update public.profiles set banned = true where id = help.u(7);
select help.login(7);
select throws_ok($$ select help.send(help.pic(7, 6)) $$, '42501', null, 'zablokowany nie wysyła');
reset role;
update public.profiles set banned = false where id = help.u(7);
insert into storage.objects (bucket_id, name) select 'review-photos', help.u(7) || '/x' || n from generate_series(1, 60) n;
select help.login(7);
select throws_ok($$ select help.send(help.pic(7, 7)) $$, '42501', null, 'limit na godzinę');

-- Dni podróży
reset role;
create function help.days(marks jsonb, n int, first text, dt numeric) returns jsonb language sql as $$
  select help.doc(marks) || jsonb_build_object('days', jsonb_build_object('n', n, 'from', first), 'dt', dt)
$$;
create function help.sync(doc jsonb) returns jsonb language sql as $$
  select public.sync_trip('aaaaaaaa-0000-4000-8000-000000000008', doc) -> 'doc'
$$;
grant execute on all functions in schema help to anon, authenticated;
select help.login(8);
select is(help.sync(help.doc('{"n1": [1, 100], "n2": [1, 100]}')) -> 'days', null, 'podróż ze starszej wersji nie ma dni');
select is(help.sync(help.days('{"n1": [1, 200, 2], "n2": [1, 100]}', 3, '2027-05-01', 10)) -> 'days', '{"n": 3, "from": "2027-05-01"}', 'dni się zapisują');
select is(help.sync(help.doc('{"n1": [1, 200], "n2": [2, 300]}')) -> 'marks', '{"n1": [1, 200, 2], "n2": [2, 300]}', 'starsza wersja nie kasuje przypisania do dnia');
select is(help.sync(help.doc('{}')) -> 'days' ->> 'n', '3', 'ani liczby dni');
select is(help.sync(help.days('{"n2": [2, 400, 1]}', 5, null, 5)) -> 'days' ->> 'n', '3', 'starsza zmiana dni nie wygrywa');
select is(help.sync(help.days('{}', 0, null, 20)) -> 'days', '{"n": 0, "from": null}', 'podział na dni można usunąć');
select throws_ok($$ select help.sync(help.days('{}', 31, null, 30)) $$, 'P0001', 'trip_invalid');
select throws_ok($$ select help.sync(help.days('{}', 2, 'jutro', 30)) $$, 'P0001', 'trip_invalid');
select throws_ok($$ select help.sync(help.days('{"n1": [1, 1, 99]}', 2, null, 30)) $$, 'P0001', 'trip_invalid');
select throws_ok($$ select help.sync(help.days('{"n1": [1, 1, "x"]}', 2, null, 30)) $$, 'P0001', 'trip_invalid');
select throws_ok($$ select help.sync(help.days('{"n1": [null, 1]}', 2, null, 30)) $$, 'P0001', 'trip_invalid');

-- Zdjęcie podróżnych przy miejscu
select help.login(7);
select lives_ok($$ select public.save_review('n9', 'tokyo', 5, '', '{}', array[help.pic(7, 2)]) $$);
select help.login(0);
select is((select photo from public.city_stats('tokyo') where place_id = 'n9'), help.pic(7, 2), 'miejsce ma zdjęcie');
select is((select photo_by from public.city_stats('tokyo') where place_id = 'n9'), 'Fotograf', 'i podpis');
select help.login(8);
select public.block_user(help.u(7), true);
select is((select photo from public.city_stats('tokyo') where place_id = 'n9'), null, 'zdjęć zablokowanej osoby nie widać');
select is((select n from public.city_stats('tokyo') where place_id = 'n9'), 1::bigint, 'ale jej ocena się liczy');
reset role;
update public.reviews set hidden = true where user_id = help.u(7);
select help.login(0);
select is((select count(*) from public.city_stats('tokyo') where place_id = 'n9'), 0::bigint, 'ukryta opinia nie daje zdjęcia');
reset role;

-- Głosowanie
insert into auth.users (id) values ('00000000-0000-0000-0000-000000000010'), ('00000000-0000-0000-0000-000000000011');
create function help.guest(i int) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || i, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000' || i, true);
  set local role authenticated;
end $$;
create function help.vote(votes jsonb) returns jsonb language sql as $$
  select jsonb_object_agg(v ->> 'nick', v -> 'votes')
  from jsonb_array_elements(public.vote_trip('aaaaaaaa-0000-4000-8000-000000000010', votes) -> 'voters') v
$$;
grant execute on all functions in schema help to anon, authenticated;
select help.guest(10);
select public.save_profile('Glosujaca', true);
select throws_ok($$ select help.vote('{"n1": [2, 10]}') $$, 'P0001', 'not_member', 'bez podróży nie ma głosu');
select public.sync_trip('aaaaaaaa-0000-4000-8000-000000000010', help.doc('{"n1": [1, 100]}'));
select set_config('test.code', public.share_trip('aaaaaaaa-0000-4000-8000-000000000010') ->> 'code', true);
select is(help.vote('{"n1": [2, 10], "c:m5": [3, 10]}'), '{"Glosujaca": {"n1": [2, 10], "c:m5": [3, 10]}}', 'głosy się zapisują');
select is(help.vote('{"n1": [1, 5], "c:m5": [0, 20]}'), '{"Glosujaca": {"n1": [2, 10], "c:m5": [0, 20]}}', 'wygrywa nowszy głos');
select help.guest(11);
select public.save_profile('Znajomy', true);
select throws_ok($$ select help.vote('{"n1": [2, 10]}') $$, 'P0001', 'not_member', 'obcy nie głosuje');
select public.join_trip(current_setting('test.code'));
select is(help.vote('{"n1": [1, 99]}'), '{"Glosujaca": {"n1": [2, 10], "c:m5": [0, 20]}, "Znajomy": {"n1": [1, 99]}}', 'każdy zmienia tylko swoje głosy');
select is(help.vote('{}') -> 'Znajomy', '{"n1": [1, 99]}', 'puste wysłanie nic nie kasuje');
select ok((help.vote('{"n2": [2, 99999999999999]}') -> 'Znajomy' -> 'n2' ->> 1)::numeric < extract(epoch from now()) * 1000 + 120000, 'zegar z przyszłości jest przycinany');
select throws_ok($$ select help.vote(null) $$, 'P0001', 'votes_invalid');
select throws_ok($$ select help.vote('[]') $$, 'P0001', 'votes_invalid');
select throws_ok($$ select help.vote('{"n1": [4, 1]}') $$, 'P0001', 'votes_invalid');
select throws_ok($$ select help.vote('{"n1": [2, "x"]}') $$, 'P0001', 'votes_invalid');
select throws_ok($$ select help.vote('{"n1": 2}') $$, 'P0001', 'votes_invalid');
select throws_ok($$ select help.vote('{"zly": [2, 1]}') $$, 'P0001', 'votes_invalid');
select throws_ok($$ select help.vote((select jsonb_object_agg('n' || i, '[2, 1]'::jsonb) from generate_series(1, 1001) i)) $$, 'P0001', 'votes_invalid', 'limit głosów');
select throws_ok($$ update public.trip_members set votes = '{}' $$, '42501', null, 'tabela jest zamknięta');
select public.leave_trip('aaaaaaaa-0000-4000-8000-000000000010');
select help.guest(10);
select is(help.vote('{}'), '{"Glosujaca": {"n1": [2, 10], "c:m5": [0, 20]}}', 'głosy znikają razem z osobą');
select help.login(0);
select throws_ok($$ select public.vote_trip('aaaaaaaa-0000-4000-8000-000000000010', '{}') $$, '42501', null, 'bez konta nie ma głosowania');
reset role;

select * from finish();
rollback;
