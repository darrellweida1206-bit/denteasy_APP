-- Setelah visit_changes. Usulan tidak memesan slot.
begin;

alter table public.visit_notifications drop constraint visit_notifications_kind_check;
alter table public.visit_notifications add constraint visit_notifications_kind_check
  check (kind in ('cancel','move','reminder','proposal'));

create table denteasy_private.visit_proposals (
  id uuid primary key,
  reservation_id uuid not null references public.reservations on delete cascade,
  patient_id uuid not null references auth.users on delete cascade,
  proposed_by uuid not null references auth.users,
  schedule_version integer not null,
  doctor_id bigint not null references public.doctors,
  doctor_name text not null,
  start_at timestamptz not null,
  end_at timestamptz not null,
  reason text not null,
  expires_at timestamptz not null,
  status text not null default 'pending'
    check (status in ('pending','accepted','declined','expired','unavailable','superseded')),
  created_at timestamptz not null default clock_timestamp(),
  decided_at timestamptz,
  check (end_at > start_at)
);
create unique index one_pending_visit_proposal on denteasy_private.visit_proposals(reservation_id)
  where status='pending';
create index latest_visit_proposals on denteasy_private.visit_proposals(reservation_id,created_at desc);
alter table denteasy_private.visit_proposals enable row level security;
revoke all on denteasy_private.visit_proposals from public,anon,authenticated;

-- Jadwal harian memakai durasi layanan dan pemeriksaan bentrok yang juga dipakai saat menyimpan.
create function public.visit_change_day(p_id uuid, p_date date)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
  booking public.reservations;
  services bigint[];
  minutes integer;
  today date := (statement_timestamp() at time zone 'Asia/Jakarta')::date;
begin
  select * into booking from public.reservations
  where id=p_id and (user_id=auth.uid() or public.is_clinic_admin());
  if not found or booking.status not in ('confirmed','cancelled') then
    raise exception 'Reservasi tidak tersedia.';
  end if;
  if p_date is null or p_date not between today and today+30 then
    raise exception 'Tanggal di luar batas pemesanan.';
  end if;

  select array_agg(i.service_id), sum(case when booking.status='confirmed' then i.duration_minutes else s.duration_minutes end)
  into services, minutes
  from public.reservation_items i join public.services s on s.id=i.service_id
  where i.reservation_id=p_id;

  return (
    with eligible as materialized (
      select id,name from public.available_doctors(services)
    ), available as materialized (
      select d.id, t.start_at from eligible d
      cross join lateral denteasy_private.slots(d.id,p_date,minutes,booking.user_id,p_id) t
    ), candidates as (
      select distinct d.id, (jam.mulai at time zone 'Asia/Jakarta') as mulai
      from eligible d join public.doctor_schedules ds on ds.doctor_id=d.id
      cross join lateral generate_series(p_date+ds.start_time,p_date+ds.end_time-make_interval(mins=>minutes),interval '15 minutes') jam(mulai)
      where ds.day_of_week=extract(isodow from p_date) and minutes between 1 and 1440
    )
    select jsonb_build_object(
      'doctors',coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'name',d.name) order by (d.id=booking.doctor_id) desc,d.name,d.id) from eligible d),'[]'),
      'slots',coalesce((select jsonb_agg(jsonb_build_object(
        'doctor_id',c.id,'start_at',c.mulai,'end_at',c.mulai+make_interval(mins=>minutes),
        'status',case
          when booking.status='confirmed' and (c.id,c.mulai)=(booking.doctor_id,booking.start_at) then 'current'
          when c.mulai<=statement_timestamp() then 'past'
          when a.id is not null then 'available'
          else 'unavailable'
        end) order by c.mulai)
        from candidates c left join available a on (a.id,a.start_at)=(c.id,c.mulai)), '[]')
    )
  );
end $$;

create function public.latest_visit_proposal(p_id uuid)
returns jsonb language sql stable security definer set search_path='' as $$
  select jsonb_build_object(
    'id',p.id,'status',case when p.status='pending' and p.expires_at<=statement_timestamp() then 'expired' else p.status end,
    'doctor_name',p.doctor_name,'start_at',p.start_at,'end_at',p.end_at,'expires_at',p.expires_at,'reason',p.reason
  )
  from denteasy_private.visit_proposals p
  where p.reservation_id=p_id and (p.patient_id=auth.uid() or public.is_clinic_admin())
  order by p.created_at desc,p.id desc limit 1
