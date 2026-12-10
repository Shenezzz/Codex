
-- Run after all migrations. Test accounts and activity fixtures roll back.
begin;
set local time zone 'America/Los_Angeles';

insert into auth.users(id, email, created_at) values
 ('00000000-0000-4000-8000-000000000201', 'one@example.invalid', '2025-01-01T10:00:00Z'),
 ('00000000-0000-4000-8000-000000000202', 'two@example.invalid', '2025-01-02T10:00:00Z'),
 ('00000000-0000-4000-8000-000000000203', 'three@example.invalid', '2025-01-03T10:00:00Z');
insert into public.profiles(user_id, username, display_name) values
 ('00000000-0000-4000-8000-000000000202', 'existing_name', 'Existing');
insert into public.friendships(user_low,user_high,requester,status) values
 ('00000000-0000-4000-8000-000000000201', '00000000-0000-4000-8000-000000000202',
   '00000000-0000-4000-8000-000000000202', 'accepted'),
 ('00000000-0000-4000-8000-000000000201', '00000000-0000-4000-8000-000000000203',
   '00000000-0000-4000-8000-000000000203', 'pending');
insert into public.badges
select 'profile_test_' || i, 'Badge ' || i, 'Fixture', '{}' from generate_series(1, 5) i;
insert into public.user_badges(user_id, badge_code)
select '00000000-0000-4000-8000-000000000201', 'profile_test_' || i from generate_series(1, 4) i;

do $$
declare
  player uuid := '00000000-0000-4000-8000-000000000201';
  midnight timestamptz := (date_trunc('day', now() at time zone 'UTC') - interval '1 day') at time zone 'UTC';
  cells jsonb := (select jsonb_agg(jsonb_build_object('cell', 'visited_' || i, 'area', i))
    from generate_series(1,9) i);
begin
  perform public.initialize_exploration(player, 11,
    array['starter_fixture','visited_1','visited_10'], array['starter_fixture']);
  perform public.commit_exploration(player, '00000000-0000-4000-8000-000000000211',
    'first', midnight - interval '5 min', midnight - interval '1 sec', 800, cells, 30000);
  perform public.commit_exploration(player, '00000000-0000-4000-8000-000000000211',
    'first', midnight - interval '5 min', midnight - interval '1 sec', 800, cells, 30000);
  perform public.commit_exploration(player, '00000000-0000-4000-8000-000000000212',
    'second', midnight - interval '1 sec', midnight + interval '50 sec', 1250,
    '[{"cell":"visited_1","area":1}]', 42000);
  insert into public.activities(id, user_id, started_at, ended_at, accepted_distance_m, status)
    values ('00000000-0000-4000-8000-000000000213', player, now(), now(), 9000, 'rejected');
end $$;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000201', true);
do $$
declare
  snapshot jsonb := public.player_profile();
  totals jsonb := snapshot->'totals';
  days jsonb := snapshot->'calendar';
  first_page jsonb := public.profile_activity_page(null, null, 1);
  cursor_row jsonb := first_page->0;
  second_page jsonb := public.profile_activity_page((cursor_row->>'ended_at')::timestamptz, (cursor_row->>'id')::uuid, 1);
begin
  if snapshot->'profile'->>'visibility' <> 'private'
    or (snapshot->'profile'->>'created_at')::timestamptz <> '2025-01-01T10:00:00Z'
    or snapshot->'profile'->>'equipped_title' <> 'novice'
    or jsonb_array_length(snapshot->'titles') <> 10
    or (snapshot->'titles'->1->>'unlocked')::boolean
    or snapshot->'titles'->9->>'required_cells' <> '5000' then
    raise exception 'Wrong profile defaults or title progression (starter cells must be excluded)';
  end if;
  if not totals @> '{"visited":9,"area":45,"localVisited":1,"localSize":3,"distance":2050,
    "sessions":2,"active_days":2,"duration_ms":72000,"longest_ms":42000,"achievements":4,"new_this_week":9}' then
    raise exception 'Wrong confirmed totals %', totals;
  end if;
  if jsonb_array_length(days) <> 2 or (days->1->>'day')::date - (days->0->>'day')::date <> 1
    or not (days->0 @> '{"distance":800,"duration_ms":30000,"sessions":1,"new_cells":9}')
    or not (days->1 @> '{"distance":1250,"duration_ms":42000,"sessions":1,"new_cells":0}') then
    raise exception 'Incorrect UTC boundary or daily values %', days;
  end if;
  if jsonb_array_length(first_page) <> 1 or jsonb_array_length(second_page) <> 1
    or cursor_row->>'id' = second_page->0->>'id'
    or not (second_page->0 @> '{"new_cells":9,"new_area":45,"status":"accepted"}')
    or cursor_row ? 'exploration_result' then
    raise exception 'Incorrect paginated activity summaries';
  end if;
  if not public.profile_username_available('available_name')
    or public.profile_username_available('UPPERCASE') or public.profile_username_available('existing_name') then
    raise exception 'Username availability checks are wrong';
  end if;
  begin
    perform public.update_player_profile('One','UPPERCASE','','compass','novice','{}');
    raise exception 'Accepted invalid username';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.update_player_profile('One','existing_name','','compass','novice','{}');
    raise exception 'Allowed duplicate username';
  exception when unique_violation then null; end;
  begin
    perform public.update_player_profile('One','new_name','','compass','scout','{}');
    raise exception 'Equipped locked title';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.update_player_profile('One','new_name','','external-url','novice','{}');
    raise exception 'Accepted unknown avatar';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.update_player_profile('One','new_name','','compass','novice',array['profile_test_5']);
    raise exception 'Featured unearned badge';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.update_player_profile('One','new_name','','compass','novice',
      array['profile_test_1','profile_test_2','profile_test_3','profile_test_4']);
    raise exception 'Featured more than three badges';
  exception when invalid_parameter_value then null; end;
  begin
    update public.profiles set display_name = 'Tampered' where username = 'existing_name';
    raise exception 'Client has direct write access';
  exception when insufficient_privilege then null; end;
  begin
    update public.activities set accepted_distance_m = 999;
    raise exception 'Client can modify confirmed walking distance';
  exception when insufficient_privilege then null; end;
  perform public.update_player_profile('  Ridge Runner  ','new_name','Hello','forest','novice',
    array['profile_test_3','profile_test_1','profile_test_2']);
  snapshot := public.player_profile();
  if not (snapshot->'profile' @> '{"username":"new_name","display_name":"Ridge Runner","biography":"Hello","avatar":"forest"}')
    or snapshot->'featured'->0->>'code' <> 'profile_test_3' or jsonb_array_length(snapshot->'featured') <> 3
    or public.export_player_data()->'account'->>'email' <> 'one@example.invalid' then
    raise exception 'Identity, export or featured badges failed';
  end if;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000202', true);
