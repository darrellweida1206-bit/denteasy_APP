-- Tahap 1. Jalankan satu kali di SQL Editor proyek Supabase baru, lalu seed.sql.
-- Seluruh instalasi dibatalkan jika ada nama tabel yang sudah dipakai.
begin;
create extension if not exists btree_gist with schema extensions;
set local search_path = pg_catalog, public, extensions;

create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  full_name text not null default '',
  phone text not null default '',
  show_appointment_reminder boolean not null default true,
  created_at timestamptz not null default now()
);

create function public.denteasy_new_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, full_name, phone)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', ''),
          coalesce(new.raw_user_meta_data->>'phone', ''));
  return new;
end;
$$;
create trigger denteasy_after_signup after insert on auth.users
for each row execute function public.denteasy_new_profile();
insert into public.profiles (id, full_name, phone)
select id, coalesce(raw_user_meta_data->>'full_name', ''), coalesce(raw_user_meta_data->>'phone', '')
from auth.users on conflict (id) do nothing;

create table public.services (
  id bigint generated always as identity primary key,
  name text not null unique,
  description text not null,
  price integer not null check (price >= 0),
  duration_minutes integer not null check (duration_minutes > 0),
  image_path text not null,
  is_active boolean not null default true
);
create table public.doctors (
  id bigint generated always as identity primary key,
  name text not null unique,
  is_active boolean not null default true
);
create table public.doctor_schedules (
  id bigint generated always as identity primary key,
  doctor_id bigint not null references public.doctors,
  day_of_week integer not null check (day_of_week between 1 and 7), -- ISO: Senin = 1
  start_time time not null,
  end_time time not null check (end_time > start_time),
  unique (doctor_id, day_of_week, start_time)
);
create table public.addons (
  id bigint generated always as identity primary key,
  name text not null unique,
  price integer not null check (price >= 0),
  is_active boolean not null default true
);
create table public.cart_items (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles on delete cascade,
  service_id bigint not null references public.services,
  created_at timestamptz not null default now(),
  unique (user_id, service_id)
);
create table public.cart_item_addons (
  cart_item_id bigint not null references public.cart_items on delete cascade,
  addon_id bigint not null references public.addons,
  primary key (cart_item_id, addon_id)
);
create table public.reservations (
  id uuid primary key default gen_random_uuid(),
  booking_code text generated always as ('DENT-' || upper(left(id::text, 8)) || upper(right(id::text, 8))) stored unique,
  request_id uuid not null,
  user_id uuid not null references public.profiles,
  doctor_id bigint not null references public.doctors,
  doctor_name text not null,
  start_at timestamptz not null,
  end_at timestamptz not null check (end_at > start_at),
  total_price bigint not null check (total_price >= 0),
  deposit_amount bigint generated always as (total_price * 3 / 10) stored,
  remaining_amount bigint generated always as (total_price - total_price * 3 / 10) stored,
  status text not null default 'confirmed' check (status in ('confirmed', 'cancelled')),
  created_at timestamptz not null default now(),
  cancelled_at timestamptz,
  check ((status = 'cancelled') = (cancelled_at is not null)),
  unique (user_id, request_id),
  -- Batas akhir terbuka: 10.00 boleh dimulai tepat saat kunjungan sebelumnya selesai.
  exclude using gist (doctor_id with =, tstzrange(start_at, end_at, '[)') with &&)
    where (status = 'confirmed'),
  exclude using gist (user_id with =, tstzrange(start_at, end_at, '[)') with &&)
    where (status = 'confirmed')
);
create table public.reservation_items (
  id bigint generated always as identity primary key,
  reservation_id uuid not null references public.reservations,
  service_id bigint not null references public.services,
  service_name text not null,
  unit_price integer not null check (unit_price >= 0),
  duration_minutes integer not null check (duration_minutes > 0),
  line_total bigint not null check (line_total >= unit_price),
  unique (reservation_id, service_id)
);
create table public.reservation_item_addons (
  reservation_item_id bigint not null references public.reservation_items,
  addon_id bigint not null references public.addons,
  addon_name text not null,
  price integer not null check (price >= 0),
  primary key (reservation_item_id, addon_id)
);
create table public.payments (
  id bigint generated always as identity primary key,
  reservation_id uuid not null unique references public.reservations,
  amount bigint not null check (amount >= 0),
  method text not null check (method in ('BCA', 'GoPay', 'QRIS')),
  status text not null default 'simulated' check (status = 'simulated'),
  is_simulated boolean not null default true check (is_simulated),
  created_at timestamptz not null default now()
);

