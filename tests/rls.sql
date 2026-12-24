-- Dedicated ephemeral PostgreSQL cluster only. No Supabase connection or credentials.
\set ON_ERROR_STOP on
do $$ begin
  if current_database() <> 'asc_disposable_test' then raise exception 'Use isolated test database'; end if;
end $$;
create role anon;
create role authenticated;
create schema storage;
create table public.events(id int primary key, label text);
create table public.articles(id int primary key, label text);
create table storage.objects(id int primary key, label text, bucket_id text not null default 'event-images');
grant usage on schema storage to anon, authenticated;
grant select on events, articles, storage.objects to anon;
grant select, insert, update, delete on events, articles, storage.objects to authenticated;
create function public.is_host() returns boolean language sql stable as $$
  select nullif(current_setting('fixture.host',true),'')::boolean
$$;
alter table public.events enable row level security;
create policy fixture_read on public.events for select to anon, authenticated using (true);
create policy fixture_write on public.events for all to authenticated using (true) with check (true);
insert into public.events(id,label) values(1,'synthetic');
alter table public.articles enable row level security;
create policy fixture_read on public.articles for select to anon, authenticated using (true);
create policy fixture_write on public.articles for all to authenticated using (true) with check (true);
insert into public.articles(id,label) values(1,'synthetic');
alter table storage.objects enable row level security;
create policy fixture_read on storage.objects for select to anon, authenticated using (true);
create policy fixture_write on storage.objects for all to authenticated using (true) with check (true);
insert into storage.objects(id,label) values(1,'synthetic');
\ir ../supabase_host_guards.sql

create function public.check_access(expected boolean) returns void language plpgsql security invoker as $$
declare target regclass;
begin
  foreach target in array array['public.events'::regclass,'public.articles'::regclass,'storage.objects'::regclass] loop
    declare n integer;
    begin
      execute format('select count(*) from %s where id=1',target) into n;
      if n <> 1 then raise exception 'read failed on %',target; end if;
      begin
        execute format('insert into %s(id,label) values(2,''sample'')',target);
        if not expected then raise exception 'unexpected insert on %',target; end if;
      exception when insufficient_privilege then if expected then raise; end if;
      end;
      begin
        execute format('update %s set label=''changed'' where id=1',target);
        get diagnostics n = row_count;
        if n <> expected::integer then raise exception 'update mismatch on %',target; end if;
      exception when insufficient_privilege then if expected then raise; end if;
      end;
      begin
        execute format('delete from %s where id=$1',target) using case when expected then 2 else 1 end;
        get diagnostics n = row_count;
        if n <> expected::integer then raise exception 'delete mismatch on %',target; end if;
      exception when insufficient_privilege then if expected then raise; end if;
      end;
    end;
  end loop;
end $$;

set role anon;
select check_access(false);
reset role;
set role authenticated;
select check_access(false);
set fixture.host = 'false';
select check_access(false);
insert into storage.objects values(3,'other fixture','other');
do $$ begin
  begin
    update storage.objects set bucket_id='event-images' where id=3;
    raise exception 'unexpected bucket change';
  exception when insufficient_privilege then null;
  end;
end $$;
set fixture.host = 'true';
select check_access(true);
reset role;
