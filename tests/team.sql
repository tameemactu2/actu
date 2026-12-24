\set ON_ERROR_STOP on
-- Isolated temporary cluster only, after tests/rls.sql.
do $$ begin if current_database() <> 'asc_disposable_test' then raise exception 'test database only'; end if; end $$;
create schema auth;
create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,invited_at timestamptz,deleted_at timestamptz,is_anonymous boolean default false,banned_until timestamptz);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('fixture.uid',true),'')::uuid $$;
insert into auth.users(id,email,email_confirmed_at,invited_at) values
('00000000-0000-4000-8000-000000000001','owner@example.invalid',now(),null),
('00000000-0000-4000-8000-000000000002','editor@example.invalid',null,now());
alter table storage.objects add column name text;
create table public.site_content(id integer);
alter table public.site_content enable row level security;
create policy fixture_content on public.site_content to authenticated using(true) with check(true);
grant select,insert,update,delete on public.site_content to authenticated;
\ir team-fixture.sql
set role authenticated;
set fixture.uid='00000000-0000-4000-8000-000000000001';
do $$ begin
 if not asc_owner() or not is_host() then raise exception 'missing owner'; end if;
 if not asc_grant('editor@example.invalid','events') then raise exception 'not granted'; end if;
 if (select count(*) from asc_hosts())<>1 then raise exception 'list'; end if;
 begin perform asc_revoke('00000000-0000-4000-8000-000000000001'); raise exception 'removed owner'; exception when insufficient_privilege then null; end;
end $$;
set fixture.uid='00000000-0000-4000-8000-000000000002';
do $$ begin if is_host() then raise exception 'pending'; end if; end $$;
reset role;
update auth.users set email_confirmed_at=now() where email='editor@example.invalid';
set role authenticated;
do $$ begin
 insert into public.events(id) values (60);
 insert into storage.objects(id,name) values(60,'events/fixture.png');
 begin insert into public.articles(id) values (60); raise exception 'articles'; exception when insufficient_privilege then null; end;
 begin insert into storage.objects(id,name) values (61,'articles/fixture.png'); raise exception 'wrong folder'; exception when insufficient_privilege then null; end;
 begin insert into public.site_content(id) values (60); raise exception 'site'; exception when insufficient_privilege then null; end;
 if asc_owner() or not is_host() then raise exception 'editor'; end if;
 begin perform asc_grant('owner@example.invalid','full'); raise exception 'can grant'; exception when insufficient_privilege then null; end;
 begin perform asc_revoke('00000000-0000-4000-8000-000000000002'); raise exception 'can revoke'; exception when insufficient_privilege then null; end;
 begin perform * from asc_hosts(); raise exception 'can list'; exception when insufficient_privilege then null; end;
end $$;
set fixture.uid='00000000-0000-4000-8000-000000000001';
select asc_grant('editor@example.invalid','articles');
set fixture.uid='00000000-0000-4000-8000-000000000002';
do $$ begin
 insert into public.articles(id) values (61);
 delete from public.events where id=60;
 if found then raise exception 'events delete'; end if;
 update public.events set label='test' where id=60;
 if found then raise exception 'events update'; end if;
end $$;
set fixture.uid='00000000-0000-4000-8000-000000000001';
select asc_grant('editor@example.invalid','full');
set fixture.uid='00000000-0000-4000-8000-000000000002';
insert into public.site_content values (61);
do $$ begin if asc_owner() then raise exception 'full is not owner'; end if; end $$;
set fixture.uid='00000000-0000-4000-8000-000000000001';
select asc_revoke('00000000-0000-4000-8000-000000000002');
set fixture.uid='00000000-0000-4000-8000-000000000002';
do $$ begin if is_host() then raise exception 'revoked'; end if; end $$;
reset role;
set role anon;
do $$ begin
 begin perform * from asc_hosts(); raise exception 'anon list'; exception when insufficient_privilege then null; end;
end $$;
