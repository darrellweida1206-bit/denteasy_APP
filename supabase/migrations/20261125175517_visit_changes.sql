-- Prerequisites: upgrade_admin, upgrade_schedule_display, upgrade_reservation_no_show.
begin;
do $$ begin
 perform no_show_by from public.reservations limit 0;
end $$;

create schema if not exists denteasy_private;
revoke all on schema denteasy_private from public,anon,authenticated;
alter table public.reservations add column schedule_version integer not null default 0;
create table denteasy_private.closures (
 id uuid primary key default gen_random_uuid(), doctor_id bigint not null references public.doctors,
 start_at timestamptz not null, end_at timestamptz not null check(end_at>start_at),
 reason text not null, actor uuid not null references auth.users
);
create index closures_doctor_start on denteasy_private.closures(doctor_id,start_at);
create table denteasy_private.moves (
 request_id uuid primary key, reservation_id uuid not null references public.reservations on delete cascade,
 actor uuid not null references auth.users, old_doctor bigint not null,new_doctor bigint not null,
 old_start timestamptz not null, old_end timestamptz not null,new_start timestamptz not null,new_end timestamptz not null,
 reason text,changed_at timestamptz not null default now()
);
create index visit_moves_history on denteasy_private.moves(reservation_id,changed_at desc);
create table public.visit_notifications (
 id uuid primary key default gen_random_uuid(), event_key text not null unique,
 user_id uuid not null references auth.users on delete cascade,
 reservation_id uuid not null references public.reservations on delete cascade,
 kind text not null check(kind in ('cancel','move','reminder')), message text not null,
 schedule_version integer not null, created_at timestamptz not null default now(), read_at timestamptz
);
create index notice_patient_recent on public.visit_notifications(user_id,created_at desc);
alter table public.visit_notifications enable row level security;
revoke all on public.visit_notifications from public,anon,authenticated;
grant select on public.visit_notifications to authenticated;
create policy patient_inbox on public.visit_notifications for select to authenticated using(user_id=(select auth.uid()));
do $$ begin
 if exists(select from pg_publication where pubname='supabase_realtime') then
  alter publication supabase_realtime add table public.visit_notifications;
 end if;
end $$;
create function public.read_visit_notice(p_id uuid) returns void language sql security definer set search_path='' as $$
 update public.visit_notifications set read_at=coalesce(read_at,now()) where id=p_id and user_id=auth.uid()
$$;

-- Formulir akun Google melengkapi profil sesudah callback pertama.
create or replace function public.check_patient_phone() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='INSERT' and new.phone='' then
   if exists(select from auth.users u where u.id=new.id and u.raw_app_meta_data->>'provider'='google') then return new; end if;
 end if;
 if regexp_replace(coalesce(new.phone,''),'[()[:space:]-]','','g') !~ '^[+]?[0-9]{8,15}$' then
  raise exception 'Masukkan nomor telepon dengan 8 sampai 15 angka.';
 end if;
 return new;
end $$;

create function denteasy_private.slots(p_doctor bigint,p_day date,p_minutes integer,p_patient uuid,p_ignore uuid)
returns table(start_at timestamptz,end_at timestamptz) language sql stable set search_path='' as $$
 select distinct t.start_at,t.end_at from public.doctor_schedules ds
 join public.doctors d on d.id=ds.doctor_id and d.is_active
 cross join lateral generate_series(p_day+ds.start_time,p_day+ds.end_time-make_interval(mins=>p_minutes),interval '15 minutes') g(local_time)
 cross join lateral (select local_time at time zone 'Asia/Jakarta' as start_at,
 (local_time+make_interval(mins=>p_minutes)) at time zone 'Asia/Jakarta' as end_at) t
 where ds.doctor_id=p_doctor and ds.day_of_week=extract(isodow from p_day)
 and p_minutes between 1 and 1440 and p_day between (now() at time zone 'Asia/Jakarta')::date and (now() at time zone 'Asia/Jakarta')::date+30
 and t.start_at>clock_timestamp()
 and not exists(select from public.reservations r where r.status='confirmed' and r.id is distinct from p_ignore
 and (r.doctor_id=p_doctor or r.user_id=p_patient) and r.start_at<t.end_at and r.end_at>t.start_at)
 and not exists(select from denteasy_private.closures c where c.doctor_id=p_doctor and c.start_at<t.end_at and c.end_at>t.start_at)
 order by 1
