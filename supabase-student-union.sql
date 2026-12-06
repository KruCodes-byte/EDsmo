-- Student union homepage: news, calendar events, and authenticated admin access.
-- Run once in Supabase SQL Editor after the existing keyword draw migrations.

create schema if not exists private;
grant usage on schema private to anon, authenticated;

create table if not exists public.site_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  username text,
  is_primary boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.site_admins add column if not exists username text;
alter table public.site_admins add column if not exists is_primary boolean not null default false;
update public.site_admins admins
set is_primary = true
where exists (select 1 from auth.users users where users.id = admins.user_id and lower(users.email) = 'edsmotsuweb@gmail.com');
create unique index if not exists site_admins_single_primary_idx
  on public.site_admins (is_primary) where is_primary;
create unique index if not exists site_admins_username_ci_idx
  on public.site_admins (lower(username)) where username is not null;

create or replace function private.mark_primary_site_admin()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (select 1 from auth.users users where users.id = new.user_id and lower(users.email) = 'edsmotsuweb@gmail.com') then
    new.is_primary := true;
  end if;
  return new;
end;
$$;

revoke all on function private.mark_primary_site_admin() from public, anon, authenticated;
drop trigger if exists site_admins_mark_primary on public.site_admins;
create trigger site_admins_mark_primary
before insert or update of user_id on public.site_admins
for each row execute function private.mark_primary_site_admin();

-- Keep a hard database-side limit even if concurrent requests try to add admins.
create or replace function private.enforce_site_admin_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform pg_advisory_xact_lock(7419206);
  if (select count(*) from public.site_admins) >= 4 then
    raise exception 'จำนวนผู้ดูแลระบบเต็มแล้ว (สูงสุด 4 บัญชี)' using errcode = '23514';
  end if;
  return new;
end;
$$;

revoke all on function private.enforce_site_admin_limit() from public, anon, authenticated;
drop trigger if exists site_admins_limit_four on public.site_admins;
create trigger site_admins_limit_four
before insert on public.site_admins
for each row execute function private.enforce_site_admin_limit();

-- The designated account is the permanent primary administrator.
create or replace function private.protect_primary_site_admin()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.is_primary then
    raise exception 'ไม่สามารถลบบัญชีแอดมินหลักได้' using errcode = '23514';
  end if;
  return old;
end;
$$;

revoke all on function private.protect_primary_site_admin() from public, anon, authenticated;
drop trigger if exists site_admins_protect_primary on public.site_admins;
create trigger site_admins_protect_primary
before delete on public.site_admins
for each row execute function private.protect_primary_site_admin();

-- Internal lookup used only by the admin-login Edge Function (service_role).
-- The function never returns this mapping to browser clients.
create or replace function public.admin_login_email(p_username text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select users.email::text
  from public.site_admins admins
  join auth.users users on users.id = admins.user_id
  where lower(admins.username) = lower(trim(p_username))
    and users.email is not null
  limit 1;
$$;
revoke all on function public.admin_login_email(text) from public, anon, authenticated;
grant execute on function public.admin_login_email(text) to service_role;

create table if not exists public.site_news (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(trim(title)) between 1 and 180),
  category text not null default 'ประกาศ' check (length(trim(category)) between 1 and 40),
  summary text not null default '',
  body text not null default '',
  image_url text not null default '',
  published_at date not null default current_date,
  is_published boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.site_events (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(trim(title)) between 1 and 180),
  description text not null default '',
  starts_at timestamptz not null,
  ends_at timestamptz,
  location text not null default '',
  image_url text not null default '',
  is_published boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint site_events_end_after_start check (ends_at is null or ends_at >= starts_at)
);

-- Optional external resources for news and activities. Existing rows remain valid.
alter table public.site_news add column if not exists link_label text not null default '';
alter table public.site_news add column if not exists link_url text not null default '';
alter table public.site_news add column if not exists facebook_post_url text not null default '';
alter table public.site_events add column if not exists link_label text not null default '';
alter table public.site_events add column if not exists link_url text not null default '';
alter table public.site_events add column if not exists facebook_post_url text not null default '';

