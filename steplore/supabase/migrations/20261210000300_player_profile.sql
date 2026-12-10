begin;

create table public.explorer_titles (
  code text primary key,
  label text not null,
  required_cells integer not null unique check (required_cells >= 0)
);
insert into public.explorer_titles values
  ('novice', 'Novice', 0), ('scout', 'Scout', 10),
  ('wanderer', 'Wanderer', 25), ('pathfinder', 'Pathfinder', 50),
  ('adventurer', 'Adventurer', 100), ('cartographer', 'Cartographer', 250),
  ('pioneer', 'Pioneer', 500), ('world_seeker', 'World Seeker', 1000),
  ('master_explorer', 'Master Explorer', 2500), ('legend', 'Legend', 5000);
alter table public.explorer_titles enable row level security;
revoke all on public.explorer_titles from public, anon, authenticated;

alter table public.profiles
  add column avatar text not null default 'compass'
    check (avatar in ('compass', 'mountain', 'forest', 'camp')),
  add column biography text not null default '' check (length(biography) <= 200),
  add column equipped_title text not null default 'novice' references public.explorer_titles,
  add column theme text not null default 'system' check (theme in ('system', 'light', 'dark')),
  add column reduced_motion boolean not null default false,
  add column distance_units text not null default 'km' check (distance_units in ('km', 'mi')),
  add column visibility text not null default 'private' check (visibility in ('private', 'friends')),
  add column share_statistics boolean not null default false,
  add column share_achievements boolean not null default false,
  add column share_history boolean not null default false;

create table public.profile_featured_badges (
  user_id uuid not null references public.profiles on delete cascade,
  slot integer not null check (slot between 1 and 3),
  badge_code text not null,
  primary key (user_id, slot),
  unique (user_id, badge_code),
  foreign key (user_id, badge_code) references public.user_badges on delete cascade
);
alter table public.profile_featured_badges enable row level security;
revoke all on public.profile_featured_badges from public, anon, authenticated;

alter table public.activities add column active_ms integer
  check (active_ms between 0 and 7215000 and active_ms <= extract(epoch from ended_at - started_at) * 1000);
create index activities_profile_history on public.activities (user_id, ended_at desc, id desc)
  where status = 'accepted';
create index explored_cells_profile_week on public.explored_cells (user_id, visited_at)
  where source = 'visited';

-- Share the existing totals with the privacy-filtered projection. Only the
-- owner RPC and the explicitly authorized friend RPC can call this helper.
create function public.exploration_totals_for(player uuid)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'visited', count(*), 'area', coalesce(sum(c.area_m2), 0),
    'localVisited', count(*) filter (where c.h3_cell = any(r.cells)),
    'localSize', coalesce((select cardinality(cells) from public.exploration_regions
      where user_id = player), 0),
    'distance', coalesce((select sum(accepted_distance_m) from public.activities
      where user_id = player and status = 'accepted'), 0)
  )
  from public.explored_cells c left join public.exploration_regions r using (user_id)
  where c.user_id = player and c.source = 'visited';
$$;
revoke all on function public.exploration_totals_for(uuid) from public, anon, authenticated;

create or replace function public.exploration_totals()
returns jsonb language sql stable security definer set search_path = '' as $$
  select public.exploration_totals_for(auth.uid());
$$;

