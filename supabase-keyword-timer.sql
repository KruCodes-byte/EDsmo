-- Per-admin timer duration settings for the contest timer page.
create table if not exists public.keyword_timer_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  share_id uuid not null unique default gen_random_uuid(),
  duration_one_seconds integer not null default 60 check (duration_one_seconds between 1 and 3600),
  duration_two_seconds integer not null default 60 check (duration_two_seconds between 1 and 3600),
  updated_at timestamptz not null default now()
);

alter table public.keyword_timer_settings
  add column if not exists share_id uuid default gen_random_uuid();
update public.keyword_timer_settings set share_id = gen_random_uuid() where share_id is null;
alter table public.keyword_timer_settings alter column share_id set not null;
create unique index if not exists keyword_timer_settings_share_id_idx on public.keyword_timer_settings(share_id);

create table if not exists public.keyword_timer_results (
  id uuid primary key default gen_random_uuid(),
  share_id uuid not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  contestant_type text not null check (contestant_type ~ '^[A-Z]{1,4}$'),
  contestant_number integer not null check (contestant_number between 1 and 99),
  timer_set smallint not null check (timer_set in (1, 2)),
  elapsed_ms bigint not null check (elapsed_ms >= 0),
  duration_seconds integer not null check (duration_seconds between 1 and 3600),
  recorded_at timestamptz not null default now()
);
create index if not exists keyword_timer_results_share_recorded_idx
  on public.keyword_timer_results(share_id, recorded_at, id);

alter table public.keyword_timer_settings enable row level security;
alter table public.keyword_timer_results enable row level security;
revoke all on table public.keyword_timer_settings from public, anon, authenticated;
grant select, insert, update on table public.keyword_timer_settings to authenticated;
revoke all on table public.keyword_timer_results from public, anon, authenticated;
grant select on table public.keyword_timer_results to authenticated;
grant insert, delete on table public.keyword_timer_results to authenticated;

drop policy if exists keyword_timer_settings_read_own on public.keyword_timer_settings;
create policy keyword_timer_settings_read_own
  on public.keyword_timer_settings for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists keyword_timer_settings_insert_own on public.keyword_timer_settings;
create policy keyword_timer_settings_insert_own
  on public.keyword_timer_settings for insert to authenticated
  with check (auth.uid() = user_id);

drop policy if exists keyword_timer_settings_update_own on public.keyword_timer_settings;
create policy keyword_timer_settings_update_own
  on public.keyword_timer_settings for update to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists keyword_timer_results_public_read on public.keyword_timer_results;
drop policy if exists keyword_timer_results_read_own on public.keyword_timer_results;
create policy keyword_timer_results_read_own
  on public.keyword_timer_results for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists keyword_timer_results_insert_own on public.keyword_timer_results;
create policy keyword_timer_results_insert_own
  on public.keyword_timer_results for insert to authenticated
  with check (auth.uid() = user_id and exists (
    select 1 from public.keyword_timer_settings settings
    where settings.user_id = auth.uid() and settings.share_id = keyword_timer_results.share_id
  ));

drop policy if exists keyword_timer_results_delete_own on public.keyword_timer_results;
create policy keyword_timer_results_delete_own
  on public.keyword_timer_results for delete to authenticated
  using (auth.uid() = user_id);

create or replace function public.get_keyword_timer_results(p_share_id uuid)
returns table (
  contestant_type text,
  contestant_number integer,
  timer_set smallint,
  elapsed_ms bigint,
  duration_seconds integer,
  recorded_at timestamptz
)
language sql stable security definer set search_path = ''
as $$
  select r.contestant_type, r.contestant_number, r.timer_set,
         r.elapsed_ms, r.duration_seconds, r.recorded_at
  from public.keyword_timer_results r
  where r.share_id = p_share_id
  order by r.recorded_at desc, r.id desc;
$$;
revoke all on function public.get_keyword_timer_results(uuid) from public;
grant execute on function public.get_keyword_timer_results(uuid) to anon, authenticated;

