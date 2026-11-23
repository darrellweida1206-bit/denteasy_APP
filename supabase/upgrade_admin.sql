-- Jalankan sekali setelah schema.sql dan seed.sql. Satu transaksi.
begin;
create table public.clinic_admins(user_id uuid primary key references auth.users on delete cascade);
alter table public.clinic_admins enable row level security;
revoke all on public.clinic_admins from public,anon,authenticated;

create function public.is_clinic_admin() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from public.clinic_admins where user_id=auth.uid())
$$;
create table public.doctor_services(doctor_id bigint references public.doctors, service_id bigint references public.services, primary key(doctor_id,service_id));
create table public.service_addons(service_id bigint references public.services, addon_id bigint references public.addons, primary key(service_id,addon_id));
insert into public.doctor_services select d.id,s.id from public.doctors d cross join public.services s;
-- Pasangan contoh untuk demo, dapat diubah petugas di Katalog.
insert into public.service_addons select s.id,a.id from public.services s cross join public.addons a
where (s.name in ('Scaling & Cleaning','Perawatan Gigi Anak') and a.name='Fluoride treatment')
or (s.name in ('Tambal Gigi','Cabut Gigi','Scaling & Cleaning') and a.name='Anestesi lokal')
or (s.name in ('Tambal Gigi','Cabut Gigi') and a.name='Rontgen gigi');
alter table public.reservations drop constraint reservations_status_check,
 add check(status in ('confirmed','cancelled','completed')),
 add column cancelled_by uuid references auth.users,
 add column cancel_reason text,
 add column completed_at timestamptz,
 add column completed_by uuid references auth.users;
alter table public.doctor_services enable row level security;
alter table public.service_addons enable row level security;
revoke all on public.doctor_services,public.service_addons from public,anon,authenticated;
grant select on public.doctor_services,public.service_addons to authenticated;
create policy doctor_services_read on public.doctor_services for select to authenticated using(true);
create policy service_addons_read on public.service_addons for select to authenticated using(true);
create policy admin_read on public.profiles for select to authenticated using ((select public.is_clinic_admin()) and exists (select from public.reservations r where r.user_id = profiles.id));
create policy admin_read on public.services for select to authenticated using ((select public.is_clinic_admin()));
create policy admin_read on public.addons for select to authenticated using ((select public.is_clinic_admin()));
create policy admin_read on public.doctors for select to authenticated using ((select public.is_clinic_admin()));
create policy admin_read on public.reservations for select to authenticated using ((select public.is_clinic_admin()));
create function public.check_patient_phone() returns trigger language plpgsql set search_path='' as $$
begin
 if regexp_replace(coalesce(new.phone,''),'[()[:space:]-]','','g') !~ '^[+]?[0-9]{8,15}$' then raise exception 'Masukkan nomor telepon dengan 8 sampai 15 angka.'; end if;
 return new;
end $$;
create trigger validate_phone before insert or update of phone on public.profiles for each row execute function public.check_patient_phone();

create function public.available_doctors(p_services bigint[]) returns table(id bigint,name text)
language sql stable security invoker set search_path='' as $$
 select d.id,d.name from public.doctors d where d.is_active and cardinality(p_services)>0
 and not exists(select from unnest(p_services) x where not exists(
 select from public.doctor_services ds join public.services s on s.id=ds.service_id
 where ds.doctor_id=d.id and s.id=x and s.is_active)) order by d.name
