\set ON_ERROR_STOP on
-- Isolated temporary cluster only, after tests/rls.sql.
do $$ begin if current_database() <> 'asc_disposable_test' then raise exception 'test database only'; end if; end $$;
create schema auth;
create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,invited_at timestamptz,deleted_at timestamptz,is_anonymous boolean default false,banned_until timestamptz);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('fixture.uid',true),'')::uuid $$;
insert into auth.users(id,email,email_confirmed_at,invited_at) values
('00000000-0000-4000-8000-000000000001','owner@example.invalid',now(),null),
('00000000-0000-4000-8000-000000000002','editor@example.invalid',null,now());
\ir team-fixture.sql
set role authenticated;
set fixture.uid='00000000-0000-4000-8000-000000000001';
do $$ begin
 if not asc_owner() or not is_host() then raise exception 'missing owner'; end if;
 if not asc_grant('editor@example.invalid') then raise exception 'not granted'; end if;
 if (select count(*) from asc_hosts())<>1 then raise exception 'list'; end if;
 begin perform asc_revoke('00000000-0000-4000-8000-000000000001'); raise exception 'removed owner'; exception when insufficient_privilege then null; end;
end $$;
set fixture.uid='00000000-0000-4000-8000-000000000002';
do $$ begin if is_host() then raise exception 'pending'; end if; end $$;
reset role;
update auth.users set email_confirmed_at=now() where email='editor@example.invalid';
set role authenticated;
do $$ begin
 if asc_owner() or not is_host() then raise exception 'editor'; end if;
 begin perform asc_grant('owner@example.invalid'); raise exception 'can grant'; exception when insufficient_privilege then null; end;
 begin perform asc_revoke('00000000-0000-4000-8000-000000000002'); raise exception 'can revoke'; exception when insufficient_privilege then null; end;
 begin perform * from asc_hosts(); raise exception 'can list'; exception when insufficient_privilege then null; end;
end $$;
set fixture.uid='00000000-0000-4000-8000-000000000001';
select asc_revoke('00000000-0000-4000-8000-000000000002');
set fixture.uid='00000000-0000-4000-8000-000000000002';
do $$ begin if is_host() then raise exception 'revoked'; end if; end $$;
reset role;
set role anon;
do $$ begin
 begin perform * from asc_hosts(); raise exception 'anon list'; exception when insufficient_privilege then null; end;
end $$;