$$;
create or replace function public.get_available_slots(p_doctor_id bigint,p_date date,p_duration_minutes integer)
returns table(start_at timestamptz,end_at timestamptz) language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Silakan masuk kembali.'; end if;
 return query select * from denteasy_private.slots(p_doctor_id,p_date,p_duration_minutes,auth.uid(),null);
end $$;

create function public.replacement_slots(p_id uuid,p_date date default null,p_doctor bigint default null)
returns table(doctor_id bigint,doctor_name text,start_at timestamptz,end_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare r public.reservations; svc bigint[]; minutes integer; today date:=(now() at time zone 'Asia/Jakarta')::date;
begin
 select * into r from public.reservations where id=p_id and (user_id=auth.uid() or public.is_clinic_admin());
 if not found or r.status not in ('confirmed','cancelled') then raise exception 'Reservasi tidak tersedia.'; end if;
 select array_agg(i.service_id),sum(case when r.status='confirmed' then i.duration_minutes else s.duration_minutes end)
 into svc,minutes from public.reservation_items i join public.services s on s.id=i.service_id where i.reservation_id=r.id;
 return query select d.id,d.name,t.start_at,t.end_at from public.available_doctors(svc) d
 cross join generate_series(0,case when p_date is null then 30 else 0 end) day_offset
 cross join lateral denteasy_private.slots(d.id,coalesce(p_date,today)+day_offset,minutes,r.user_id,r.id)t
 where (p_doctor is null or p_doctor=d.id) and (r.status='cancelled' or (d.id,t.start_at)<>(r.doctor_id,r.start_at))
 order by (d.id=r.doctor_id) desc,t.start_at,d.id limit case when p_date is null then 3 end;
end $$;
create function public.move_visit(p_id uuid,p_version integer,p_request uuid,p_doctor bigint,p_start timestamptz,p_reason text default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare r public.reservations; initial public.reservations; prior denteasy_private.moves; slot record; admin boolean:=public.is_clinic_admin();
begin
 select * into initial from public.reservations where id=p_id and (user_id=auth.uid() or admin);
 if not found then raise exception 'Reservasi tidak tersedia.'; end if;
 -- Checkout locks profile, doctor, then reservation. Closure locks doctor before reservation.
 perform 1 from public.profiles where id=initial.user_id for update;
 select * into prior from denteasy_private.moves where request_id=p_request;
 if found then
  if (prior.actor,prior.reservation_id,prior.new_doctor,prior.new_start) is distinct from (auth.uid(),p_id,p_doctor,p_start) then raise exception 'Permintaan berbeda.'; end if;
  return p_id;
 end if;
 perform 1 from public.doctors where id in (initial.doctor_id,p_doctor) order by id for share;
 perform s.id from public.services s join public.reservation_items i on i.service_id=s.id
 where i.reservation_id=p_id order by s.id for share of s;
 select * into strict r from public.reservations where id=p_id for update;
 if r.schedule_version is distinct from p_version or r.status<>'confirmed' or r.start_at<=clock_timestamp()
 or (not admin and r.start_at<clock_timestamp()+interval '2 hours') then raise exception 'Waktu atau status berubah. Periksa detail terbaru.'; end if;
 if admin and nullif(trim(p_reason),'') is null then raise exception 'Isi alasan perubahan untuk pasien.'; end if;
 if (r.doctor_id,r.start_at)=(p_doctor,p_start) then raise exception 'Pilih jadwal yang berbeda.'; end if;
 select * into slot from public.replacement_slots(p_id,(p_start at time zone 'Asia/Jakarta')::date,p_doctor) s where s.start_at=p_start;
 if not found then raise exception 'Jadwal pengganti tidak tersedia. Pilih kembali.'; end if;
 update public.reservations set doctor_id=p_doctor,doctor_name=slot.doctor_name,start_at=p_start,end_at=slot.end_at,schedule_version=schedule_version+1 where id=p_id;
 insert into denteasy_private.moves(request_id,reservation_id,actor,old_doctor,new_doctor,old_start,old_end,new_start,new_end,reason)
 values(p_request,p_id,auth.uid(),r.doctor_id,p_doctor,r.start_at,r.end_at,p_start,slot.end_at,trim(p_reason));
 insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version)
 values('move/'||p_request,r.user_id,p_id,'move','Jadwal dipindahkan ke '||to_char(p_start at time zone 'Asia/Jakarta','DD/MM/YYYY HH24:MI')||' WIB · '||slot.doctor_name||coalesce(' · '||nullif(trim(p_reason),''),''),r.schedule_version+1);
 return p_id;
exception when exclusion_violation then raise exception 'Jadwal pengganti baru terisi. Pilih kembali.';
end $$;

create function denteasy_private.cancel_notice() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.status='cancelled' and old.status='confirmed' and new.cancel_reason is not null then
 insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version)
 values('cancel/'||new.id,new.user_id,new.id,'cancel','Klinik membatalkan reservasi. '||new.cancel_reason,new.schedule_version);
 end if;
 return new;