-- Keep the existing server-only commit API available during rollout. The new
-- overload records the server-validated active time in the same transaction.
create function public.commit_exploration(
  player uuid, activity uuid, fingerprint text, started timestamptz, ended timestamptz,
  distance_m double precision, discoveries jsonb, walk_active_ms integer
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare receipt jsonb;
begin
  if walk_active_ms is null then
    raise sqlstate '22023' using message = 'Active walking time is required';
  end if;
  receipt := public.commit_exploration(player, activity, fingerprint, started, ended, distance_m, discoveries);
  update public.activities set active_ms = walk_active_ms
    where id = activity and user_id = player and active_ms is null;
  return receipt;
end;
$$;
revoke all on function public.commit_exploration(uuid, uuid, text, timestamptz,
  timestamptz, double precision, jsonb, integer) from public, anon, authenticated;
grant execute on function public.commit_exploration(uuid, uuid, text, timestamptz,
  timestamptz, double precision, jsonb, integer) to service_role;

create function public.ensure_player_profile()
returns public.profiles language plpgsql security definer set search_path = '' as $$
declare
  player uuid := auth.uid();
  joined timestamptz;
  profile public.profiles;
  candidate text := 'explorer_' || substr(replace(player::text, '-', ''), 1, 16);
begin
  select created_at into joined from auth.users where id = player;
  if not found then raise sqlstate '42501' using message = 'Sign in required'; end if;
  loop
    select * into profile from public.profiles where user_id = player;
    if found then return profile; end if;
    insert into public.profiles(user_id, username, display_name, created_at)
    values (player, candidate, 'Explorer', coalesce(joined, now()))
    on conflict do nothing returning * into profile;
    if found then return profile; end if;
    candidate := 'explorer_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 16);
  end loop;
end;
$$;

create function public.profile_username_available(candidate text)
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and coalesce(candidate ~ '^[a-z0-9_]{3,32}$', false)
    and not exists (select 1 from public.profiles where username = candidate and user_id <> auth.uid());
$$;

create function public.update_player_profile(
  name text, handle text, bio text, avatar_choice text, title_choice text, featured text[]
) returns void language plpgsql security definer set search_path = '' as $$
declare
  player uuid := auth.uid();
  threshold integer;
begin
  perform public.ensure_player_profile();
  if name is null or length(btrim(name)) not between 1 and 80 or name ~ '[[:cntrl:]]'
    or handle is null or handle !~ '^[a-z0-9_]{3,32}$'
    or bio is null or length(bio) > 200
    or avatar_choice is null or avatar_choice not in ('compass', 'mountain', 'forest', 'camp') then
    raise sqlstate '22023' using message = 'Check your profile details';
  end if;
  select required_cells into threshold from public.explorer_titles where code = title_choice;
  if not found or threshold > (public.exploration_totals()->>'visited')::bigint then
    raise sqlstate '22023' using message = 'That explorer title is locked';
  end if;
  if featured is null or cardinality(featured) > 3 or
    cardinality(featured) <> (select count(distinct code) from unnest(featured) code)
    or exists (
      select 1 from unnest(featured) code
      where not exists (select 1 from public.user_badges b where b.user_id = player and b.badge_code = code)
    ) then
    raise sqlstate '22023' using message = 'Choose up to three distinct earned achievements';
  end if;
  update public.profiles set display_name = btrim(name), username = handle, biography = bio,
    avatar = avatar_choice, equipped_title = title_choice where user_id = player;
  delete from public.profile_featured_badges where user_id = player;
  insert into public.profile_featured_badges(user_id, badge_code, slot)
    select player, code, slot from unnest(featured) with ordinality as pick(code, slot);
end;
$$;

create function public.update_profile_preferences(
  appearance text, motion boolean, units text, privacy text,
  stats_visible boolean, badges_visible boolean, history_visible boolean
) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.ensure_player_profile();
  update public.profiles set theme = appearance, reduced_motion = motion, distance_units = units,
    visibility = privacy, share_statistics = stats_visible, share_achievements = badges_visible,
    share_history = history_visible where user_id = auth.uid();
end;
$$;

-- Receipts already contain exact per-cell H3 areas and the first confirmed
-- visits. Return only a count and area, never the receipt's cell IDs.
create function public.profile_activity_summary(a public.activities)
returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object('id', a.id, 'ended_at', a.ended_at, 'distance', a.accepted_distance_m,
    'active_ms', a.active_ms, 'new_cells', jsonb_array_length(a.exploration_result->'newCells'),
    'new_area', a.exploration_result->'newArea', 'status', a.status);
$$;

create function public.profile_activity_page(before_end timestamptz default null, before_id uuid default null,
  page_size integer default 20)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(public.profile_activity_summary(page.activity)
    order by page.ended_at desc, page.id desc), '[]')
  from (
    select a as activity, a.ended_at, a.id from public.activities a
    where user_id = auth.uid() and status = 'accepted'
      and ((before_end is null and before_id is null) or (ended_at, id) < (before_end, before_id))
    order by ended_at desc, id desc
    limit least(greatest(coalesce(page_size, 20), 1), 51)
  ) page;
$$;

create function public.player_profile()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  profile public.profiles := public.ensure_player_profile();
  today date := (now() at time zone 'UTC')::date;
  week_start timestamptz := date_trunc('week', now() at time zone 'UTC') at time zone 'UTC';
  totals jsonb := public.exploration_totals();
  sessions jsonb;
  calendar jsonb;
begin
  select jsonb_build_object('sessions', count(*), 'active_days', count(distinct (ended_at at time zone 'UTC')::date),
    'duration_ms', case when count(*) = count(active_ms) then coalesce(sum(active_ms), 0) end,
    'longest_ms', case when count(*) = count(active_ms) then coalesce(max(active_ms), 0) end)
  into sessions from public.activities where user_id = profile.user_id and status = 'accepted';

  select coalesce(jsonb_agg(to_jsonb(d) order by d.day), '[]') into calendar from (
    select (ended_at at time zone 'UTC')::date as "day", count(*) sessions, sum(accepted_distance_m) distance,
      case when count(*) = count(active_ms) then sum(active_ms) end duration_ms,
      case when count(*) = count(exploration_result->'newCells')
        then sum(jsonb_array_length(exploration_result->'newCells')) end new_cells
    from public.activities where user_id = profile.user_id and status = 'accepted'
      and ended_at >= ((today - 83)::timestamp at time zone 'UTC')
      and ended_at < ((today + 1)::timestamp at time zone 'UTC')
    group by 1
  ) d;

  return jsonb_build_object(
    'profile', to_jsonb(profile) || jsonb_build_object('created_at',
      coalesce((select created_at from auth.users where id = profile.user_id), profile.created_at)),
    'totals', totals || sessions || jsonb_build_object(
      'new_this_week', (select count(*) from public.explored_cells where user_id = profile.user_id
        and source = 'visited' and visited_at >= week_start),
      'achievements', (select count(*) from public.user_badges where user_id = profile.user_id)),
    'titles', (select jsonb_agg(jsonb_build_object('code', t.code, 'label', t.label,
        'required_cells', t.required_cells, 'unlocked', t.required_cells <= (totals->>'visited')::bigint)
        order by t.required_cells) from public.explorer_titles t),
    'today', today, 'calendar', calendar, 'recent', public.profile_activity_page(null, null, 5),
    'featured', (select coalesce(jsonb_agg(jsonb_build_object('code', b.code, 'title', b.title,
        'description', b.description) order by f.slot), '[]')
      from public.profile_featured_badges f join public.badges b on b.code = f.badge_code
      where f.user_id = profile.user_id),
    'recent_badges', (select coalesce(jsonb_agg(to_jsonb(b) order by b.earned_at desc, b.code), '[]') from (
      select b.code, b.title, b.description, u.earned_at from public.user_badges u
      join public.badges b on b.code = u.badge_code where u.user_id = profile.user_id
      order by u.earned_at desc, b.code limit 5
    ) b)
  );