create or replace function public.get_keyword_timer_absences(p_share_id uuid)
returns table (contestant_type text, contestant_number integer, marked_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select entry.value->>'type', (case when entry.value->>'number' ~ '^[0-9]{1,2}$' then (entry.value->>'number')::integer else null end),
         coalesce(nullif(entry.value->>'markedAt','')::timestamptz, now())
  from public.keyword_timer_settings timer_settings
  join public.keyword_draw_user_states randomizer_state on randomizer_state.user_id = timer_settings.user_id
  cross join lateral jsonb_array_elements(
    case when jsonb_typeof(randomizer_state.state->'skippedNumbers') = 'array'
      then randomizer_state.state->'skippedNumbers' else '[]'::jsonb end
  ) as entry(value)
  where timer_settings.share_id = p_share_id
    and entry.value->>'type' ~ '^[A-Z]{1,4}$'
    and entry.value->>'number' ~ '^[0-9]{1,2}$'
    and case when entry.value->>'number' ~ '^[0-9]{1,2}$' then (entry.value->>'number')::integer between 1 and 99 else false end
  order by entry.value->>'type', case when entry.value->>'number' ~ '^[0-9]{1,2}$' then (entry.value->>'number')::integer else 0 end;
$$;
revoke all on function public.get_keyword_timer_absences(uuid) from public;
grant execute on function public.get_keyword_timer_absences(uuid) to anon, authenticated;

create or replace function public.get_keyword_timer_contestant_settings(p_share_id uuid)
returns table (contestant_type text, contestant_count integer)
language sql stable security definer set search_path = ''
as $$
  select randomizer_state.state->>'contestantType',
         case when randomizer_state.state->>'contestantCount' ~ '^[0-9]{1,2}$'
           then (randomizer_state.state->>'contestantCount')::integer else 14 end
  from public.keyword_timer_settings timer_settings
  join public.keyword_draw_user_states randomizer_state on randomizer_state.user_id = timer_settings.user_id
  where timer_settings.share_id = p_share_id
    and randomizer_state.state->>'contestantType' ~ '^[A-Z]{1,4}$';
$$;
revoke all on function public.get_keyword_timer_contestant_settings(uuid) from public;
grant execute on function public.get_keyword_timer_contestant_settings(uuid) to anon, authenticated;

create or replace function public.manage_keyword_timer_absence(
  p_share_id uuid, p_contestant_type text, p_contestant_number integer, p_mark_absent boolean
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_state jsonb;
  v_skipped jsonb;
begin
  if auth.uid() is null or not exists (
    select 1 from public.keyword_timer_settings settings
    where settings.share_id = p_share_id and settings.user_id = auth.uid()
  ) then
    raise exception 'not authorized to manage this timer';
  end if;
  if p_contestant_type is null or p_contestant_type !~ '^[A-Z]{1,4}$'
     or p_contestant_number is null or p_contestant_number not between 1 and 99
     or p_mark_absent is null then
    raise exception 'invalid contestant';
  end if;
  select state into v_state
  from public.keyword_draw_user_states
  where user_id = auth.uid()
  for update;
  if v_state is null then raise exception 'randomizer state not found'; end if;
  if p_contestant_type <> coalesce(v_state->>'contestantType','')
     or p_contestant_number > case when v_state->>'contestantCount' ~ '^[0-9]{1,2}$'
       then (v_state->>'contestantCount')::integer else 14 end then
    raise exception 'contestant is outside the current round';
  end if;
  v_skipped := case when jsonb_typeof(v_state->'skippedNumbers') = 'array'
    then v_state->'skippedNumbers' else '[]'::jsonb end;
  if p_mark_absent then
    if not exists (
      select 1 from jsonb_array_elements(v_skipped) entry(value)
      where entry.value->>'type' = p_contestant_type
        and entry.value->>'number' = p_contestant_number::text
    ) then
      v_skipped := v_skipped || jsonb_build_array(jsonb_build_object(
        'type',p_contestant_type,'number',p_contestant_number,'markedAt',now()
      ));
    end if;
  else
    select coalesce(jsonb_agg(entry.value),'[]'::jsonb) into v_skipped
    from jsonb_array_elements(v_skipped) entry(value)
    where not (entry.value->>'type' = p_contestant_type
      and entry.value->>'number' = p_contestant_number::text);
  end if;
  update public.keyword_draw_user_states
  set state = jsonb_set(v_state,'{skippedNumbers}',v_skipped,true), updated_at = now()
  where user_id = auth.uid();
end;
$$;
revoke all on function public.manage_keyword_timer_absence(uuid,text,integer,boolean) from public, anon;
grant execute on function public.manage_keyword_timer_absence(uuid,text,integer,boolean) to authenticated;

create or replace function private.broadcast_keyword_timer_change()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_share_id uuid;
begin
  v_share_id := case when tg_op = 'DELETE' then old.share_id else new.share_id end;
  perform realtime.broadcast_changes(
    'keyword-timer:' || v_share_id::text,
    tg_op, tg_op, tg_table_name, tg_table_schema, new, old
  );
  return null;
end;
$$;
revoke all on function private.broadcast_keyword_timer_change() from public;

drop trigger if exists keyword_timer_results_broadcast on public.keyword_timer_results;
create trigger keyword_timer_results_broadcast
after insert or delete on public.keyword_timer_results
for each row execute function private.broadcast_keyword_timer_change();

-- Notify shared timer pages when the randomizer's current type or absent list changes.
create or replace function private.broadcast_keyword_timer_absence_state()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_share_id uuid;
  v_event_id text;
begin
  select settings.share_id into v_share_id
  from public.keyword_timer_settings settings
  where settings.user_id = new.user_id;
  if v_share_id is not null then
    perform realtime.send(
      jsonb_build_object('updated_at', new.updated_at),
      'UPDATE', 'keyword-timer:' || v_share_id::text, true
    );
  end if;
  v_event_id := new.state->>'eventId';
  if v_event_id ~ '^[0-9a-f-]{36}$' then
    perform realtime.send(
      jsonb_build_object('updated_at', new.updated_at),
      'UPDATE', 'keyword-event:' || v_event_id, true
    );
  end if;
  return null;
end;
$$;
revoke all on function private.broadcast_keyword_timer_absence_state() from public;
drop trigger if exists keyword_draw_state_timer_broadcast on public.keyword_draw_user_states;
create trigger keyword_draw_state_timer_broadcast
after insert or update on public.keyword_draw_user_states
for each row execute function private.broadcast_keyword_timer_absence_state();

drop policy if exists keyword_timer_share_channel_read on realtime.messages;
create policy keyword_timer_share_channel_read
  on realtime.messages for select to anon, authenticated
  using (realtime.topic() ~ '^keyword-timer:[0-9a-f-]{36}$');
