-- Jalankan setelah upgrade_customer_images.sql.
begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'customer-photos', 'customer-photos', true, 5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists denteasy_admin_upload_customer_photo on storage.objects;
create policy denteasy_admin_upload_customer_photo on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'customer-photos'
    and (select public.is_clinic_admin())
    and name ~ '^[0-9a-f-]{36}/[A-Za-z0-9_-]+[.](jpg|png|webp)$'
  );

commit;