$$;
create or replace function public.get_available_slots(p_doctor_id bigint, p_date date, p_duration_minutes integer)
returns table (start_at timestamptz, end_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_today date := (clock_timestamp() at time zone 'Asia/Jakarta')::date;
begin
  if v_user is null then raise exception 'Silakan masuk kembali.'; end if;
  if p_date is null or p_date not between v_today and v_today + 30
    or p_duration_minutes is null or p_duration_minutes not between 1 and 1440 then return; end if;
  return query
    with starts as (
      select t at time zone 'Asia/Jakarta' as mulai
      from public.doctor_schedules ds cross join lateral generate_series(
        p_date+ds.start_time,p_date+ds.end_time-make_interval(mins=>p_duration_minutes),interval '15 minutes') t
      where ds.doctor_id=p_doctor_id and ds.day_of_week=extract(isodow from p_date)
    ), slots as (
      select mulai, mulai + make_interval(mins => p_duration_minutes) as selesai from starts
    )
    select mulai, selesai from slots
    where mulai > clock_timestamp()
      and exists (select 1 from public.doctor_schedules s join public.doctors d on d.id = s.doctor_id
        where d.id = p_doctor_id and d.is_active and s.day_of_week = extract(isodow from p_date)
          and mulai >= ((p_date + s.start_time) at time zone 'Asia/Jakarta')
          and selesai <= ((p_date + s.end_time) at time zone 'Asia/Jakarta'))
      and not exists (select 1 from public.reservations r where r.status = 'confirmed'
        and (r.doctor_id = p_doctor_id or r.user_id = v_user)
        and r.start_at < selesai and r.end_at > mulai)
    order by mulai;
end;
$$;
create or replace function public.save_cart_item(p_service_id bigint, p_addon_ids bigint[])
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_cart bigint;
begin
  if v_user is null then raise exception 'Silakan masuk kembali.'; end if;
  perform 1 from public.services where id = p_service_id and is_active for share;
  if not found then raise exception 'Layanan tidak tersedia.'; end if;
  if p_addon_ids is null then raise exception 'Kirim daftar add-on, boleh kosong.'; end if;

  if exists(select from unnest(p_addon_ids) x where not exists(select from public.service_addons where service_id=p_service_id and addon_id=x)) then raise exception 'Add-on berubah. Perbarui pilihan.'; end if;
  insert into public.cart_items (user_id, service_id) values (v_user, p_service_id)
  on conflict (user_id, service_id) do update set service_id = excluded.service_id
  returning id into v_cart;
  delete from public.cart_item_addons where cart_item_id = v_cart;
  insert into public.cart_item_addons (cart_item_id, addon_id)
    select v_cart, id from public.addons where is_active and id = any(p_addon_ids) for share;
  if (select count(*) from public.cart_item_addons where cart_item_id = v_cart) <> cardinality(p_addon_ids)
  then raise exception 'Ada add-on ganda atau tidak tersedia.'; end if;
  return v_cart;
end;
$$;
create or replace function public.create_reservation(
  p_request_id uuid, p_doctor_id bigint, p_start_at timestamptz, p_method text,
  p_expected_total bigint, p_expected_minutes integer, p_from_cart boolean, p_items jsonb
) returns public.reservations
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_booking public.reservations;
  v_doctor text;
  v_end timestamptz;
  item record;
  svc public.services;
  v_item_id bigint;
  v_addon_total bigint;
  v_addon_count integer;
  v_total bigint := 0;
  v_minutes integer := 0;
begin
  if v_user is null then raise exception 'Silakan masuk kembali.'; end if;
  -- Antrean per pasien membuat retry simultan menunggu transaksi pertama.
  perform 1 from public.profiles where id = v_user for update;
  if not found then raise exception 'Profil pasien belum tersedia.'; end if;
  select * into v_booking from public.reservations where user_id = v_user and request_id = p_request_id;
  if found then return v_booking; end if;

  if p_request_id is null or p_start_at is null or not isfinite(p_start_at)
     or p_method is null or p_method not in ('BCA','GoPay','QRIS')
     or p_expected_total is null or p_expected_total < 0
     or p_expected_minutes is null or p_expected_minutes not between 1 and 1440
     or p_from_cart is null or jsonb_typeof(p_items) is distinct from 'array'
  then raise exception 'Data konfirmasi tidak lengkap atau tidak valid.'; end if;
  if jsonb_array_length(p_items) = 0 or (not p_from_cart and jsonb_array_length(p_items) <> 1)
  then raise exception 'Periksa kembali daftar layanan.'; end if;
  if exists (select 1 from jsonb_to_recordset(p_items) as x(service_id bigint)
             group by x.service_id having count(*) > 1)
  then raise exception 'Satu layanan hanya boleh dipilih sekali.'; end if;

  if not exists(select from public.profiles where id=v_user and regexp_replace(phone,'[()[:space:]-]','','g') ~ '^[+]?[0-9]{8,15}$') then raise exception 'Lengkapi nomor telepon di Akun.'; end if;
  select name into v_doctor from public.doctors where id = p_doctor_id and is_active for share;
  if not found then raise exception 'Dokter tidak tersedia.'; end if;
  select s.end_at into v_end from public.get_available_slots(p_doctor_id,
    (p_start_at at time zone 'Asia/Jakarta')::date, p_expected_minutes) s where s.start_at = p_start_at;
  if not found then raise exception 'Jadwal tidak tersedia. Pilih slot lain.'; end if;

  -- Header masih sementara sampai semua harga, durasi, dan detail cocok.
  insert into public.reservations
    (user_id, request_id, doctor_id, doctor_name, start_at, end_at, total_price)
  values (v_user, p_request_id, p_doctor_id, v_doctor, p_start_at, v_end, p_expected_total)
  returning * into v_booking;

  for item in select * from jsonb_to_recordset(p_items)
    as x(service_id bigint, addon_ids bigint[], cart_item_id bigint) order by service_id
  loop
    if item.addon_ids is null or p_from_cart <> (item.cart_item_id is not null)
    then raise exception 'Asal pesanan atau daftar add-on tidak valid.'; end if;
    select * into svc from public.services where id = item.service_id and is_active for share;
    if not found then raise exception 'Layanan berubah. Muat ulang ringkasan.'; end if;
    if not exists(select from public.doctor_services where doctor_id=p_doctor_id and service_id=svc.id) then raise exception 'Dokter tidak menangani seluruh pilihan layanan.'; end if;
    if exists(select from unnest(item.addon_ids) x where not exists(select from public.service_addons where service_id=svc.id and addon_id=x)) then raise exception 'Add-on berubah. Perbarui pilihan.'; end if;
    if p_from_cart then
      perform 1 from public.cart_items
        where id = item.cart_item_id and user_id = v_user and service_id = svc.id for update;
      if not found then raise exception 'Item keranjang berubah. Muat ulang keranjang.'; end if;
      if array(select addon_id from public.cart_item_addons where cart_item_id = item.cart_item_id order by addon_id)
         <> array(select a from unnest(item.addon_ids) a order by a)
      then raise exception 'Add-on keranjang berubah. Muat ulang keranjang.'; end if;
    end if;

    insert into public.reservation_items
      (reservation_id, service_id, service_name, unit_price, duration_minutes, line_total)
    values (v_booking.id, svc.id, svc.name, svc.price, svc.duration_minutes, svc.price)
    returning id into v_item_id;
    insert into public.reservation_item_addons (reservation_item_id, addon_id, addon_name, price)
      select v_item_id, id, name, price from public.addons
      where is_active and id = any(item.addon_ids) for share;
    select count(*), coalesce(sum(price), 0) into v_addon_count, v_addon_total
      from public.reservation_item_addons where reservation_item_id = v_item_id;
    if v_addon_count <> cardinality(item.addon_ids)
    then raise exception 'Add-on berubah atau ganda. Muat ulang ringkasan.'; end if;
    update public.reservation_items set line_total = svc.price + v_addon_total where id = v_item_id;
    v_total := v_total + svc.price + v_addon_total;
    v_minutes := v_minutes + svc.duration_minutes;
    if p_from_cart then delete from public.cart_items where id = item.cart_item_id and user_id = v_user; end if;
  end loop;

  if v_total <> p_expected_total or v_minutes <> p_expected_minutes
  then raise exception 'Harga atau durasi berubah. Muat ulang dan konfirmasi kembali.'; end if;
  if p_start_at <= clock_timestamp() then raise exception 'Jam kunjungan sudah lewat.'; end if;
  insert into public.payments (reservation_id, amount, method)
  values (v_booking.id, v_booking.deposit_amount, p_method);
  return v_booking;
exception when exclusion_violation then
  raise exception 'Jadwal baru saja terisi. Pilih slot lain.';
end;
$$;
create or replace function public.cancel_reservation(p_reservation_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'Silakan masuk kembali.'; end if;
  update public.reservations set status = 'cancelled', cancelled_by=v_user, cancelled_at = clock_timestamp()
    where id = p_reservation_id and user_id = v_user and status = 'confirmed' and start_at >= clock_timestamp()+interval '2 hours';
  if not found then raise exception 'Reservasi tidak dapat dibatalkan.'; end if;
end;
$$;
create function public.admin_reservation(p_id uuid,p_action text,p_reason text default null) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not public.is_clinic_admin() then raise exception 'Akses administrator diperlukan.'; end if;
 if p_action='cancel' and length(trim(p_reason))>0 then
 update public.reservations set status='cancelled',cancelled_at=clock_timestamp(),cancelled_by=auth.uid(),cancel_reason=trim(p_reason)
 where id=p_id and status='confirmed' and start_at>clock_timestamp();
 elsif p_action='complete' then
 update public.reservations set status='completed',completed_at=clock_timestamp(),completed_by=auth.uid()
 where id=p_id and status='confirmed' and end_at<=clock_timestamp();
 else raise exception 'Periksa tindakan dan alasan pembatalan.'; end if;
 if not found then raise exception 'Status atau waktu reservasi sudah berubah.'; end if;
end $$;

-- Perubahan master dan relasinya dipublikasikan bersama saat commit.
create function public.admin_save_master(p_kind text,p_data jsonb) returns void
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
  if coalesce(p_data->>'image_path','') not in ('assets/scalling.png','assets/tambal.png','assets/pemutihan.png','assets/cabut.png','assets/perawatan_anak.png') then raise exception 'Pilih gambar layanan.'; end if;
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
revoke all on function public.is_clinic_admin(),public.available_doctors(bigint[]),public.admin_save_master(text,jsonb),public.admin_reservation(uuid,text,text) from public,anon;
grant execute on function public.is_clinic_admin(),public.available_doctors(bigint[]),public.admin_save_master(text,jsonb),public.admin_reservation(uuid,text,text) to authenticated;
commit;
