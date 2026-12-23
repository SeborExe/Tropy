-- Tropy: konta, oceny i wspólne podróże.
--
-- Zasada: aplikacja nie ma żadnego dostępu do tabel. Wszystko przechodzi przez funkcje
-- z tego pliku, które same sprawdzają, kto pyta i co wolno mu zrobić.

create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  nick text not null check (nick = btrim(nick) and char_length(nick) between 3 and 24 and nick !~ '[[:cntrl:]]'),
  terms_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  -- Moderacja: true ukrywa wszystkie opinie i blokuje pisanie.
  banned boolean not null default false
);
create unique index profiles_nick on public.profiles (lower(nick));

create table public.reviews (
  user_id uuid not null references public.profiles on delete cascade,
  place_id text not null check (place_id ~ '^(c:[a-z0-9]{1,12}|[nwr][0-9]{1,15})$'),
  city text not null check (city ~ '^[a-z]{2,30}$'),
  stars smallint not null check (stars between 1 and 5),
  body text not null default '' check (char_length(body) <= 600),
  tags text[] not null default '{}' check (
    cardinality(tags) <= 5
    and tags <@ array['must', 'crowded', 'pricey', 'cheap', 'rain', 'kids', 'photo', 'queue', 'overrated', 'calm']
  ),
  updated_at timestamptz not null default now(),
  -- Moderacja: ustawiane automatycznie po trzech zgłoszeniach albo ręcznie w panelu.
  hidden boolean not null default false,
  primary key (user_id, place_id)
);
create index reviews_city on public.reviews (city, place_id) where not hidden;
create index reviews_place on public.reviews (place_id, updated_at desc);

create table public.reports (
  reporter uuid not null references public.profiles on delete cascade,
  author uuid not null,
  place_id text not null,
  reason text not null check (reason in ('spam', 'offensive', 'false', 'other')),
  -- Kopia treści z chwili zgłoszenia, bo autor może ją potem zmienić.
  body text not null,
  created_at timestamptz not null default now(),
  primary key (reporter, author, place_id),
  foreign key (author, place_id) references public.reviews (user_id, place_id) on delete cascade
);

create table public.blocks (
  user_id uuid not null references public.profiles on delete cascade,
  blocked uuid not null references public.profiles on delete cascade,
  primary key (user_id, blocked),
  check (user_id <> blocked)
);

create table public.trips (
  id uuid primary key,
  doc jsonb not null,
  code text unique,
  updated_at timestamptz not null default now()
);

create table public.trip_members (
  trip_id uuid not null references public.trips on delete cascade,
  user_id uuid not null references public.profiles on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (trip_id, user_id)
);
create index trip_members_user on public.trip_members (user_id);

alter table public.profiles enable row level security;
alter table public.reviews enable row level security;
alter table public.reports enable row level security;
alter table public.blocks enable row level security;
alter table public.trips enable row level security;
alter table public.trip_members enable row level security;
revoke all on public.profiles, public.reviews, public.reports, public.blocks, public.trips, public.trip_members
  from public, anon, authenticated;

-- Funkcje pomocnicze są poza schematem public, więc nie widać ich z internetu.
create schema private;
revoke all on schema private from public, anon, authenticated;

-- Zwraca id piszącego użytkownika albo kończy się błędem.
create function private.writer() returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  is_banned boolean;
begin
  if me is null then
    raise exception 'not_signed_in';
  end if;
  select p.banned into is_banned from public.profiles p where p.id = me;
  if is_banned is null then
    raise exception 'no_profile';
  end if;
  if is_banned then
    raise exception 'banned';
  end if;
  return me;
end $$;

create function private.now_ms() returns numeric
language sql stable set search_path = '' as $$
  select floor(extract(epoch from clock_timestamp()) * 1000)
$$;

---------- konto ----------

create function public.me() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', p.id,
    'nick', p.nick,
    'banned', p.banned,
    'reviews', (select count(*) from public.reviews r where r.user_id = p.id)
  )
  from public.profiles p where p.id = auth.uid()
$$;

