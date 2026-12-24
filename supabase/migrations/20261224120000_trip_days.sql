-- Podróż podzielona na dni.
-- Dokument dostaje "days" {"n": liczba dni, "from": pierwszy dzień albo null} z czasem zmiany "dt",
-- a znacznik miejsca trzeci element: numer dnia. Dokumenty ze starszych wersji są nadal poprawne.

create or replace function private.clean_doc(d jsonb) returns jsonb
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
    or coalesce(jsonb_typeof(d -> 'dt'), 'number') <> 'number'
    or (d ? 'days' and (
      jsonb_typeof(d -> 'days') <> 'object'
      or coalesce(d -> 'days' ->> 'n', '') !~ '^([0-9]|[12][0-9]|30)$'
      or coalesce(d -> 'days' ->> 'from', '2000-01-01') !~ '^20[0-9]{2}-[01][0-9]-[0-3][0-9]$'
    ))
    or (select count(*) from jsonb_object_keys(d -> 'marks')) > 2000
    or exists (
      select 1 from jsonb_each(d -> 'marks') m
      where m.key !~ '^(c:[a-z0-9]{1,12}|[nwr][0-9]{1,15})$'
        or jsonb_typeof(m.value) <> 'array'
        or coalesce(m.value ->> 0, '') not in ('0', '1', '2')
        or jsonb_typeof(m.value -> 1) is distinct from 'number'
        or coalesce(m.value ->> 2, '0') !~ '^([0-9]|[12][0-9]|30)$'
    )
  then
    raise exception 'trip_invalid';
  end if;
  -- Telefon z zegarem w przyszłości nie może wygrywać na zawsze.
  select coalesce(jsonb_object_agg(m.key,
    jsonb_build_array(m.value -> 0, least((m.value ->> 1)::numeric, top))
      || case when m.value -> 2 is null then '[]' else jsonb_build_array((m.value ->> 2)::int) end
  ), '{}')
  into marks from jsonb_each(d -> 'marks') m;
  return jsonb_build_object(
    'name', d -> 'name', 'nt', least((d ->> 'nt')::numeric, top), 'city', d -> 'city', 'created', d -> 'created',
    'subs', d -> 'subs', 'marks', marks, 'route', d -> 'route', 'rt', least((d ->> 'rt')::numeric, top)
  ) || case when d ? 'days' then jsonb_build_object(
    'days', jsonb_build_object('n', (d -> 'days' ->> 'n')::int, 'from', d -> 'days' -> 'from'),
    'dt', least(coalesce((d ->> 'dt')::numeric, 0), top)
  ) else '{}' end;
end $$;

create or replace function private.merge_docs(a jsonb, b jsonb) returns jsonb
language sql immutable set search_path = '' as $$
  select a
    || case when (b ->> 'nt')::numeric > (a ->> 'nt')::numeric
         then jsonb_build_object('name', b -> 'name', 'subs', b -> 'subs', 'nt', b -> 'nt') else '{}' end
    || case when (b ->> 'rt')::numeric > (a ->> 'rt')::numeric
         then jsonb_build_object('route', b -> 'route', 'rt', b -> 'rt') else '{}' end
    || case when b ? 'days' and (not a ? 'days' or (b ->> 'dt')::numeric > (a ->> 'dt')::numeric)
         then jsonb_build_object('days', b -> 'days', 'dt', b -> 'dt') else '{}' end
    || jsonb_build_object('marks', coalesce((
         select jsonb_object_agg(m.key, m.value) from (
           select distinct on (u.key) u.key, u.value
           from (select * from jsonb_each(a -> 'marks') union all select * from jsonb_each(b -> 'marks')) u
           -- Przy remisie pełniejszy znacznik: starsza wersja aplikacji odsyła go bez numeru dnia.
           order by u.key, (u.value ->> 1)::numeric desc, u.value ->> 0 desc, u.value ->> 2 desc nulls last
         ) m
       ), '{}'))
$$;

-- Średnie ocen razem ze zdjęciem od podróżnych, dla miejsc, które nie mają innego.
drop function public.city_stats(text);
create function public.city_stats(p_city text)
returns table (place_id text, n bigint, avg numeric, photo text, photo_by text)
language sql stable security definer set search_path = '' as $$
  with visible as (
    select r.*, p.nick,
      cardinality(r.photos) > 0
        and not exists (select 1 from public.blocks b where b.user_id = auth.uid() and b.blocked = r.user_id) as pictured
    from public.reviews r join public.profiles p on p.id = r.user_id
    where r.city = p_city and not r.hidden and not p.banned
  )
  select v.place_id, count(*), round(avg(v.stars), 2),
    (array_agg(v.photos[1] order by v.stars desc, v.updated_at desc) filter (where v.pictured))[1],
    (array_agg(v.nick order by v.stars desc, v.updated_at desc) filter (where v.pictured))[1]
  from visible v
  group by v.place_id
$$;
revoke execute on function public.city_stats(text) from public, anon, authenticated;
grant execute on function public.city_stats(text) to anon, authenticated;