$$;

create function public.propose_visit_move(p_id uuid,p_version integer,p_request uuid,p_doctor bigint,p_start timestamptz,p_reason text)
returns uuid language plpgsql security definer set search_path='' as $$
declare booking public.reservations; choice record; prior denteasy_private.visit_proposals;
begin
  if not public.is_clinic_admin() then raise exception 'Akses administrator diperlukan.'; end if;
  if p_request is null or p_start is null or nullif(trim(p_reason),'') is null or length(trim(p_reason))>500 then
    raise exception 'Isi alasan usulan (maksimal 500 karakter) dan pilih jam yang tersedia.';
  end if;
  perform 1 from public.doctors where id=p_doctor for share;
  select * into booking from public.reservations where id=p_id for update;
  if not found then raise exception 'Reservasi tidak tersedia.'; end if;
  select * into prior from denteasy_private.visit_proposals where id=p_request;
  if found then
    if (prior.reservation_id,prior.proposed_by,prior.doctor_id,prior.start_at,prior.reason)
        is distinct from (p_id,auth.uid(),p_doctor,p_start,trim(p_reason)) then
      raise exception 'Permintaan berbeda.';
    end if;
    return prior.id;
  end if;
  if booking.schedule_version is distinct from p_version or booking.status<>'confirmed' or booking.start_at<=clock_timestamp() then
    raise exception 'Waktu atau status berubah. Periksa detail terbaru.';
  end if;
  select * into choice from public.replacement_slots(p_id,(p_start at time zone 'Asia/Jakarta')::date,p_doctor) s where s.start_at=p_start;
  if not found then raise exception 'Jadwal pengganti tidak tersedia. Pilih kembali.'; end if;

  update denteasy_private.visit_proposals set
    status=case when expires_at<=clock_timestamp() then 'expired' else 'superseded' end,
    decided_at=clock_timestamp()
  where reservation_id=p_id and status='pending';
  insert into denteasy_private.visit_proposals
    (id,reservation_id,patient_id,proposed_by,schedule_version,doctor_id,doctor_name,start_at,end_at,reason,expires_at)
  values (p_request,p_id,booking.user_id,auth.uid(),p_version,p_doctor,choice.doctor_name,p_start,choice.end_at,
    trim(p_reason),least(p_start,booking.start_at));
  insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version)
  values ('proposal/'||p_request,booking.user_id,p_id,'proposal',
    'Klinik mengusulkan '||to_char(p_start at time zone 'Asia/Jakarta','DD/MM/YYYY HH24:MI')||' WIB. Buka reservasi untuk menanggapi.',p_version);
  return p_request;
end $$;

create function denteasy_private.invalidate_visit_proposal()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if new.status is distinct from old.status or new.schedule_version is distinct from old.schedule_version then
    update denteasy_private.visit_proposals set status='superseded',decided_at=clock_timestamp()
    where reservation_id=new.id and status='pending';
  end if;
  return new;
end $$;
create trigger invalidate_visit_proposal after update of status,schedule_version on public.reservations
  for each row execute function denteasy_private.invalidate_visit_proposal();