create table if not exists public.site_about_content (
  singleton boolean primary key default true check (singleton),
  hero_kicker text not null default 'สโมสรนิสิตคณะศึกษาศาสตร์',
  hero_title text not null default 'เกี่ยวกับเรา',
  hero_intro text not null default 'องค์กรตัวแทนนิสิต คณะศึกษาศาสตร์ มหาวิทยาลัยทักษิณ',
  hero_tagline text not null default 'ร่วมสร้างสังคมแห่งการเรียนรู้ ไปด้วยกัน',
  overview_title text not null default 'สโมสรนิสิตคณะศึกษาศาสตร์',
  overview_body text not null default '',
  overview_image_url text not null default '',
  vision text not null default '',
  mission text not null default '',
  values text not null default '',
  role_title text not null default 'บทบาทของเรา',
  role_intro text not null default '',
  role_items text[] not null default '{}',
  role_image_url text not null default '',
  updated_at timestamptz not null default now()
);

create table if not exists public.site_committees (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (length(trim(full_name)) between 1 and 120),
  position text not null default '',
  department text not null default '',
  image_url text not null default '',
  sort_order integer not null default 0,
  is_published boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.site_hero_slides (
  id uuid primary key default gen_random_uuid(),
  eyebrow text not null default '',
  title text not null check (length(trim(title)) between 1 and 180),
  subtitle text not null default '',
  image_url text not null,
  primary_label text not null default '',
  primary_href text not null default '#about',
  secondary_label text not null default '',
  secondary_href text not null default '#news',
  display_page text not null default 'all',
  is_active boolean not null default true,
  is_default boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.site_hero_slides
  add column if not exists is_default boolean not null default false,
  add column if not exists display_page text not null default 'all';

create index if not exists site_news_publication_idx
  on public.site_news (is_published, published_at desc);
create index if not exists site_events_calendar_idx
  on public.site_events (is_published, starts_at);
create index if not exists site_hero_slides_active_order_idx
  on public.site_hero_slides (is_active, sort_order, created_at);
create index if not exists site_hero_slides_page_active_order_idx
  on public.site_hero_slides (display_page, is_active, sort_order, created_at);

-- Public images for the homepage; only authenticated site admins can upload or remove them.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('site-media', 'site-media', true, 5242880, array['image/png','image/jpeg','image/webp','image/gif'])
on conflict (id) do update
set public = true,
    file_size_limit = 5242880,
    allowed_mime_types = array['image/png','image/jpeg','image/webp','image/gif'];


alter table public.site_admins enable row level security;
alter table public.site_news enable row level security;
alter table public.site_events enable row level security;
alter table public.site_hero_slides enable row level security;
alter table public.site_committees enable row level security;
alter table public.site_about_content enable row level security;

revoke all on table public.site_admins from public, anon, authenticated;
grant select on table public.site_admins to authenticated;
grant select, insert on table public.site_admins to service_role;
revoke all on table public.site_news, public.site_events, public.site_hero_slides, public.site_committees, public.site_about_content from public, anon, authenticated;
grant select on table public.site_news, public.site_events, public.site_hero_slides, public.site_committees, public.site_about_content to anon, authenticated;
grant insert, update, delete on table public.site_news, public.site_events, public.site_hero_slides, public.site_committees, public.site_about_content to authenticated;

create or replace function private.is_site_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.site_admins admins
    where admins.user_id = auth.uid()
  );
$$;

revoke all on function private.is_site_admin() from public;
grant execute on function private.is_site_admin() to anon, authenticated;

drop policy if exists site_media_public_read on storage.objects;
create policy site_media_public_read on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'site-media');
drop policy if exists site_media_admin_insert on storage.objects;
create policy site_media_admin_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'site-media' and (select private.is_site_admin()));
drop policy if exists site_media_admin_update on storage.objects;
create policy site_media_admin_update on storage.objects
  for update to authenticated
  using (bucket_id = 'site-media' and (select private.is_site_admin()))
  with check (bucket_id = 'site-media' and (select private.is_site_admin()));
drop policy if exists site_media_admin_delete on storage.objects;
create policy site_media_admin_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'site-media' and (select private.is_site_admin()));


drop policy if exists site_admins_read_self on public.site_admins;
create policy site_admins_read_self
  on public.site_admins for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists site_news_read_published on public.site_news;
create policy site_news_read_published
  on public.site_news for select to anon, authenticated
  using (is_published or (select private.is_site_admin()));
drop policy if exists site_news_admin_insert on public.site_news;
create policy site_news_admin_insert
  on public.site_news for insert to authenticated
  with check ((select private.is_site_admin()));