end $$;
create trigger clinic_cancellation after update of status on public.reservations for each row execute function denteasy_private.cancel_notice();

create function public.closure_preview(p_doctor bigint,p_start timestamptz,p_end timestamptz)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if not public.is_clinic_admin() then raise exception 'Akses administrator diperlukan.'; end if;
 if p_start is null or p_end is null or not isfinite(p_start) or not isfinite(p_end) or p_start>=p_end or p_end<=clock_timestamp()
 or (p_start at time zone 'Asia/Jakarta')::date<>(p_end at time zone 'Asia/Jakarta')::date then raise exception 'Periksa interval dalam satu hari praktik.'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',id,'code',booking_code,'start_at',start_at,'version',schedule_version,'ongoing',start_at<=clock_timestamp()) order by id)
 from public.reservations where doctor_id=p_doctor and status='confirmed' and end_at>greatest(p_start,clock_timestamp()) and start_at<p_end),'[]');
end $$;

create function public.close_doctor_interval(p_request uuid,p_doctor bigint,p_start timestamptz,p_end timestamptz,p_reason text,p_preview jsonb)
returns uuid language plpgsql security definer set search_path='' as $$
declare prior denteasy_private.closures; actual jsonb;
begin
 if not public.is_clinic_admin() or nullif(trim(p_reason),'') is null then raise exception 'Administrator dan alasan diperlukan.'; end if;
 perform 1 from public.doctors where id=p_doctor and is_active for update;
 if not found then raise exception 'Dokter tidak tersedia.'; end if;
 select * into prior from denteasy_private.closures where id=p_request;
 if found then
  if (prior.doctor_id,prior.start_at,prior.end_at,prior.actor,prior.reason) is distinct from (p_doctor,p_start,p_end,auth.uid(),trim(p_reason)) then raise exception 'Permintaan berbeda.'; end if;
  return prior.id;
 end if;
 perform 1 from public.reservations where doctor_id=p_doctor and status='confirmed' and start_at<p_end and end_at>p_start order by id for update;
 actual:=public.closure_preview(p_doctor,p_start,p_end);
 if actual is distinct from p_preview then raise exception 'Daftar kunjungan berubah. Periksa pratinjau terbaru.'; end if;
 insert into denteasy_private.closures values(p_request,p_doctor,p_start,p_end,trim(p_reason),auth.uid());
 update public.reservations set status='cancelled',cancelled_by=auth.uid(),cancelled_at=clock_timestamp(),cancel_reason=trim(p_reason)
 where id in(select (x->>'id')::uuid from jsonb_array_elements(actual)x where not (x->>'ongoing')::boolean) and start_at>clock_timestamp();
 return p_request;
end $$;

