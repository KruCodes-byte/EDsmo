-- Private, per-Google-account storage for the keyword randomizer.
-- Run this in the Supabase SQL Editor before using account sync.

create table if not exists public.keyword_draw_user_states (
  user_id uuid primary key references auth.users(id) on delete cascade,
  state jsonb not null check (jsonb_typeof(state) = 'object'),
  updated_at timestamptz not null default now()
);

alter table public.keyword_draw_user_states enable row level security;
revoke all on table public.keyword_draw_user_states from public, anon, authenticated;
grant select, insert, update on table public.keyword_draw_user_states to authenticated;

drop policy if exists keyword_draw_user_states_read_own on public.keyword_draw_user_states;
create policy keyword_draw_user_states_read_own
  on public.keyword_draw_user_states for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists keyword_draw_user_states_insert_own on public.keyword_draw_user_states;
create policy keyword_draw_user_states_insert_own
  on public.keyword_draw_user_states for insert to authenticated
  with check (auth.uid() = user_id);

drop policy if exists keyword_draw_user_states_update_own on public.keyword_draw_user_states;
create policy keyword_draw_user_states_update_own
  on public.keyword_draw_user_states for update to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);
