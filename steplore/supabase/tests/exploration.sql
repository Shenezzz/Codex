begin;

insert into auth.users(id) values
  ('00000000-0000-4000-8000-000000000101'),
  ('00000000-0000-4000-8000-000000000102');

do $$
declare
  owner uuid := '00000000-0000-4000-8000-000000000101';
  other uuid := '00000000-0000-4000-8000-000000000102';
  activity uuid := '00000000-0000-4000-8000-000000000103';
  receipt jsonb;
  retry jsonb;
  later_receipt jsonb;
begin
  perform public.initialize_exploration(owner, 11, array['a','b','c'], array['a']);
  perform public.initialize_exploration(owner, 12, array['different'], array['different']);
  if (select resolution from public.exploration_regions where user_id = owner) <> 11
    or (select count(*) from public.explored_cells where user_id = owner) <> 1 then
    raise exception 'Starting region changed';
  end if;
  receipt := public.commit_exploration(owner, activity, 'same', now()-interval '10 minutes',
    now()-interval '9 minutes', 12, '[{"cell":"a","area":2},{"cell":"b","area":3}]');
  retry := public.commit_exploration(owner, activity, 'same', now()-interval '10 minutes',
    now()-interval '9 minutes', 12, '[{"cell":"a","area":2},{"cell":"b","area":3}]');
  if receipt <> retry or (receipt->>'newArea')::int <> 5 then
    raise exception 'Retry or starter upgrade returned incorrect receipt';
  end if;
  later_receipt := public.commit_exploration(owner, '00000000-0000-4000-8000-000000000104',
    'later', now()-interval '8 minutes', now()-interval '7 minutes', 8, '[{"cell":"a","area":2}]');
  if later_receipt->'newCells' <> '[]'::jsonb or (later_receipt->>'newArea')::int <> 0 then
    raise exception 'Previously visited cell awarded again';
  end if;
  begin
    perform public.commit_exploration(other, activity, 'same', now()-interval '10 minutes',
      now()-interval '9 minutes', 12, '[]');
    raise exception 'Another owner reused an activity ID';
  exception when sqlstate 'PT409' then null;
  end;
  begin
    perform public.commit_exploration(owner, activity, 'changed', now()-interval '10 minutes',
      now()-interval '9 minutes', 12, '[]');
    raise exception 'A conflicting payload reused an activity ID';
  exception when sqlstate 'PT409' then null;
  end;
end;
$$;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000101', true);
do $$
declare totals jsonb := public.exploration_totals();
begin
  if (totals->>'visited')::int <> 2 or (totals->>'localSize')::int <> 3
    or (totals->>'localVisited')::int <> 2 or (totals->>'distance')::int <> 20 then
    raise exception 'Owner totals incorrect: %', totals;
  end if;
  if has_function_privilege('public.commit_exploration(uuid,uuid,text,timestamptz,timestamptz,double precision,jsonb)', 'EXECUTE') then
    raise exception 'Direct activity writer accessible';
  end if;
end;
$$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000102', true);
do $$
begin
  if exists (select 1 from public.explored_cells)
    or exists (select 1 from public.exploration_regions)
    or (public.exploration_totals()->>'distance')::int <> 0 then
    raise exception 'Another owner can read private exploration';
  end if;
end;
$$;
rollback;
