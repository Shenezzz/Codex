begin;

alter table public.badges
  add column category text,
  add column rarity text check (rarity in ('common','uncommon','rare','epic','legendary')),
  add column icon_key text,
  add column rule text,
  add column threshold numeric check (threshold > 0),
  add column display_order integer,
  add column enabled boolean not null default false,
  add column hidden boolean not null default false;
alter table public.user_badges
  add column activity_id uuid references public.activities(id) on delete set null;

insert into public.badges (code,title,description,category,rarity,icon_key,rule,threshold,display_order,enabled,hidden,threshold_definition)
select code,title,description,category,rarity,icon_key,rule,threshold,display_order,enabled,hidden,
  jsonb_build_object('rule',rule,'threshold',threshold)
from (values
('first-discovery', 'First Discovery', 'Discover your first map cell on confirmed walks.', 'exploration', 'common', 'compass', 'cells', 1, 1, true, false),
  ('curious-traveller', 'Curious Traveller', 'Discover 10 unique map cells on confirmed walks.', 'exploration', 'common', 'search', 'cells', 10, 2, true, false),
  ('trailblazer', 'Trailblazer', 'Discover 25 unique map cells on confirmed walks.', 'exploration', 'uncommon', 'steps', 'cells', 25, 3, true, false),
  ('pathfinder', 'Pathfinder', 'Discover 50 unique map cells on confirmed walks.', 'exploration', 'rare', 'fork', 'cells', 50, 4, true, false),
  ('cartographer', 'Cartographer', 'Discover 100 unique map cells on confirmed walks.', 'exploration', 'epic', 'map', 'cells', 100, 5, true, false),
  ('world-seeker', 'World Seeker', 'Discover 250 unique map cells on confirmed walks.', 'exploration', 'legendary', 'globe', 'cells', 250, 6, true, false),
  ('first-steps', 'First Steps', 'Walk 100 m in total on confirmed walks.', 'distance', 'common', 'shoe', 'distance', 100, 7, true, false),
  ('wanderer', 'Wanderer', 'Walk 1 km in total on confirmed walks.', 'distance', 'common', 'walk', 'distance', 1000, 8, true, false),
  ('long-road', 'Long Road', 'Walk 5 km in total on confirmed walks.', 'distance', 'uncommon', 'road', 'distance', 5000, 9, true, false),
  ('voyager', 'Voyager', 'Walk 10 km in total on confirmed walks.', 'distance', 'rare', 'mountain', 'distance', 10000, 10, true, false),
  ('journey-beyond', 'Journey Beyond', 'Walk 25 km in total on confirmed walks.', 'distance', 'epic', 'sunrise', 'distance', 25000, 11, true, false),
  ('endless-horizon', 'Endless Horizon', 'Walk 50 km in total on confirmed walks.', 'distance', 'legendary', 'horizon', 'distance', 50000, 12, true, false),
  ('new-beginning', 'New Beginning', 'Complete 1 confirmed walking session.', 'consistency', 'common', 'seed', 'activities', 1, 13, true, false),
  ('back-for-more', 'Back for More', 'Complete 3 confirmed walking sessions.', 'consistency', 'common', 'return', 'activities', 3, 14, true, false),
  ('regular-explorer', 'Regular Explorer', 'Complete 10 confirmed walking sessions.', 'consistency', 'uncommon', 'calendar', 'activities', 10, 15, true, false),
  ('walking-habit', 'Walking Habit', 'Complete walks on 7 different UTC dates.', 'consistency', 'rare', 'event', 'days', 7, 16, true, false),
  ('dedicated-traveller', 'Dedicated Traveller', 'Complete walks on 15 different UTC dates.', 'consistency', 'epic', 'clock', 'days', 15, 17, true, false),
  ('lifetime-explorer', 'Lifetime Explorer', 'Complete walks on 30 different UTC dates.', 'consistency', 'legendary', 'infinity', 'days', 30, 18, true, false),
  ('neighbourhood-scout', 'Neighbourhood Scout', 'Explore 10% of the eligible starting region.', 'regional', 'common', 'home', 'coverage', 10, 19, false, false),
  ('local-wanderer', 'Local Wanderer', 'Explore 25% of the eligible starting region.', 'regional', 'uncommon', 'park', 'coverage', 25, 20, false, false),
  ('regional-pathfinder', 'Regional Pathfinder', 'Explore 50% of the eligible starting region.', 'regional', 'rare', 'sign', 'coverage', 50, 21, false, false),
  ('local-legend', 'Local Legend', 'Explore 75% of the eligible starting region.', 'regional', 'epic', 'castle', 'coverage', 75, 22, false, false),
  ('master-cartographer', 'Master Cartographer', 'Explore 100% of the eligible starting region.', 'regional', 'legendary', 'layers', 'coverage', 100, 23, false, false),
  ('into-the-unknown', 'Into the Unknown', 'Discover 5 new map cells in one confirmed walk.', 'adventure', 'uncommon', 'forest', 'session_cells', 5, 24, true, false),
  ('uncharted-journey', 'Uncharted Journey', 'Discover 15 new map cells in one confirmed walk.', 'adventure', 'rare', 'flag', 'session_cells', 15, 25, true, false),
  ('beyond-familiar-ground', 'Beyond Familiar Ground', 'Discover your first cell outside your starting region.', 'adventure', 'rare', 'boundary', 'outside', 1, 26, true, false),
  ('expedition-complete', 'Expedition Complete', 'Discover new cells in 3 defined regions.', 'adventure', 'epic', 'regions', 'regions', 3, 27, false, false),
  ('familiar-footsteps', 'Familiar Footsteps', 'Revisit 5 cells you explored on an earlier walk in one confirmed session.', 'special', 'uncommon', 'revisit', 'revisits', 5, 28, true, false),
  ('the-comeback', 'The Comeback', 'Complete a walk after 7 full inactive UTC dates.', 'special', 'rare', 'renew', 'absence', 7, 29, true, true),
  ('lorekeeper', 'Lorekeeper', 'Earn 20 other StepLore badges.', 'special', 'legendary', 'book', 'badges', 20, 30, true, false)
) as catalog(code,title,description,category,rarity,icon_key,rule,threshold,display_order,enabled,hidden)
on conflict (code) do update set
  title = excluded.title, description = excluded.description,
  category = excluded.category, rarity = excluded.rarity, icon_key = excluded.icon_key,
  rule = excluded.rule, threshold = excluded.threshold, display_order = excluded.display_order,
  enabled = excluded.enabled, hidden = excluded.hidden, threshold_definition = excluded.threshold_definition;