do $$
begin
  if public.friend_player_profile('00000000-0000-4000-8000-000000000201') is not null
    or (select count(id) from public.activities) <> 0 or public.profile_activity_page() <> '[]'
    or public.player_profile()->'calendar' <> '[]' then
    raise exception 'Private activity or profile visible to another user';
  end if;
end $$;

reset role;
insert into public.explored_cells(user_id,h3_cell,source,visited_at,area_m2)
values ('00000000-0000-4000-8000-000000000201','visited_10','visited',now(),11);
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000201', true);
do $$
declare snapshot jsonb := public.player_profile();
begin
  if not (snapshot->'titles'->1->>'unlocked')::boolean or (snapshot->'titles'->2->>'unlocked')::boolean then
    raise exception 'Scout failed to unlock at its exact threshold';
  end if;
  perform public.update_player_profile('Ridge Runner','new_name','Hello','forest','scout','{}');
  perform public.update_profile_preferences('dark',true,'mi','friends',true,false,true);
  snapshot := public.player_profile();
  if not (snapshot->'profile' @> '{"equipped_title":"scout","theme":"dark","reduced_motion":true,
      "distance_units":"mi","visibility":"friends","share_statistics":true,"share_achievements":false,"share_history":true}')
    or snapshot->'featured' <> '[]' then
    raise exception 'Title, preferences or featured removal did not persist';
  end if;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000202', true);
do $$
declare shared jsonb := public.friend_player_profile('00000000-0000-4000-8000-000000000201');
begin
  if shared is null or shared->>'title' <> 'Scout' or shared ? 'achievements'
    or not (shared->'statistics' @> '{"distance":2050,"cells":10}')
    or shared->'recent'->0 ?| array['id','ended_at','exploration_result','h3_cell']
    or not shared->'recent'->0 ? 'day' or shared::text like '%starter_fixture%' then
    raise exception 'Friend-facing projection did not enforce privacy %', shared;
  end if;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000203', true);
do $$
begin
  if public.friend_player_profile('00000000-0000-4000-8000-000000000201') is not null then
    raise exception 'Pending friendship could read profile';
  end if;
  if has_function_privilege('anon', 'public.export_player_data()', 'EXECUTE')
    or has_function_privilege('authenticated','public.exploration_totals_for(uuid)','EXECUTE') then
    raise exception 'Private function exposed to client';
  end if;
end $$;

reset role;
do $$
declare
  test_user uuid := '00000000-0000-4000-8000-000000000203';
  minimums integer[] := array[0,10,25,50,100,250,500,1000,2500,5000];
  threshold integer;
  inserted integer := 0;
  tested_title jsonb;
begin
  for position in 2..cardinality(minimums) loop
    threshold := minimums[position];
    insert into public.explored_cells(user_id,h3_cell,source,visited_at,area_m2)
      select test_user, 'boundary_' || cell, 'visited', now(), 1
      from generate_series(inserted + 1, threshold - 1) cell;
    tested_title := public.player_profile()->'titles'->(position - 1);
    if (tested_title->>'required_cells')::integer <> threshold or (tested_title->>'unlocked')::boolean then
      raise exception 'Wrong threshold or early unlock for %', tested_title;
    end if;
    insert into public.explored_cells(user_id,h3_cell,source,visited_at,area_m2)
      values (test_user, 'boundary_' || threshold, 'visited', now(), 1);
    tested_title := public.player_profile()->'titles'->(position - 1);
    if not (tested_title->>'unlocked')::boolean then
      raise exception 'Title stayed locked at its boundary %', tested_title;
    end if;
    inserted := threshold;
  end loop;
end $$;

insert into public.activities(id,user_id,started_at,ended_at,accepted_distance_m,status)
  values ('00000000-0000-4000-8000-000000000214','00000000-0000-4000-8000-000000000203',
    now() - interval '1 min',now(),50,'accepted');
do $$
declare snapshot jsonb := public.player_profile();
begin
  if snapshot->'totals'->>'duration_ms' is not null or snapshot->'totals'->>'longest_ms' is not null
    or snapshot->'recent'->0->>'new_cells' is not null then
    raise exception 'Unavailable legacy statistics were filled in';
  end if;
end $$;

delete from auth.users where id = '00000000-0000-4000-8000-000000000201';
do $$
declare deleted uuid := '00000000-0000-4000-8000-000000000201';
begin
  if exists (select 1 from public.profiles where user_id = deleted)
    or exists (select 1 from public.activities where user_id = deleted)
    or exists (select 1 from public.explored_cells where user_id = deleted)
    or exists (select 1 from public.user_badges where user_id = deleted) then
    raise exception 'Account deletion left owned data behind';
  end if;
end $$;

rollback;