create function public.save_profile(p_nick text, p_terms boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'not_signed_in';
  end if;
  if exists (select 1 from public.profiles where id = me) then
    perform private.writer();
    update public.profiles set nick = btrim(p_nick) where id = me;
  else
    if not coalesce(p_terms, false) then
      raise exception 'terms_required';
    end if;
    insert into public.profiles (id, nick) values (me, btrim(p_nick));
  end if;
  return public.me();
exception
  when unique_violation then raise exception 'nick_taken';
  when check_violation then raise exception 'nick_invalid';
end $$;

-- Usuwa konto razem z ocenami, zgłoszeniami i podróżami, których nikt inny nie używa.
create function public.delete_account() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'not_signed_in';
  end if;
  delete from public.trips t
  where exists (select 1 from public.trip_members m where m.trip_id = t.id and m.user_id = me)
    and not exists (select 1 from public.trip_members m where m.trip_id = t.id and m.user_id <> me);
  delete from auth.users where id = me;
end $$;

---------- oceny ----------

create function public.city_stats(p_city text) returns table (place_id text, n bigint, avg numeric)
language sql stable security definer set search_path = '' as $$
  select r.place_id, count(*), round(avg(r.stars), 2)
  from public.reviews r join public.profiles p on p.id = r.user_id
  where r.city = p_city and not r.hidden and not p.banned
  group by r.place_id
$$;

create function public.place_reviews(p_place text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(x.item order by x.mine desc, x.updated_at desc), '[]')
  from (
    select
      r.user_id = auth.uid() as mine,
      r.updated_at,
      jsonb_build_object(
        'user', r.user_id, 'nick', p.nick, 'stars', r.stars, 'body', r.body, 'tags', r.tags,
        'at', floor(extract(epoch from r.updated_at) * 1000),
        'mine', coalesce(r.user_id = auth.uid(), false),
        'hidden', r.hidden
      ) as item
    from public.reviews r join public.profiles p on p.id = r.user_id
    where r.place_id = p_place
      and (r.user_id = auth.uid() or (not r.hidden and not p.banned))
      and not exists (select 1 from public.blocks b where b.user_id = auth.uid() and b.blocked = r.user_id)
    order by coalesce(r.user_id = auth.uid(), false) desc, r.updated_at desc
    limit 60
  ) x
$$;

create function public.save_review(p_place text, p_city text, p_stars int, p_body text, p_tags text[]) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.writer();
begin
  if (select count(*) from public.reviews r where r.user_id = me and r.updated_at > now() - interval '1 hour') >= 60 then
    raise exception 'too_fast';
  end if;
  insert into public.reviews (user_id, place_id, city, stars, body, tags)
  values (me, p_place, p_city, p_stars, btrim(coalesce(p_body, '')), coalesce(p_tags, '{}'))
  on conflict (user_id, place_id) do update
    set stars = excluded.stars, body = excluded.body, tags = excluded.tags, updated_at = now();
exception
  when check_violation then raise exception 'review_invalid';
end $$;

create function public.delete_review(p_place text) returns void
language sql security definer set search_path = '' as $$
  -- Ukrytej opinii nie da się usunąć i dodać od nowa, żeby obejść moderację.
  delete from public.reviews where user_id = auth.uid() and place_id = p_place and not hidden
$$;

create function public.report_review(p_author uuid, p_place text, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.writer();
begin
  if p_author = me then
    raise exception 'own_review';
  end if;
  insert into public.reports (reporter, author, place_id, reason, body)
  select me, r.user_id, r.place_id, p_reason, r.body
  from public.reviews r where r.user_id = p_author and r.place_id = p_place
  on conflict do nothing;
  update public.reviews r set hidden = true
  where r.user_id = p_author and r.place_id = p_place
    and (select count(*) from public.reports x where x.author = p_author and x.place_id = p_place) >= 3;
end $$;

create function public.block_user(p_user uuid, p_on boolean default true) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.writer();
begin
  if p_on then
    insert into public.blocks (user_id, blocked)
    select me, p.id from public.profiles p where p.id = p_user and p.id <> me
    on conflict do nothing;
  else
    delete from public.blocks where user_id = me and blocked = p_user;
  end if;
end $$;

create function public.my_blocks() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('user', p.id, 'nick', p.nick) order by lower(p.nick)), '[]')
  from public.blocks b join public.profiles p on p.id = b.blocked
  where b.user_id = auth.uid()