create function public.badge_metrics(player uuid)
returns jsonb language sql stable set search_path = '' as $$
  with walks as (
    select a.accepted_distance_m, a.exploration_result, (a.started_at at time zone 'UTC')::date as day
    from public.activities a where a.user_id = player and a.status = 'accepted'
  ), dates as (
    select day, lag(day) over (order by day) as previous
    from (select distinct day from walks) as days
  ), region as (
    select cells from public.exploration_regions where user_id = player
  ), earned_cells as (
    select h3_cell from public.explored_cells where user_id = player and source = 'visited'
  )
  select jsonb_build_object(
    'distance', coalesce(sum(accepted_distance_m), 0),
    'activities', count(*),
    'days', (select count(*) from dates),
    'absence', coalesce((select max(day - previous - 1) from dates), 0),
    'cells', (select count(*) from earned_cells),
    'outside', (select count(*) from earned_cells cross join region where not (h3_cell = any(region.cells))),
    'session_cells', coalesce(max(case when jsonb_typeof(exploration_result->'newCells') = 'array'
        then jsonb_array_length(exploration_result->'newCells') end), 0),
    'revisits', max((exploration_result->>'revisited')::integer)
  ) from walks;
$$;
revoke all on function public.badge_metrics(uuid) from public, anon, authenticated;

create function public.evaluate_badges(player uuid, triggering_activity uuid)
returns text[] language plpgsql set search_path = '' as $$
declare
  metrics jsonb;
  awarded text[];
  meta text[];
begin
  perform pg_advisory_xact_lock(hashtextextended(player::text, 0));
  metrics := public.badge_metrics(player);
  with earned as (
    insert into public.user_badges (user_id, badge_code, activity_id)
    select player, b.code, triggering_activity
    from public.badges b
    where b.enabled and b.rule <> 'badges'
      and (metrics->>b.rule)::numeric >= b.threshold
    on conflict (user_id, badge_code) do nothing
    returning badge_code
  ) select coalesce(array_agg(badge_code order by badge_code), '{}') into awarded from earned;

  with earned as (
    insert into public.user_badges (user_id, badge_code, activity_id)
    select player, b.code, triggering_activity
    from public.badges b
    where b.enabled and b.rule = 'badges'
      and b.threshold <= (
        select count(*) from public.user_badges ub join public.badges catalog on catalog.code = ub.badge_code
        where ub.user_id = player and catalog.rule <> 'badges'
      )
    on conflict (user_id, badge_code) do nothing
    returning badge_code
  ) select coalesce(array_agg(badge_code order by badge_code), '{}') into meta from earned;
  return awarded || meta;
end;
$$;
revoke all on function public.evaluate_badges(uuid, uuid) from public, anon, authenticated;

-- The only client operation derives identity and progress within the database.
create function public.badge_collection() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  player uuid := auth.uid();
  metrics jsonb;
  awarded text[];
