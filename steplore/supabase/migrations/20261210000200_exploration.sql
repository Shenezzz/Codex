begin;

create table public.exploration_regions (
  user_id uuid primary key references auth.users on delete cascade,
  resolution integer not null check (resolution between 9 and 13),
  version integer not null default 1,
  center_cell text not null,
  cells text[] not null check (cardinality(cells) between 1 and 331)
);
alter table public.exploration_regions enable row level security;
revoke all on public.exploration_regions from public, anon, authenticated;
grant select on public.exploration_regions to authenticated, service_role;
create policy own_region on public.exploration_regions for select to authenticated
  using (user_id = (select auth.uid()));

alter table public.explored_cells add column area_m2 double precision not null default 0;
alter table public.activities add column submission_hash text, add column exploration_result jsonb;
-- The client reads only the activity's original public columns.
revoke select on public.activities from authenticated;
grant select (id, user_id, started_at, ended_at, accepted_distance_m, status, created_at)
  on public.activities to authenticated;
grant select (id, user_id, submission_hash, exploration_result)
  on public.activities to service_role;

create function public.exploration_totals()
returns jsonb language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'visited', count(*),
    'area', coalesce(sum(c.area_m2), 0),
    'localVisited', count(*) filter (where c.h3_cell = any(r.cells)),
    'localSize', coalesce((select cardinality(cells) from public.exploration_regions
      where user_id = (select auth.uid())), 0),
    'distance', coalesce((select sum(accepted_distance_m) from public.activities
      where user_id = (select auth.uid()) and status = 'accepted'), 0)
  )
  from public.explored_cells c
  left join public.exploration_regions r using (user_id)
  where c.user_id = (select auth.uid()) and c.source = 'visited';
$$;
revoke all on function public.exploration_totals() from public, anon;
grant execute on function public.exploration_totals() to authenticated;

create function public.initialize_exploration(
  player uuid, grid_resolution integer, local_cells text[], starter_cells text[]
) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(player::text, 0));
  insert into public.exploration_regions(user_id, resolution, cells, center_cell)
    values(player, grid_resolution, local_cells, starter_cells[1]) on conflict do nothing;
  if found then
    insert into public.explored_cells(user_id, h3_cell, source)
      select player, cell, 'starter' from unnest(starter_cells) cell
      on conflict do nothing;
  end if;
end;
$$;
revoke all on function public.initialize_exploration(uuid, integer, text[], text[])
  from public, anon, authenticated;
grant execute on function public.initialize_exploration(uuid, integer, text[], text[])
  to service_role;

create function public.commit_exploration(
  player uuid, activity uuid, fingerprint text, started timestamptz,
  ended timestamptz, distance_m double precision, discoveries jsonb
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  prior public.activities%rowtype;
  receipt jsonb;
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
    'newArea', coalesce(sum(area_m2), 0))
  into receipt from newly_visited;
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
