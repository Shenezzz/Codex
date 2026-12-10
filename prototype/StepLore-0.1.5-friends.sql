begin;

create function public.save_social_profile(handle text, name text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  player uuid := auth.uid();
  normalized text := lower(trim(handle));
begin
  if player is null then raise sqlstate 'PT401' using message = 'Sign in required'; end if;
  if normalized is null or normalized !~ '^[a-z0-9_]{3,32}$'
    or name is null or char_length(trim(name)) not between 1 and 80 then
    raise sqlstate 'PT400' using message = 'Enter a valid username and display name';
  end if;
  insert into public.profiles(user_id,username,display_name)
    values (player,normalized,trim(name))
  on conflict (user_id) do update set username=excluded.username, display_name=excluded.display_name;
exception when unique_violation then
  raise sqlstate 'PT409' using message = 'That username is taken';
end;
$$;

create function public.change_friendship(operation text, handle text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  player uuid := auth.uid();
  peer uuid;
  lo uuid;
  hi uuid;
begin
  if player is null then raise sqlstate 'PT401' using message = 'Sign in required'; end if;
  if handle is null or lower(trim(handle)) !~ '^[a-z0-9_]{3,32}$' then
    raise sqlstate 'PT400' using message = 'Enter a valid username';
  end if;
  if not exists (select 1 from public.profiles where user_id=player) then
    raise sqlstate 'PT409' using message = 'Set your username first';
  end if;
  select user_id into peer from public.profiles where username=lower(trim(handle));
  if peer is null then raise sqlstate 'PT404' using message = 'Username not found'; end if;
  if peer=player then raise sqlstate 'PT400' using message = 'Choose another explorer'; end if;
  lo := least(player,peer);
  hi := greatest(player,peer);

  -- Serialize outgoing request limits and rely on the canonical pair for races.
  perform pg_advisory_xact_lock(hashtextextended(player::text, 1));
  case operation
    when 'request' then
      if (select count(*) from public.friendships where requester=player and status='pending') >= 40 then
        raise sqlstate 'PT429' using message = 'Cancel an outgoing request before sending more';
      end if;
      insert into public.friendships(user_low,user_high,requester,status)
        values(lo,hi,player,'pending')
        on conflict (user_low,user_high) do nothing;
      if not found then
        raise sqlstate 'PT409' using message = 'A connection or request already exists';
      end if;
    when 'accept' then
      update public.friendships set status='accepted'
      where user_low=lo and user_high=hi and requester=peer and status='pending';
    when 'decline' then
      update public.friendships set status='rejected'
      where user_low=lo and user_high=hi and requester=peer and status='pending';
    when 'cancel' then
      delete from public.friendships
      where user_low=lo and user_high=hi and requester=player and status='pending';
    when 'remove' then
      delete from public.friendships
      where user_low=lo and user_high=hi and status='accepted';
    else
      raise sqlstate 'PT400' using message = 'Unknown friendship action';
  end case;
  if not found then raise sqlstate 'PT409' using message = 'The request has already changed'; end if;
end;
$$;

create function public.friend_exploration() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  player uuid := auth.uid();
begin
  if player is null then raise sqlstate 'PT401' using message = 'Sign in required'; end if;
  return (
    with connections as (
      select case when f.user_low=player then f.user_high else f.user_low end as peer,
        f.status, f.requester=player as outgoing
      from public.friendships f
      where player in (f.user_low,f.user_high) and f.status in ('accepted','pending')
    ), members as (
      select player as id
      union all select peer from connections where status='accepted'
    ), scores as (
      select m.id,count(c.h3_cell) as cells, coalesce(sum(c.area_m2),0) as area
      from members m left join public.explored_cells c on c.user_id=m.id and c.source='visited'
      group by m.id
    ), ranked as (
      select p.username,p.display_name,m.cells,m.area,m.id=player as self,
        rank() over (order by m.area desc,m.cells desc) as rank
      from scores m join public.profiles p on p.user_id=m.id
    )
    select jsonb_build_object(
      'profile', (select jsonb_build_object('username',p.username,'display_name',p.display_name)
        from public.profiles p where p.user_id=player),
      'friends', (select count(*) from connections where status='accepted'),
      'leaderboard', (select coalesce(jsonb_agg(to_jsonb(r) order by r.rank,r.username),'[]'::jsonb) from ranked r),
      'requests', (select coalesce(jsonb_agg(jsonb_build_object('username',p.username,
        'display_name',p.display_name,'outgoing',c.outgoing) order by p.username),'[]'::jsonb)
        from connections c join public.profiles p on p.user_id=c.peer where c.status='pending')
    )
  );
end;
$$;

revoke all on function public.save_social_profile(text,text),public.change_friendship(text,text),public.friend_exploration()
  from public,anon,authenticated;
grant execute on function public.save_social_profile(text,text),public.change_friendship(text,text),public.friend_exploration()
  to authenticated;

commit;
