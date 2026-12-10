-- Run after the foundation migration in a disposable local Supabase database.
-- The fixture uses three synthetic users and rolls back all data.
begin;
insert into auth.users (id) values
  ('00000000-0000-4000-8000-000000000001'),
  ('00000000-0000-4000-8000-000000000002'),
  ('00000000-0000-4000-8000-000000000003');

insert into public.profiles (user_id, username, display_name) values
  ('00000000-0000-4000-8000-000000000001', 'test_one', 'One'),
  ('00000000-0000-4000-8000-000000000002', 'test_two', 'Two');
insert into public.activities (id, user_id, started_at, ended_at, accepted_distance_m, status)
  select user_id, user_id, now(), now(), 0, 'accepted' from public.profiles;
insert into public.explored_cells (user_id, h3_cell, source)
  select user_id, 'fixture-cell', 'starter' from public.profiles;
insert into public.badges values ('fixture_badge', 'Fixture', 'Fixture', '{}');
insert into public.user_badges (user_id, badge_code)
  select user_id, 'fixture_badge' from public.profiles;
insert into public.friendships (user_low, user_high, requester)
  select user_id, '00000000-0000-4000-8000-000000000003', user_id from public.profiles;

do $$
declare
  relation text;
  operation text;
begin
  foreach relation in array array['profiles', 'activities', 'explored_cells', 'badges', 'user_badges', 'friendships'] loop
    if has_table_privilege('anon', 'public.' || relation, 'SELECT') then
      raise exception 'Anonymous access on %', relation;
    end if;
    foreach operation in array array['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE'] loop
      if has_table_privilege('anon', 'public.' || relation, operation)
         or has_table_privilege('authenticated', 'public.' || relation, operation) then
        raise exception 'Client % access on %', operation, relation;
      end if;
    end loop;
  end loop;
end $$;

set local role authenticated;
do $$
declare
  actor uuid;
  relation text;
  owners uuid[];
begin
  foreach actor in array array[
    '00000000-0000-4000-8000-000000000001'::uuid,
    '00000000-0000-4000-8000-000000000002'::uuid
  ] loop
    perform set_config('request.jwt.claim.sub', actor::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', actor)::text, true);
    foreach relation in array array['profiles', 'activities', 'explored_cells', 'user_badges'] loop
      execute format('select array_agg(user_id) from public.%I', relation) into owners;
      if owners is distinct from array[actor] then
        raise exception 'Wrong owner visibility on %', relation;
      end if;
    end loop;
    if (select array_agg(requester) from public.friendships) is distinct from array[actor] then
      raise exception 'Wrong friendship visibility';
    end if;
    if not exists (select from public.badges where code = 'fixture_badge') then
      raise exception 'Badge catalog unreadable';
    end if;
  end loop;
end $$;
rollback;
