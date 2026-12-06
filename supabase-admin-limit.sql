-- Enforce the four-admin limit in the database, including concurrent requests.
-- The admin-management Edge Function uses service_role for its restricted account list.
grant select, insert on table public.site_admins to service_role;
alter table public.site_admins add column if not exists is_primary boolean not null default false;
update public.site_admins admins
set is_primary = true
where exists (select 1 from auth.users users where users.id = admins.user_id and lower(users.email) = 'edsmotsuweb@gmail.com');
create unique index if not exists site_admins_single_primary_idx
  on public.site_admins (is_primary) where is_primary;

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

-- Protect the designated primary administrator from removal.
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