drop policy if exists site_news_admin_update on public.site_news;
create policy site_news_admin_update
  on public.site_news for update to authenticated
  using ((select private.is_site_admin()))
  with check ((select private.is_site_admin()));
drop policy if exists site_news_admin_delete on public.site_news;
create policy site_news_admin_delete
  on public.site_news for delete to authenticated
  using ((select private.is_site_admin()));

drop policy if exists site_events_read_published on public.site_events;
create policy site_events_read_published
  on public.site_events for select to anon, authenticated
  using (is_published or (select private.is_site_admin()));
drop policy if exists site_events_admin_insert on public.site_events;
create policy site_events_admin_insert
  on public.site_events for insert to authenticated
  with check ((select private.is_site_admin()));
drop policy if exists site_events_admin_update on public.site_events;
create policy site_events_admin_update
  on public.site_events for update to authenticated
  using ((select private.is_site_admin()))
  with check ((select private.is_site_admin()));
drop policy if exists site_events_admin_delete on public.site_events;
create policy site_events_admin_delete
  on public.site_events for delete to authenticated
  using ((select private.is_site_admin()));

drop policy if exists site_about_content_public_read on public.site_about_content;
create policy site_about_content_public_read on public.site_about_content
  for select to anon, authenticated using (true);
drop policy if exists site_about_content_admin_insert on public.site_about_content;
create policy site_about_content_admin_insert on public.site_about_content
  for insert to authenticated with check ((select private.is_site_admin()));
drop policy if exists site_about_content_admin_update on public.site_about_content;
create policy site_about_content_admin_update on public.site_about_content
  for update to authenticated using ((select private.is_site_admin()))
  with check ((select private.is_site_admin()));

drop policy if exists site_committees_read_published on public.site_committees;
create policy site_committees_read_published on public.site_committees
  for select to anon, authenticated using (is_published or (select private.is_site_admin()));
drop policy if exists site_committees_admin_insert on public.site_committees;
create policy site_committees_admin_insert on public.site_committees
  for insert to authenticated with check ((select private.is_site_admin()));
drop policy if exists site_committees_admin_update on public.site_committees;
create policy site_committees_admin_update on public.site_committees
  for update to authenticated using ((select private.is_site_admin()))
  with check ((select private.is_site_admin()));
drop policy if exists site_committees_admin_delete on public.site_committees;
create policy site_committees_admin_delete on public.site_committees
  for delete to authenticated using ((select private.is_site_admin()));

drop policy if exists site_hero_slides_read_active on public.site_hero_slides;
create policy site_hero_slides_read_active
  on public.site_hero_slides for select to anon, authenticated
  using (is_active or (select private.is_site_admin()));
drop policy if exists site_hero_slides_admin_insert on public.site_hero_slides;
create policy site_hero_slides_admin_insert
  on public.site_hero_slides for insert to authenticated
  with check ((select private.is_site_admin()));
drop policy if exists site_hero_slides_admin_update on public.site_hero_slides;
create policy site_hero_slides_admin_update
  on public.site_hero_slides for update to authenticated
  using ((select private.is_site_admin()))
  with check ((select private.is_site_admin()));
drop policy if exists site_hero_slides_admin_delete on public.site_hero_slides;
create policy site_hero_slides_admin_delete
  on public.site_hero_slides for delete to authenticated
  using ((select private.is_site_admin()));

create or replace function public.set_site_hero_default(p_slide_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not (select private.is_site_admin()) then
    raise exception 'Only site admins can set the default hero slide' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.site_hero_slides
    where id = p_slide_id and is_active
  ) then
    raise exception 'The selected hero slide does not exist or is not published' using errcode = '22023';
  end if;

  update public.site_hero_slides
  set is_default = false, updated_at = now()
  where is_default is true and id <> p_slide_id;

  update public.site_hero_slides
  set is_default = true, updated_at = now()
  where id = p_slide_id and is_active;
end;
$$;
revoke all on function public.set_site_hero_default(uuid) from public, anon;
grant execute on function public.set_site_hero_default(uuid) to authenticated;

-- After creating an Auth user in Supabase Dashboard, grant admin access with:
-- insert into public.site_admins (user_id)
-- select id from auth.users where lower(email) = lower('ADMIN_EMAIL');