end;
$$;

-- The base RLS policies remain owner-only. This projection provides a narrow
-- route for accepted friends and omits local geography and the activity IDs.
create function public.friend_player_profile(target uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('username', p.username, 'display_name', p.display_name, 'avatar', p.avatar,
    'biography', p.biography, 'title', t.label, 'created_at', coalesce(u.created_at, p.created_at))
    || case when p.share_statistics then jsonb_build_object('statistics', (
      select jsonb_build_object('distance', totals->'distance', 'cells', totals->'visited')
      from public.exploration_totals_for(target) totals))
      else '{}'::jsonb end
    || case when p.share_achievements then jsonb_build_object('achievements', jsonb_build_object(
      'count', (select count(*) from public.user_badges where user_id = target),
      'featured', (select coalesce(jsonb_agg(b.title order by f.slot), '[]')
        from public.profile_featured_badges f join public.badges b on b.code = f.badge_code where f.user_id = target)))
      else '{}'::jsonb end
    || case when p.share_history then jsonb_build_object('recent', (
      select coalesce(jsonb_agg((public.profile_activity_summary(page.activity) - 'id' - 'ended_at')
        || jsonb_build_object('day', (page.ended_at at time zone 'UTC')::date)
        order by page.ended_at desc, page.id desc), '[]') from (
          select a as activity, a.ended_at, a.id from public.activities a
          where user_id = target and status = 'accepted'
          order by ended_at desc, id desc limit 5
        ) page)) else '{}'::jsonb end
  from public.profiles p join auth.users u on u.id = p.user_id
    join public.explorer_titles t on t.code = p.equipped_title
  where auth.uid() is not null and p.user_id = target and p.visibility = 'friends' and exists (
    select 1 from public.friendships f where f.status = 'accepted'
      and f.user_low = least(auth.uid(), target) and f.user_high = greatest(auth.uid(), target)
  );
$$;

create function public.export_player_data()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare profile public.profiles := public.ensure_player_profile();
begin
  return jsonb_build_object('exported_at', now(), 'profile', to_jsonb(profile),
    'account', (select jsonb_build_object('email', u.email, 'created_at', u.created_at)
      from auth.users u where u.id = profile.user_id),
    'activities', (select coalesce(jsonb_agg(public.profile_activity_summary(a)
      || jsonb_build_object('started_at', a.started_at) order by a.ended_at desc, a.id desc), '[]')
      from public.activities a where a.user_id = profile.user_id),
    'badges', (select coalesce(jsonb_agg(to_jsonb(b) - 'user_id'), '[]')
      from public.user_badges b where b.user_id = profile.user_id),
    'featured', (select coalesce(jsonb_agg(f.badge_code order by f.slot), '[]')
      from public.profile_featured_badges f where f.user_id = profile.user_id),
    'cells', (select coalesce(jsonb_agg(to_jsonb(c) - 'user_id'), '[]')
      from public.explored_cells c where c.user_id = profile.user_id),
    'region', (select to_jsonb(r) - 'user_id' from public.exploration_regions r where r.user_id = profile.user_id),
    'friendships', (select coalesce(jsonb_agg(to_jsonb(f)), '[]') from public.friendships f
      where profile.user_id in (f.user_low, f.user_high)));
end;
$$;

revoke all on function public.ensure_player_profile(), public.profile_activity_summary(public.activities)
  from public, anon, authenticated;
revoke all on function public.player_profile(), public.profile_username_available(text),
  public.update_player_profile(text, text, text, text, text, text[]),
  public.update_profile_preferences(text, boolean, text, text, boolean, boolean, boolean),
  public.profile_activity_page(timestamptz, uuid, integer), public.friend_player_profile(uuid),
  public.export_player_data() from public, anon, authenticated;
grant execute on function public.player_profile(), public.profile_username_available(text),
  public.update_player_profile(text, text, text, text, text, text[]),
  public.update_profile_preferences(text, boolean, text, text, boolean, boolean, boolean),
  public.profile_activity_page(timestamptz, uuid, integer), public.friend_player_profile(uuid),
  public.export_player_data() to authenticated;

commit;