create function denteasy_private.move_visit(p_id uuid,p_version integer,p_request uuid,p_doctor bigint,p_start timestamptz,p_reason text,p_proposal uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare r public.reservations; initial public.reservations; prior denteasy_private.moves; slot record; proposal denteasy_private.visit_proposals;
begin
 select * into initial from public.reservations where id=p_id and user_id=auth.uid();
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
 if p_proposal is not null then
   select * into proposal from denteasy_private.visit_proposals where id=p_proposal for update;
   if not found or proposal.status<>'pending' then
     raise sqlstate 'DE003' using message='Usulan sudah dijawab atau diganti.';
   end if;
   if proposal.expires_at<=clock_timestamp() then
     raise sqlstate 'DE002' using message='Usulan kedaluwarsa.';
   end if;
 end if;
 if r.schedule_version is distinct from p_version or r.status<>'confirmed' or r.start_at<=clock_timestamp()
   or (p_proposal is null and r.start_at<clock_timestamp()+interval '2 hours') then
   raise exception 'Waktu atau status berubah. Periksa detail terbaru.';
 end if;
 if (r.doctor_id,r.start_at)=(p_doctor,p_start) then raise exception 'Pilih jadwal yang berbeda.'; end if;
 select * into slot from public.replacement_slots(p_id,(p_start at time zone 'Asia/Jakarta')::date,p_doctor) s where s.start_at=p_start;
 if not found then raise sqlstate 'DE001' using message='Jadwal pengganti tidak tersedia.'; end if;
 if p_proposal is not null then
   update denteasy_private.visit_proposals set status='accepted',decided_at=clock_timestamp() where id=p_proposal;
 end if;
 update public.reservations set doctor_id=p_doctor,doctor_name=slot.doctor_name,start_at=p_start,end_at=slot.end_at,schedule_version=schedule_version+1 where id=p_id;
 insert into denteasy_private.moves(request_id,reservation_id,actor,old_doctor,new_doctor,old_start,old_end,new_start,new_end,reason)
 values(p_request,p_id,auth.uid(),r.doctor_id,p_doctor,r.start_at,r.end_at,p_start,slot.end_at,trim(p_reason));
 insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version)
 values('move/'||p_request,r.user_id,p_id,'move','Jadwal dipindahkan ke '||to_char(p_start at time zone 'Asia/Jakarta','DD/MM/YYYY HH24:MI')||' WIB · '||slot.doctor_name||coalesce(' · '||nullif(trim(p_reason),''),''),r.schedule_version+1);
 return p_id;
exception when exclusion_violation then raise sqlstate 'DE001' using message='Jadwal pengganti baru terisi.';
end $$;

create or replace function public.move_visit(p_id uuid,p_version integer,p_request uuid,p_doctor bigint,p_start timestamptz,p_reason text default null)
returns uuid language plpgsql security definer set search_path='' as $$
begin
  if public.is_clinic_admin() then
    raise exception 'Ajukan perubahan dan tunggu persetujuan pasien.';
  end if;
  return denteasy_private.move_visit(p_id,p_version,p_request,p_doctor,p_start,p_reason,null);
exception when sqlstate 'DE001' then
  raise exception 'Jadwal pengganti tidak tersedia. Pilih kembali.';
end $$;

create function public.respond_visit_proposal(p_proposal uuid,p_accept boolean)
returns text language plpgsql security definer set search_path='' as $$
declare proposal denteasy_private.visit_proposals; result text;
begin
  if p_accept is null then raise exception 'Pilih setujui atau tolak.'; end if;
  select * into proposal from denteasy_private.visit_proposals
  where id=p_proposal and patient_id=auth.uid();
  if not found then raise exception 'Usulan tidak tersedia.'; end if;
  if proposal.status<>'pending' then return proposal.status; end if;
  if p_accept then
    begin
      perform denteasy_private.move_visit(proposal.reservation_id,proposal.schedule_version,proposal.id,
        proposal.doctor_id,proposal.start_at,proposal.reason,proposal.id);
      return 'accepted';
    exception
      when sqlstate 'DE001' then result:='unavailable';
      when sqlstate 'DE002' then result:='expired';
      when sqlstate 'DE003' then
        return (select status from denteasy_private.visit_proposals where id=p_proposal);
    end;
  else
    perform 1 from public.reservations where id=proposal.reservation_id for update;
    result:=case when proposal.expires_at<=clock_timestamp() then 'expired' else 'declined' end;
  end if;
  update denteasy_private.visit_proposals set status=result,decided_at=clock_timestamp()
  where id=p_proposal and status='pending' returning status into result;
  if found then return result; end if;
  return (select status from denteasy_private.visit_proposals where id=p_proposal);
end $$;

revoke all on function denteasy_private.move_visit(uuid,integer,uuid,bigint,timestamptz,text,uuid) from public,anon,authenticated;
revoke all on function public.visit_change_day(uuid,date),public.latest_visit_proposal(uuid),
  public.propose_visit_move(uuid,integer,uuid,bigint,timestamptz,text),public.respond_visit_proposal(uuid,boolean)
from public,anon,authenticated;
grant execute on function public.visit_change_day(uuid,date),public.latest_visit_proposal(uuid),
  public.propose_visit_move(uuid,integer,uuid,bigint,timestamptz,text),public.respond_visit_proposal(uuid,boolean)
to authenticated;
commit;