-- Hapus grant bawaan Data API hanya pada tabel DentEasy.
do $$
declare
  t text;
begin
  foreach t in array array['services','doctors','doctor_schedules','addons','profiles',
      'cart_items','cart_item_addons','reservations','reservation_items','reservation_item_addons','payments']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end;
$$;
grant usage on schema public to authenticated;
revoke all on sequence public.services_id_seq, public.doctors_id_seq, public.doctor_schedules_id_seq,
  public.addons_id_seq, public.cart_items_id_seq, public.reservation_items_id_seq, public.payments_id_seq
  from public, anon, authenticated;
grant update (full_name, phone, show_appointment_reminder) on public.profiles to authenticated;
grant delete on public.cart_items to authenticated;

create policy services_read on public.services for select to authenticated using (is_active);
create policy doctors_read on public.doctors for select to authenticated using (is_active);
create policy addons_read on public.addons for select to authenticated using (is_active);
create policy schedules_read on public.doctor_schedules for select to authenticated
  using (exists (select 1 from public.doctors d where d.id = doctor_id));
create policy profile_read on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy profile_edit on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy cart_read on public.cart_items for select to authenticated using (user_id = (select auth.uid()));
create policy cart_delete on public.cart_items for delete to authenticated using (user_id = (select auth.uid()));
create policy cart_addons_read on public.cart_item_addons for select to authenticated
  using (exists (select 1 from public.cart_items c where c.id = cart_item_id));
create policy reservations_read on public.reservations for select to authenticated using (user_id = (select auth.uid()));
-- SELECT pada tabel induk juga difilter oleh RLS milik pasien.
create policy items_read on public.reservation_items for select to authenticated
  using (exists (select 1 from public.reservations r where r.id = reservation_id));
create policy item_addons_read on public.reservation_item_addons for select to authenticated
  using (exists (select 1 from public.reservation_items i where i.id = reservation_item_id));
create policy payments_read on public.payments for select to authenticated
  using (exists (select 1 from public.reservations r where r.id = reservation_id));

-- Satu operasi mengganti seluruh pilihan add-on sebuah layanan.
create function public.save_cart_item(p_service_id bigint, p_addon_ids bigint[])
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_cart bigint;
begin
  if v_user is null then raise exception 'Silakan masuk kembali.'; end if;
  perform 1 from public.services where id = p_service_id and is_active for share;
  if not found then raise exception 'Layanan tidak tersedia.'; end if;
  if p_addon_ids is null then raise exception 'Kirim daftar add-on, boleh kosong.'; end if;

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

create function public.get_available_slots(p_doctor_id bigint, p_date date, p_duration_minutes integer)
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
      select (p_date + make_time(h, 0, 0)) at time zone 'Asia/Jakarta' as mulai
      from unnest(array[9,10,11,13,14,15,16]) as h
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

-- Flutter mengirim snapshot pilihan yang sama dari Ringkasan sampai Pembayaran.
-- Satu pemanggilan RPC = satu transaksi, termasuk penghapusan item keranjang.
create function public.create_reservation(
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

create function public.cancel_reservation(p_reservation_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'Silakan masuk kembali.'; end if;
  update public.reservations set status = 'cancelled', cancelled_at = clock_timestamp()
    where id = p_reservation_id and user_id = v_user and status = 'confirmed' and start_at > clock_timestamp();
  if not found then raise exception 'Reservasi tidak dapat dibatalkan.'; end if;
end;
$$;

-- Fungsi trigger hanya dipanggil Auth. Empat RPC pasien memerlukan sesi login.
revoke all on function public.denteasy_new_profile() from public, anon, authenticated;
revoke all on function public.save_cart_item(bigint,bigint[]),
  public.get_available_slots(bigint,date,integer),
  public.create_reservation(uuid,bigint,timestamptz,text,bigint,integer,boolean,jsonb),
  public.cancel_reservation(uuid) from public, anon, authenticated;
grant execute on function public.save_cart_item(bigint,bigint[]),
  public.get_available_slots(bigint,date,integer),
  public.create_reservation(uuid,bigint,timestamptz,text,bigint,integer,boolean,jsonb),
  public.cancel_reservation(uuid) to authenticated;
commit;
