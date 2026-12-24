-- Manual, once, after supabase_host_guards.sql. Supply the verified primary
-- account UUID privately in this editor, never commit a populated copy.
begin;
create schema asc_private;
revoke all on schema asc_private from public, anon, authenticated;
create table asc_private.owner (
 singleton boolean primary key default true check(singleton),
 uid uuid not null unique references auth.users(id) on delete restrict
);
create table asc_private.hosts (
 uid uuid primary key references auth.users(id) on delete cascade,
 access_role text not null check(access_role in ('events','articles','full')),
 granted_at timestamptz not null default now()
);
revoke all on all tables in schema asc_private from public, anon, authenticated;
alter table asc_private.owner enable row level security;
alter table asc_private.hosts enable row level security;
do $bootstrap$$
declare principal uuid := 'REPLACE_WITH_VERIFIED_OWNER_UUID';
begin
  if not exists (select from auth.users where id=principal and email_confirmed_at is not null
    and deleted_at is null and not coalesce(is_anonymous,false)) then
    raise exception 'Verified owner required';
  end if;
  insert into asc_private.owner(uid) values(principal);
end $bootstrap$$;

create function public.asc_owner() returns boolean
language sql stable security definer set search_path = '' as $$
 select exists (select from asc_private.owner where uid=auth.uid())
$$;

-- Preserve the function identity so current RLS policies use the same gate.
create or replace function public.is_host() returns boolean
language sql stable security definer set search_path = '' as $$
 select public.asc_owner() or exists (
   select from asc_private.hosts h join auth.users u on h.uid=u.id
   where h.uid=auth.uid() and u.deleted_at is null and u.email_confirmed_at is not null
     and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until <= now())
 )
$$;

create function public.asc_hosts() returns table(member_id uuid, address text, confirmed boolean, access_role text)
language plpgsql stable security definer set search_path = '' as $$
begin
 if not public.asc_owner() then raise insufficient_privilege; end if;
 return query select h.uid,u.email::text,u.email_confirmed_at is not null,h.access_role
 from asc_private.hosts h join auth.users u on u.id=h.uid order by h.granted_at desc;
end $$;

create function public.asc_grant(address text, requested_role text, invited_id uuid default null) returns boolean
language plpgsql security definer set search_path = '' as $$
declare target uuid;
begin
 if not public.asc_owner() then raise insufficient_privilege; end if;
 select u.id into target from auth.users u
 where lower(u.email)=lower(trim(address)) and u.deleted_at is null
 and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until <= now())
 and (invited_id is null or u.id=invited_id)
 and (u.email_confirmed_at is not null or u.invited_at is not null);
 if target is null then return false; end if;
 if target=auth.uid() then raise exception 'Owner excluded'; end if;
 insert into asc_private.hosts(uid,access_role) values(target,requested_role)
 on conflict(uid) do update set access_role=excluded.access_role;
 return true;
end $$;

create function public.asc_revoke(member_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
 if not public.asc_owner() or member_id=auth.uid() then raise insufficient_privilege; end if;
 delete from asc_private.hosts where uid=member_id;
end $$;
revoke all on function public.asc_owner(),public.asc_hosts(),public.asc_grant(text,text,uuid),public.asc_revoke(uuid) from public,anon;
grant execute on function public.asc_owner(),public.asc_hosts(),public.asc_grant(text,text,uuid),public.asc_revoke(uuid) to authenticated;
create function public.asc_role() returns text
language sql stable security definer set search_path = '' as $$
 select case when public.asc_owner() then 'owner'
   when public.is_host() then (select access_role from asc_private.hosts where uid=auth.uid())
   else null end
$$;
revoke all on function public.asc_role() from public,anon;
grant execute on function public.asc_role() to authenticated;

-- These restrictions apply in addition to all previous host guards.
create policy asc_section_insert on public.events as restrictive
 for insert to authenticated with check ((select public.asc_role()) in ('owner','full','events'));
create policy asc_section_update on public.events as restrictive
 for update to authenticated using ((select public.asc_role()) in ('owner','full','events')) with check ((select public.asc_role()) in ('owner','full','events'));
create policy asc_section_delete on public.events as restrictive
 for delete to authenticated using ((select public.asc_role()) in ('owner','full','events'));
create policy asc_section_insert on public.articles as restrictive
 for insert to authenticated with check ((select public.asc_role()) in ('owner','full','articles'));
create policy asc_section_update on public.articles as restrictive
 for update to authenticated using ((select public.asc_role()) in ('owner','full','articles')) with check ((select public.asc_role()) in ('owner','full','articles'));
create policy asc_section_delete on public.articles as restrictive
 for delete to authenticated using ((select public.asc_role()) in ('owner','full','articles'));
create policy asc_section_insert on public.site_content as restrictive
 for insert to authenticated with check ((select public.asc_role()) in ('owner','full'));
create policy asc_section_update on public.site_content as restrictive
 for update to authenticated using ((select public.asc_role()) in ('owner','full')) with check ((select public.asc_role()) in ('owner','full'));
create policy asc_section_delete on public.site_content as restrictive
 for delete to authenticated using ((select public.asc_role()) in ('owner','full'));
create policy asc_section_insert on storage.objects as restrictive
 for insert to authenticated with check (bucket_id <> 'event-images' or (select public.asc_role()) in ('owner','full') or ((select public.asc_role()) in ('events','articles') and split_part(name,'/',1)=(select public.asc_role()) and name not like '%..%' and position('/' in name)>1));
create policy asc_section_update on storage.objects as restrictive
 for update to authenticated using (bucket_id <> 'event-images' or (select public.asc_role()) in ('owner','full')) with check (bucket_id <> 'event-images' or (select public.asc_role()) in ('owner','full'));
create policy asc_section_delete on storage.objects as restrictive
 for delete to authenticated using (bucket_id <> 'event-images' or (select public.asc_role()) in ('owner','full'));
create function public.asc_access_ready() returns boolean
language sql stable security invoker set search_path = '' as $$ select true $$;
grant execute on function public.asc_access_ready() to anon,authenticated;
commit;
