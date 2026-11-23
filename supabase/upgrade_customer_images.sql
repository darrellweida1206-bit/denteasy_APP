-- Jalankan setelah upgrade_admin.sql. Pengaturan foto ini dibaca sebelum login.
begin;

create or replace function public.valid_customer_image(p_image text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_image in (
    'assets/gigi.png', 'assets/dentist.jpg', 'assets/scalling.png',
    'assets/tambal.png', 'assets/pemutihan.png', 'assets/cabut.png',
    'assets/perawatan_anak.png'
  ) or (
    length(p_image) <= 2048
    and p_image ~ '^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/'
    and p_image !~ '[[:space:][:cntrl:]]'
  );
$$;

create table if not exists public.customer_images (
  id boolean primary key default true check (id),
  welcome_image text not null default 'assets/gigi.png'
    check (public.valid_customer_image(welcome_image)),
  login_image text not null default 'assets/dentist.jpg'
    check (public.valid_customer_image(login_image))
);

insert into public.customer_images (id) values (true) on conflict do nothing;

alter table public.customer_images enable row level security;
revoke all on public.customer_images from public, anon, authenticated;
grant select on public.customer_images to anon, authenticated;
grant update (welcome_image, login_image) on public.customer_images to authenticated;

drop policy if exists customer_images_read on public.customer_images;
create policy customer_images_read on public.customer_images
  for select to anon, authenticated
  using (true);

drop policy if exists customer_images_write on public.customer_images;
create policy customer_images_write on public.customer_images
  for update to authenticated
  using ((select public.is_clinic_admin()))
  with check ((select public.is_clinic_admin()));

-- Perluas pilihan gambar katalog melalui fungsi simpan admin yang sudah dipakai.
create or replace function public.admin_save_master(p_kind text,p_data jsonb) returns void
language plpgsql security definer set search_path='' as $$
declare k bigint:=(p_data->>'id')::bigint; n text:=trim(p_data->>'name'); active boolean:=(p_data->>'is_active')::boolean;
 conflict_code text;
begin
 if not public.is_clinic_admin() then raise exception 'Akses administrator diperlukan.'; end if;
 if n is null or n='' or active is null then raise exception 'Nama dan status wajib diisi.'; end if;
 if p_kind='addons' then
  if k is null then insert into public.addons(name,price,is_active) values(n,(p_data->>'price')::int,active);
  else update public.addons set name=n,price=(p_data->>'price')::int,is_active=active where id=k;
   if not found then raise exception 'Add-on tidak ditemukan.'; end if;
  end if;
 elsif p_kind='services' then
  if not coalesce(public.valid_customer_image(p_data->>'image_path'), false) then raise exception 'Pilih gambar layanan.'; end if;
  if k is null then insert into public.services(name,description,image_path,price,duration_minutes,is_active)
  values(n,p_data->>'description',p_data->>'image_path',(p_data->>'price')::int,(p_data->>'duration_minutes')::int,active) returning id into k;
  else update public.services set name=n,description=p_data->>'description',image_path=p_data->>'image_path',price=(p_data->>'price')::int,duration_minutes=(p_data->>'duration_minutes')::int,is_active=active where id=k;
   if not found then raise exception 'Layanan tidak ditemukan.'; end if;
  end if;
  delete from public.service_addons where service_id=k;
  insert into public.service_addons select k,x::bigint from jsonb_array_elements_text(p_data->'links') x;
 elsif p_kind='doctors' then
  if k is null then insert into public.doctors(name,is_active) values(n,active) returning id into k;
  else update public.doctors set name=n,is_active=active where id=k;
   if not found then raise exception 'Dokter tidak ditemukan.'; end if;
  end if;
  delete from public.doctor_services where doctor_id=k;
  insert into public.doctor_services select k,x::bigint from jsonb_array_elements_text(p_data->'links') x;
  delete from public.doctor_schedules where doctor_id=k;
  insert into public.doctor_schedules(doctor_id,day_of_week,start_time,end_time)
  select k,day_of_week,start_time,end_time from jsonb_to_recordset(p_data->'schedules') x(day_of_week int,start_time time,end_time time);
  if exists(select from public.doctor_schedules a join public.doctor_schedules b on a.doctor_id=b.doctor_id and a.day_of_week=b.day_of_week and a.id<b.id and a.start_time<b.end_time and a.end_time>b.start_time where a.doctor_id=k) then raise exception 'Interval praktik bertumpang tindih.'; end if;
  select r.booking_code into conflict_code from public.reservations r where r.doctor_id=k and r.status='confirmed' and r.end_at>clock_timestamp() and
  (not active or not exists(select from public.doctor_schedules s where s.doctor_id=k and s.day_of_week=extract(isodow from r.start_at at time zone 'Asia/Jakarta') and
  (r.start_at at time zone 'Asia/Jakarta')::time>=s.start_time and (r.end_at at time zone 'Asia/Jakarta')::time<=s.end_time)
   or exists(select from public.reservation_items i where i.reservation_id=r.id and not exists(select from public.doctor_services ds where ds.doctor_id=k and ds.service_id=i.service_id))) order by r.start_at limit 1;
  if found then raise exception 'Perubahan berdampak pada reservasi %. Periksa jadwal tersebut.',conflict_code; end if;
 else raise exception 'Jenis data tidak dikenal.'; end if;
end $$;

notify pgrst, 'reload schema';
commit;