begin
  if player is null then
    raise sqlstate 'PT401' using message = 'Sign in required';
  end if;
  awarded := public.evaluate_badges(player, null);
  metrics := public.badge_metrics(player) || jsonb_build_object(
    'badges', (select count(*) from public.user_badges ub join public.badges b on b.code = ub.badge_code
      where ub.user_id = player and b.rule <> 'badges')
  );
  return jsonb_build_object('awarded', awarded, 'badges', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'code', b.code, 'title', case when b.hidden and u.earned_at is null then 'Hidden achievement' else b.title end,
      'description', case when b.hidden and u.earned_at is null then 'Its requirements are hidden until you earn it.' else b.description end,
      'category', b.category, 'rarity', case when b.hidden and u.earned_at is null then 'common' else b.rarity end,
      'icon', case when b.hidden and u.earned_at is null then 'hidden' else b.icon_key end,
      'rule', case when b.hidden and u.earned_at is null then null else b.rule end,
      'threshold', case when b.hidden and u.earned_at is null then null else b.threshold end,
      'progress', case when b.enabled and (not b.hidden or u.earned_at is not null) then metrics->b.rule end,
      'enabled', b.enabled, 'earnedAt', u.earned_at, 'activityId', u.activity_id
    ) order by b.display_order), '[]'::jsonb)
    from public.badges b left join public.user_badges u on u.badge_code = b.code and u.user_id = player
    where b.display_order is not null
  ));
end;
$$;
revoke all on function public.badge_collection() from public, anon, authenticated;
grant execute on function public.badge_collection() to authenticated;

-- Badge evaluation and its receipt are part of the existing walk transaction.
create or replace function public.commit_exploration(
  player uuid, activity uuid, fingerprint text, started timestamptz,
  ended timestamptz, distance_m double precision, discoveries jsonb
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  prior public.activities%rowtype;
  receipt jsonb;
  revisited integer;
begin
  perform pg_advisory_xact_lock(hashtextextended(player::text, 0));
  select * into prior from public.activities where id = activity;
  if found then
    if prior.user_id <> player or prior.submission_hash is distinct from fingerprint then
      raise sqlstate 'PT409' using message = 'Activity already exists';
    end if;
    return prior.exploration_result;
  end if;
  if (select count(*) from public.activities where user_id = player
      and created_at > now() - interval '1 hour') >= 30 then
    raise sqlstate 'PT429' using message = 'Activity rate limit reached';
  end if;
  if exists (select 1 from public.activities where user_id = player
      and started_at < ended and ended_at > started) then
    raise sqlstate 'PT409' using message = 'Activity overlaps a recorded walk';
  end if;

  insert into public.activities(id, user_id, started_at, ended_at,
    accepted_distance_m, status, submission_hash)
  values(activity, player, started, ended, distance_m, 'accepted', fingerprint);

  select count(distinct c.h3_cell) into revisited
  from public.explored_cells c join jsonb_to_recordset(discoveries) as item(cell text) on item.cell = c.h3_cell
  where c.user_id = player and c.source = 'visited' and (
    c.visited_at < started or exists (
      select 1 from public.activities earlier where earlier.user_id = player
        and earlier.status = 'accepted' and earlier.ended_at <= started
        and earlier.exploration_result->'newCells' ? c.h3_cell
    )
  );

  with newly_visited as (
    insert into public.explored_cells(user_id, h3_cell, source, visited_at, area_m2)
      select player, item.cell, 'visited', now(), item.area
      from jsonb_to_recordset(discoveries) as item(cell text, area double precision)
    on conflict (user_id, h3_cell) do update
      set source = 'visited', visited_at = excluded.visited_at, area_m2 = excluded.area_m2
      where explored_cells.source = 'starter'
    returning h3_cell, area_m2
  )
  select jsonb_build_object('distance', distance_m, 'newCells',
    coalesce(jsonb_agg(h3_cell order by h3_cell), '[]'::jsonb),
    'newArea', coalesce(sum(area_m2), 0), 'revisited', revisited)
  into receipt from newly_visited;
  update public.activities set exploration_result = receipt where id = activity;
  receipt := receipt || jsonb_build_object('awardedBadges', public.evaluate_badges(player, activity));
  update public.activities set exploration_result = receipt where id = activity;
  return receipt;
exception when unique_violation then
  raise sqlstate 'PT409' using message = 'Activity already exists';
end;
$$;
revoke all on function public.commit_exploration(uuid, uuid, text, timestamptz,
  timestamptz, double precision, jsonb) from public, anon, authenticated;
grant execute on function public.commit_exploration(uuid, uuid, text, timestamptz,
  timestamptz, double precision, jsonb) to service_role;

commit;