-- Older application builds can only cancel an appointment which was never moved.
alter function public.cancel_reservation(uuid) set schema denteasy_private;
alter function public.admin_reservation(uuid,text,text) set schema denteasy_private;
create function public.cancel_reservation(p_reservation_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 perform 1 from public.reservations where id=p_reservation_id and user_id=auth.uid() and schedule_version=0 for update;
 if not found then raise exception 'Periksa detail jadwal terbaru.'; end if;
 perform denteasy_private.cancel_reservation(p_reservation_id);
end $$;
create function public.admin_reservation(p_id uuid,p_action text,p_reason text default null) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.is_clinic_admin() then raise exception 'Akses administrator diperlukan.'; end if;
 if p_action='cancel' then
  perform 1 from public.reservations where id=p_id and schedule_version=0 for update;
  if not found then raise exception 'Periksa detail jadwal terbaru.'; end if;
 end if;
 perform denteasy_private.admin_reservation(p_id,p_action,p_reason);
end $$;
revoke all on function public.cancel_reservation(uuid),public.admin_reservation(uuid,text,text) from public,anon,authenticated;
grant execute on function public.cancel_reservation(uuid),public.admin_reservation(uuid,text,text) to authenticated;

-- New clients bind cancellation to the visit shown in their confirmation dialog.
create function public.cancel_visit_version(p_id uuid,p_version integer,p_reason text default null) returns void language plpgsql security definer set search_path='' as $$
begin
 perform 1 from public.reservations where id=p_id and schedule_version=p_version and (user_id=auth.uid() or public.is_clinic_admin()) for update;
 if not found then raise exception 'Reservasi berubah. Buka kembali detailnya.'; end if;
 if public.is_clinic_admin() then perform denteasy_private.admin_reservation(p_id,'cancel',p_reason);
 else perform denteasy_private.cancel_reservation(p_id); end if;
end $$;
revoke all on function public.read_visit_notice(uuid),public.cancel_visit_version(uuid,integer,text),public.closure_preview(bigint,timestamptz,timestamptz),public.close_doctor_interval(uuid,bigint,timestamptz,timestamptz,text,jsonb),public.replacement_slots(uuid,date,bigint),public.move_visit(uuid,integer,uuid,bigint,timestamptz,text) from public,anon,authenticated;
grant execute on function public.read_visit_notice(uuid),public.cancel_visit_version(uuid,integer,text),public.closure_preview(bigint,timestamptz,timestamptz),public.close_doctor_interval(uuid,bigint,timestamptz,timestamptz,text,jsonb),public.replacement_slots(uuid,date,bigint),public.move_visit(uuid,integer,uuid,bigint,timestamptz,text) to authenticated;

-- Rebooking can contain several snapshot services. Validate current prices, add-ons and duration in regular checkout.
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
  if jsonb_array_length(p_items) = 0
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
create table denteasy_private.devices(token text primary key,user_id uuid not null references auth.users on delete cascade);
create index device_owner on denteasy_private.devices(user_id);
create table denteasy_private.reminder_preferences(user_id uuid primary key references auth.users on delete cascade);
create table denteasy_private.deliveries(
 id bigint generated always as identity primary key,notice_id uuid not null references public.visit_notifications on delete cascade,
 channel text not null check(channel in ('push','email')),destination text not null,
 state text not null default 'ready',attempts int not null default 0,run_at timestamptz not null default now(),claim uuid,
 unique(notice_id,channel,destination)
);
create index delivery_ready on denteasy_private.deliveries(run_at) where state='ready';
create function public.visit_reminders(p_enabled boolean default null) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Silakan masuk kembali.'; end if;
 if p_enabled then insert into denteasy_private.reminder_preferences values(auth.uid()) on conflict do nothing;
 elsif not p_enabled then delete from denteasy_private.reminder_preferences where user_id=auth.uid(); end if;
 return exists(select from denteasy_private.reminder_preferences where user_id=auth.uid());
end $$;
create function public.visit_device(p_token text,p_enable boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or char_length(p_token) not between 20 and 4096 or p_token is null then raise exception 'Token tidak valid.'; end if;
 if p_enable then insert into denteasy_private.devices values(p_token,auth.uid()) on conflict(token) do update set user_id=excluded.user_id;
 else delete from denteasy_private.devices where token=p_token and user_id=auth.uid(); end if;
end $$;
create function denteasy_private.queue_event() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into denteasy_private.deliveries(notice_id,channel,destination) select new.id,'push',token from denteasy_private.devices where user_id=new.user_id;
 if new.kind in ('cancel','reminder') then
 insert into denteasy_private.deliveries(notice_id,channel,destination)
 select new.id,'email',email from auth.users where id=new.user_id and email_confirmed_at is not null and email is not null;
 end if;
 return new;
end $$;
create trigger visit_delivery after insert on public.visit_notifications for each row execute function denteasy_private.queue_event();

create function public.prepare_visit_reminders() returns void language sql security definer set search_path='' as $$
 insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version)
 select 'reminder/'||r.id||'/'||r.schedule_version,r.user_id,r.id,'reminder','Kunjungan Anda besok pukul '||to_char(r.start_at at time zone 'Asia/Jakarta','HH24:MI')||' WIB.',r.schedule_version
 from public.reservations r join denteasy_private.reminder_preferences p on p.user_id=r.user_id
 where r.status='confirmed' and r.start_at between now()+interval '23 hours 45 minutes' and now()+interval '24 hours'
 and greatest(r.created_at,coalesce((select max(changed_at) from denteasy_private.moves where reservation_id=r.id),r.created_at)) < r.start_at-interval '24 hours'
 on conflict(event_key) do nothing
$$;
create function public.claim_visit_delivery(p_push boolean,p_email boolean) returns jsonb language plpgsql security definer set search_path='' as $$
declare j denteasy_private.deliveries; n public.visit_notifications;
begin
 select * into j from denteasy_private.deliveries where state='ready' and run_at<=now()
 and ((p_push and channel='push') or (p_email and channel='email')) order by run_at,id limit 1 for update skip locked;
 if not found then return null; end if;
 select * into strict n from public.visit_notifications where id=j.notice_id;
 if (j.channel='push' and not exists(select from denteasy_private.devices where user_id=n.user_id and token=j.destination))
 or (j.channel='email' and not exists(select from auth.users where id=n.user_id and email=j.destination and email_confirmed_at is not null))
 or (n.kind='reminder' and (not exists(select from denteasy_private.reminder_preferences where user_id=n.user_id)
 or not exists(select from public.reservations where id=n.reservation_id and status='confirmed' and schedule_version=n.schedule_version and start_at>now()))) then
  update denteasy_private.deliveries set state='skipped' where id=j.id; return '{"skip":true}';
 end if;
 update denteasy_private.deliveries set attempts=attempts+1,claim=gen_random_uuid(),run_at=now()+interval '5 minutes' where id=j.id returning * into j;
 return jsonb_build_object('id',j.id,'notice',n.id,'channel',j.channel,'destination',j.destination,'claim',j.claim);
end $$;
create function public.finish_visit_delivery(p_id bigint,p_claim uuid,p_result text) returns void language plpgsql security definer set search_path='' as $$
declare j denteasy_private.deliveries;
begin
 update denteasy_private.deliveries set state=case when p_result='sent' then 'sent' when p_result='expired' or attempts>=8 then 'failed' else 'ready' end,
 claim=null,run_at=now()+make_interval(mins=>least(240,1<<least(attempts,8)))
 where id=p_id and claim=p_claim returning * into j;
 if found and p_result='expired' and j.channel='push' then
 delete from denteasy_private.devices d using public.visit_notifications n where d.token=j.destination and d.user_id=n.user_id and n.id=j.notice_id;
 end if;
end $$;
revoke all on function public.visit_device(text,boolean),public.visit_reminders(boolean),public.prepare_visit_reminders(),public.claim_visit_delivery(boolean,boolean),public.finish_visit_delivery(bigint,uuid,text) from public,anon,authenticated;
grant execute on function public.visit_device(text,boolean),public.visit_reminders(boolean) to authenticated;
grant execute on function public.prepare_visit_reminders(),public.claim_visit_delivery(boolean,boolean),public.finish_visit_delivery(bigint,uuid,text) to service_role;
commit;
