-- Głosowanie we wspólnej podróży.
-- Każdy członek ma własne głosy: {miejsce: [głos, czas]}. Głos: 0 cofnięty, 1 nie, 2 chcę, 3 koniecznie.
-- Zapisać można tylko swoje, a widzą je wszyscy w podróży. Znikają razem z wyjściem z podróży.

alter table public.trip_members add column votes jsonb not null default '{}';

create or replace function private.trip_view(p_id uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', t.id, 'doc', t.doc, 'code', t.code,
    'members', (
      select jsonb_agg(p.nick order by m.joined_at, p.nick)
      from public.trip_members m join public.profiles p on p.id = m.user_id where m.trip_id = t.id
    ),
    'voters', (
      select jsonb_agg(jsonb_build_object('id', p.id, 'nick', p.nick, 'votes', m.votes) order by m.joined_at, p.nick)
      from public.trip_members m join public.profiles p on p.id = m.user_id where m.trip_id = t.id
    )
  ) from public.trips t where t.id = p_id
$$;

-- Dokłada swoje głosy i zwraca podróż z głosami wszystkich. Przy każdym miejscu wygrywa głos nowszy.
create function public.vote_trip(p_id uuid, p_votes jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.writer();
  top numeric := private.now_ms() + 60000;
  fresh jsonb;
begin
  if not private.is_member(p_id, me) then
    raise exception 'not_member';
  end if;
  if p_votes is null or jsonb_typeof(p_votes) <> 'object' or pg_column_size(p_votes) > 100000
    or exists (
      select 1 from jsonb_each(p_votes) v
      where v.key !~ '^(c:[a-z0-9]{1,12}|[nwr][0-9]{1,15})$'
        or jsonb_typeof(v.value) <> 'array'
        or coalesce(v.value ->> 0, '') not in ('0', '1', '2', '3')
        or jsonb_typeof(v.value -> 1) is distinct from 'number'
    )
  then
    raise exception 'votes_invalid';
  end if;
  -- Blokada wiersza: dwa telefony tej samej osoby nie nadpiszą się nawzajem.
  select m.votes into fresh from public.trip_members m where m.trip_id = p_id and m.user_id = me for update;
  select coalesce(jsonb_object_agg(x.key, x.value), '{}') into fresh from (
    select distinct on (u.key) u.key, u.value
    from (
      select * from jsonb_each(fresh)
      union all
      select v.key, jsonb_build_array((v.value ->> 0)::int, least((v.value ->> 1)::numeric, top)) from jsonb_each(p_votes) v
    ) u
    order by u.key, (u.value ->> 1)::numeric desc, u.value ->> 0 desc
  ) x;
  if (select count(*) from jsonb_object_keys(fresh)) > 1000 then
    raise exception 'votes_invalid';
  end if;
  update public.trip_members m set votes = fresh where m.trip_id = p_id and m.user_id = me and m.votes <> fresh;
  return private.trip_view(p_id);
end $$;

revoke execute on function public.vote_trip(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.vote_trip(uuid, jsonb) to authenticated;
