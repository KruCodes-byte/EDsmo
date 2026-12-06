-- Apply this once in Supabase SQL Editor if deleting inbox messages reports
-- "permission denied for table site_contact_messages".
grant delete on table public.site_contact_messages to authenticated;

drop policy if exists site_contact_messages_admin_delete on public.site_contact_messages;
create policy site_contact_messages_admin_delete
  on public.site_contact_messages for delete to authenticated
  using ((select private.is_site_admin()));
