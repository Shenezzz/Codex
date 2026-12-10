begin;

create table public.profiles (
  user_id uuid primary key references auth.users on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,32}$'),
  display_name text not null check (length(trim(display_name)) between 1 and 80),
  created_at timestamptz not null default now()
);

create table public.activities (
  id uuid primary key,
  user_id uuid not null references auth.users on delete cascade,
  started_at timestamptz not null,
  ended_at timestamptz not null check (ended_at >= started_at),
  accepted_distance_m double precision not null
    check (accepted_distance_m >= 0 and accepted_distance_m < 'Infinity'::float8),
  status text not null check (status in ('accepted', 'flagged', 'rejected')),
  created_at timestamptz not null default now()
);
create index activities_user_created on public.activities (user_id, created_at desc);

create table public.explored_cells (
  user_id uuid not null references auth.users on delete cascade,
  h3_cell text not null,
  source text not null check (source in ('starter', 'visited')),
  first_seen_at timestamptz not null default now(),
  visited_at timestamptz check (visited_at >= first_seen_at),
  check ((source = 'visited') = (visited_at is not null)),
  primary key (user_id, h3_cell)
);

create table public.badges (
  code text primary key,
  title text not null,
  description text not null,
  threshold_definition jsonb not null check (jsonb_typeof(threshold_definition) = 'object')
);

create table public.user_badges (
  user_id uuid not null references auth.users on delete cascade,
  badge_code text not null references public.badges (code),
  earned_at timestamptz not null default now(),
  primary key (user_id, badge_code)
);

create table public.friendships (
  user_low uuid not null references auth.users on delete cascade,
  user_high uuid not null references auth.users on delete cascade,
  requester uuid not null check (requester in (user_low, user_high)),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'rejected')),
  primary key (user_low, user_high),
  check (user_low < user_high)
);
create index friendships_user_high on public.friendships (user_high);

alter table public.profiles enable row level security;
alter table public.activities enable row level security;
alter table public.explored_cells enable row level security;
alter table public.badges enable row level security;
alter table public.user_badges enable row level security;
alter table public.friendships enable row level security;

revoke all on public.profiles, public.activities, public.explored_cells,
  public.badges, public.user_badges, public.friendships from public, anon, authenticated;
grant select on public.profiles, public.activities, public.explored_cells,
  public.badges, public.user_badges, public.friendships to authenticated;

create policy own_profile on public.profiles for select to authenticated
  using (user_id = (select auth.uid()));
create policy own_activities on public.activities for select to authenticated
  using (user_id = (select auth.uid()));
create policy own_cells on public.explored_cells for select to authenticated
  using (user_id = (select auth.uid()));
create policy badge_catalog on public.badges for select to authenticated using (true);
create policy own_badges on public.user_badges for select to authenticated
  using (user_id = (select auth.uid()));
create policy participant_friendships on public.friendships for select to authenticated
  using ((select auth.uid()) in (user_low, user_high));

commit;
