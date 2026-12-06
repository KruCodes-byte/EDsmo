-- Contact form inbox and admin unread notifications.
-- Run in the Supabase SQL Editor for the site project.

create table if not exists public.site_contact_messages (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 120),
  email text not null check (length(trim(email)) between 3 and 254),
  phone text not null default '' check (length(phone) <= 40),
  topic text not null default '' check (length(topic) <= 120),
  message text not null check (length(trim(message)) between 1 and 5000),
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists site_contact_messages_unread_idx
  on public.site_contact_messages (is_read, created_at desc);

alter table public.site_contact_messages enable row level security;
revoke all on table public.site_contact_messages from public, anon, authenticated;
grant insert on table public.site_contact_messages to anon, authenticated;
grant select, update, delete on table public.site_contact_messages to authenticated;

drop policy if exists site_contact_messages_public_insert on public.site_contact_messages;
create policy site_contact_messages_public_insert
  on public.site_contact_messages for insert to anon, authenticated
  with check (
    length(trim(name)) between 1 and 120
    and length(trim(email)) between 3 and 254
    and length(trim(message)) between 1 and 5000
    and is_read = false
  );

drop policy if exists site_contact_messages_admin_read on public.site_contact_messages;
create policy site_contact_messages_admin_read
  on public.site_contact_messages for select to authenticated
  using ((select private.is_site_admin()));

drop policy if exists site_contact_messages_admin_update on public.site_contact_messages;
create policy site_contact_messages_admin_update
  on public.site_contact_messages for update to authenticated
  using ((select private.is_site_admin()))
  with check ((select private.is_site_admin()));

drop policy if exists site_contact_messages_admin_delete on public.site_contact_messages;
create policy site_contact_messages_admin_delete
  on public.site_contact_messages for delete to authenticated
  using ((select private.is_site_admin()));

-- Enable realtime updates when the Supabase project has the standard publication.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'site_contact_messages'
     ) then
    alter publication supabase_realtime add table public.site_contact_messages;
  end if;
end;
$$;
