-- Manual migration. Never run from a website build or against an unreviewed project.
-- Require staging verification of public.is_host() and a policy backup before production.
-- These guards do not grant access, change SELECT, rewrite records or replace is_host().
begin;
set local lock_timeout = '3s';

do $check$
begin
  if not has_function_privilege('authenticated','public.is_host()','EXECUTE')
     or not exists (select 1 from pg_proc where oid='public.is_host()'::regprocedure
                    and prorettype='boolean'::regtype and not proretset)
     or (select count(*) from pg_class where relrowsecurity and oid in
         ('public.events'::regclass,'public.articles'::regclass,'storage.objects'::regclass)) <> 3 then
    raise exception 'Expected host function or RLS settings missing';
  end if;
end
$check$;

-- Restrictive policies combine with ALL existing permissive grants using AND.
-- Both the original and resulting row need permission on UPDATE.
create policy asc_host_insert on public.events as restrictive
  for insert to authenticated with check (public.is_host() is true);
create policy asc_host_update on public.events as restrictive
  for update to authenticated using (public.is_host() is true)
  with check (public.is_host() is true);
create policy asc_host_delete on public.events as restrictive
  for delete to authenticated using (public.is_host() is true);

create policy asc_host_insert on public.articles as restrictive
  for insert to authenticated with check (public.is_host() is true);
create policy asc_host_update on public.articles as restrictive
  for update to authenticated using (public.is_host() is true)
  with check (public.is_host() is true);
create policy asc_host_delete on public.articles as restrictive
  for delete to authenticated using (public.is_host() is true);

-- Leave other buckets governed by their existing policies.
create policy asc_images_insert on storage.objects as restrictive
  for insert to authenticated
  with check (bucket_id <> 'event-images' or public.is_host() is true);
create policy asc_images_update on storage.objects as restrictive
  for update to authenticated
  using (bucket_id <> 'event-images' or public.is_host() is true)
  with check (bucket_id <> 'event-images' or public.is_host() is true);
create policy asc_images_delete on storage.objects as restrictive
  for delete to authenticated
  using (bucket_id <> 'event-images' or public.is_host() is true);
commit;