$$;

---------- podróże ----------
--
-- Dokument podróży:
--   {"name", "nt", "city", "created", "subs", "marks": {miejsce: [stan, czas]}, "route", "rt"}
-- Stan: 0 usunięte z planu, 1 w planie, 2 odwiedzone. Czasy (ms) mówią, która zmiana jest nowsza,
-- dzięki czemu dwie osoby mogą zmieniać ten sam plan, nawet bez internetu.

create function private.clean_doc(d jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  top numeric := private.now_ms() + 60000;
  marks jsonb;
begin
  if d is null or jsonb_typeof(d) <> 'object' or pg_column_size(d) > 200000
    or jsonb_typeof(d -> 'marks') is distinct from 'object'
    or jsonb_typeof(d -> 'subs') is distinct from 'array'
    or coalesce(d ->> 'city', '') !~ '^[a-z]{2,30}$'
    or char_length(coalesce(d ->> 'name', '')) not between 1 and 60
    or jsonb_typeof(d -> 'nt') is distinct from 'number'
    or jsonb_typeof(d -> 'rt') is distinct from 'number'
    or jsonb_typeof(d -> 'created') is distinct from 'number'
    or coalesce(jsonb_typeof(d -> 'route'), 'null') not in ('null', 'object')
    or (select count(*) from jsonb_object_keys(d -> 'marks')) > 2000
    or exists (
      select 1 from jsonb_each(d -> 'marks') m
      where m.key !~ '^(c:[a-z0-9]{1,12}|[nwr][0-9]{1,15})$'
        or jsonb_typeof(m.value) <> 'array'
        or m.value ->> 0 not in ('0', '1', '2')
        or jsonb_typeof(m.value -> 1) is distinct from 'number'
    )
  then
    raise exception 'trip_invalid';
  end if;
  -- Telefon z zegarem w przyszłości nie może wygrywać na zawsze.
  select coalesce(jsonb_object_agg(m.key, jsonb_build_array(m.value -> 0, least((m.value ->> 1)::numeric, top))), '{}')
  into marks from jsonb_each(d -> 'marks') m;
  return jsonb_build_object(
    'name', d -> 'name', 'nt', least((d ->> 'nt')::numeric, top), 'city', d -> 'city', 'created', d -> 'created',
    'subs', d -> 'subs', 'marks', marks, 'route', d -> 'route', 'rt', least((d ->> 'rt')::numeric, top)
  );
end $$;

create function private.merge_docs(a jsonb, b jsonb) returns jsonb
language sql immutable set search_path = '' as $$
  select a
    || case when (b ->> 'nt')::numeric > (a ->> 'nt')::numeric
         then jsonb_build_object('name', b -> 'name', 'subs', b -> 'subs', 'nt', b -> 'nt') else '{}' end
    || case when (b ->> 'rt')::numeric > (a ->> 'rt')::numeric
         then jsonb_build_object('route', b -> 'route', 'rt', b -> 'rt') else '{}' end
    || jsonb_build_object('marks', coalesce((
         select jsonb_object_agg(m.key, m.value) from (
           select distinct on (u.key) u.key, u.value
           from (select * from jsonb_each(a -> 'marks') union all select * from jsonb_each(b -> 'marks')) u
           order by u.key, (u.value ->> 1)::numeric desc, u.value ->> 0 desc
         ) m
       ), '{}'))
$$;

create function private.trip_view(p_id uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', t.id, 'doc', t.doc, 'code', t.code,
    'members', (
      select jsonb_agg(p.nick order by m.joined_at, p.nick)
      from public.trip_members m join public.profiles p on p.id = m.user_id where m.trip_id = t.id
    )
  ) from public.trips t where t.id = p_id
$$;

create function private.is_member(p_id uuid, p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.trip_members m where m.trip_id = p_id and m.user_id = p_user)
$$;

-- Wysyła swoją wersję podróży i dostaje połączoną ze zmianami innych.
create function public.sync_trip(p_id uuid, p_doc jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.writer();
  mine jsonb := private.clean_doc(p_doc);
  stored jsonb;
begin
  select t.doc into stored from public.trips t where t.id = p_id for update;
  if not found then
    if (select count(*) from public.trip_members m where m.user_id = me) >= 200 then
      raise exception 'too_many_trips';
    end if;
    insert into public.trips (id, doc) values (p_id, mine);
    insert into public.trip_members (trip_id, user_id) values (p_id, me);
  elsif not private.is_member(p_id, me) then
    raise exception 'not_member';
  else
    stored := private.merge_docs(stored, mine);
    update public.trips t set doc = stored, updated_at = now() where t.id = p_id and t.doc <> stored;
  end if;
  return private.trip_view(p_id);
end $$;

create function public.my_trips() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(private.trip_view(m.trip_id) order by m.joined_at desc), '[]')
  from public.trip_members m where m.user_id = auth.uid()
$$;

-- Włącza (albo wyłącza) kod zaproszenia.
create function public.share_trip(p_id uuid, p_on boolean default true) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.writer();
  -- Bez znaków, które łatwo pomylić: 0/O, 1/I/L.
  letters constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  fresh text;
begin
  if not private.is_member(p_id, me) then
    raise exception 'not_member';
  end if;
  if p_on then
    -- gen_random_uuid korzysta z bezpiecznego generatora, w przeciwieństwie do random().
    -- Początek uuid (12 znaków szesnastkowych) jest w pełni losowy: 4 znaki kodu z każdego.
    select string_agg(substr(letters, 1 + (('x' || substr(h.hex, 1 + i * 3, 3))::bit(12)::int % 31), 1), '')
    into fresh
    from (
      select left(replace(gen_random_uuid()::text, '-', ''), 12)
          || left(replace(gen_random_uuid()::text, '-', ''), 12) as hex
    ) h, generate_series(0, 7) i;
    update public.trips t set code = fresh where t.id = p_id and t.code is null;
  else
    update public.trips t set code = null where t.id = p_id;
  end if;
  return private.trip_view(p_id);
end $$;

create function public.join_trip(p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.writer();
  found_id uuid;
begin
  select t.id into found_id from public.trips t
  where t.code = upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')) for update;
  if found_id is null then
    raise exception 'bad_code';
  end if;
  if not private.is_member(found_id, me)
    and (select count(*) from public.trip_members m where m.trip_id = found_id) >= 20 then
    raise exception 'trip_full';
  end if;
  insert into public.trip_members (trip_id, user_id) values (found_id, me) on conflict do nothing;
  return private.trip_view(found_id);
end $$;

-- Odchodzi z podróży. Gdy nikt nie zostaje, treść znika, a pusty wpis pilnuje,
-- żeby drugi telefon tej samej osoby nie odtworzył usuniętej podróży.
create function public.leave_trip(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.writer();
begin
  perform 1 from public.trips t where t.id = p_id for update;
  delete from public.trip_members where trip_id = p_id and user_id = me;
  update public.trips t set doc = '{}', code = null
  where t.id = p_id and not exists (select 1 from public.trip_members m where m.trip_id = p_id);
end $$;

---------- dostęp ----------

revoke execute on all functions in schema public from public, anon, authenticated;
revoke execute on all functions in schema private from public, anon, authenticated;
-- Oceny innych widać bez logowania.
grant execute on function public.city_stats(text), public.place_reviews(text) to anon, authenticated;
grant execute on function
  public.me(), public.save_profile(text, boolean), public.delete_account(),
  public.save_review(text, text, int, text, text[]), public.delete_review(text),
  public.report_review(uuid, text, text), public.block_user(uuid, boolean), public.my_blocks(),
  public.sync_trip(uuid, jsonb), public.my_trips(), public.share_trip(uuid, boolean),
  public.join_trip(text), public.leave_trip(uuid)
  to authenticated;
