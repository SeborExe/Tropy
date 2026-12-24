-- Zdjęcia przy ocenach: najwyżej 3, w publicznym zasobniku review-photos.
-- Plik nazywa się <id użytkownika>/<uuid>.jpg, a jego miniatura <id użytkownika>/<uuid>_s.jpg.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('review-photos', 'review-photos', true, 1048576, array['image/jpeg']);

alter table public.reviews
  add column photos text[] not null default '{}' check (cardinality(photos) <= 3);

-- Kto może wysłać plik: osoba z profilem, bez blokady, do własnego folderu i w granicach limitu.
create function private.may_add_photo(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null
    and p_name ~ ('^' || auth.uid() || '/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}(_s)?\.jpg$')
    and exists (select 1 from public.profiles p where p.id = auth.uid() and not p.banned)
    and (select count(*) < 600 and count(*) filter (where o.created_at > now() - interval '1 hour') < 60
         from storage.objects o
         where o.bucket_id = 'review-photos' and o.name like auth.uid() || '/%')
$$;
revoke execute on function private.may_add_photo(text) from public, anon, authenticated;
-- Reguły zasobnika działają z prawami użytkownika, więc musi on móc wywołać tę jedną funkcję.
grant usage on schema private to authenticated;
grant execute on function private.may_add_photo(text) to authenticated;

create policy "zdjecia: dodawanie do wlasnego folderu" on storage.objects for insert to authenticated
  with check (bucket_id = 'review-photos' and private.may_add_photo(name));
create policy "zdjecia: podglad wlasnych plikow" on storage.objects for select to authenticated
  using (bucket_id = 'review-photos' and split_part(name, '/', 1) = (select auth.uid())::text);
create policy "zdjecia: usuwanie wlasnych plikow" on storage.objects for delete to authenticated
  using (bucket_id = 'review-photos' and split_part(name, '/', 1) = (select auth.uid())::text);

-- p_photos: null zostawia zdjęcia bez zmian (tak robią starsze wersje aplikacji), pusta lista je odpina.
drop function public.save_review(text, text, int, text, text[]);
create function public.save_review(
  p_place text, p_city text, p_stars int, p_body text, p_tags text[], p_photos text[] default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.writer();
begin
  if (select count(*) from public.reviews r where r.user_id = me and r.updated_at > now() - interval '1 hour') >= 60 then
    raise exception 'too_fast';
  end if;
  -- Tylko własne, naprawdę wysłane pliki, bez powtórek i miniatur.
  if exists (
    select 1 from unnest(p_photos) as f(name)
    where f.name is null or f.name like '%\_s.jpg' or split_part(f.name, '/', 1) <> me::text
      or not exists (select 1 from storage.objects o where o.bucket_id = 'review-photos' and o.name = f.name)
  ) or cardinality(p_photos) <> (select count(distinct f.name) from unnest(p_photos) as f(name)) then
    raise exception 'review_invalid';
  end if;
  insert into public.reviews (user_id, place_id, city, stars, body, tags, photos)
  values (me, p_place, p_city, p_stars, btrim(coalesce(p_body, '')), coalesce(p_tags, '{}'), coalesce(p_photos, '{}'))
  on conflict (user_id, place_id) do update
    set stars = excluded.stars, body = excluded.body, tags = excluded.tags, updated_at = now(),
        photos = case when p_photos is null then reviews.photos else excluded.photos end;
exception
  when check_violation then raise exception 'review_invalid';
end $$;
revoke execute on function public.save_review(text, text, int, text, text[], text[]) from public, anon, authenticated;
grant execute on function public.save_review(text, text, int, text, text[], text[]) to authenticated;

create or replace function public.place_reviews(p_place text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(x.item order by x.mine desc, x.updated_at desc), '[]')
  from (
    select
      r.user_id = auth.uid() as mine,
      r.updated_at,
      jsonb_build_object(
        'user', r.user_id, 'nick', p.nick, 'stars', r.stars, 'body', r.body, 'tags', r.tags, 'photos', r.photos,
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

-- Konto znika dopiero po skasowaniu plików, żeby żadne zdjęcie nie zostało bez właściciela.
create or replace function public.delete_account() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'not_signed_in';
  end if;
  if exists (select 1 from storage.objects o where o.bucket_id = 'review-photos' and o.name like me || '/%') then
    raise exception 'photos_left';
  end if;
  delete from public.trips t
  where exists (select 1 from public.trip_members m where m.trip_id = t.id and m.user_id = me)
    and not exists (select 1 from public.trip_members m where m.trip_id = t.id and m.user_id <> me);
  delete from auth.users where id = me;
end $$;
