insert into storage.buckets (id, name, public)
values ('document-intelligence', 'document-intelligence', false)
on conflict (id) do update
set public = false;

drop policy if exists "document_intelligence_storage_select" on storage.objects;
drop policy if exists "document_intelligence_storage_insert" on storage.objects;
drop policy if exists "document_intelligence_storage_update" on storage.objects;
drop policy if exists "document_intelligence_storage_delete" on storage.objects;

create policy "document_intelligence_storage_select" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'document-intelligence'
    and (storage.foldername(name))[1] = public.user_tenant_id()::text
  );

create policy "document_intelligence_storage_insert" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'document-intelligence'
    and (storage.foldername(name))[1] = public.user_tenant_id()::text
  );

create policy "document_intelligence_storage_update" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'document-intelligence'
    and (storage.foldername(name))[1] = public.user_tenant_id()::text
  )
  with check (
    bucket_id = 'document-intelligence'
    and (storage.foldername(name))[1] = public.user_tenant_id()::text
  );

create policy "document_intelligence_storage_delete" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'document-intelligence'
    and (storage.foldername(name))[1] = public.user_tenant_id()::text
  );
