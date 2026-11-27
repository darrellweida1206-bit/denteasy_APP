begin;

alter table public.visit_notifications
  add column for_admin boolean not null default false,
  add column actor_id uuid default auth.uid();
alter table public.visit_notifications drop constraint visit_notifications_kind_check;
alter table public.visit_notifications add check (kind in ('cancel','move','reminder','proposal','booking','decision'));

alter policy patient_inbox on public.visit_notifications using
  (user_id = (select auth.uid()) and (not for_admin or (select public.is_clinic_admin())));

create or replace function public.read_visit_notice(p_id uuid) returns void
language sql security definer set search_path='' as $$
  update public.visit_notifications set read_at=coalesce(read_at,now())
  where id=p_id and user_id=auth.uid() and (not for_admin or public.is_clinic_admin())
$$;

create function public.latest_visit_move(p_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  select jsonb_build_object('old_start',m.old_start,'old_end',m.old_end,'new_start',m.new_start,
    'new_end',m.new_end,'old_doctor',coalesce(d1.name,'Dokter sebelumnya'),
    'new_doctor',coalesce(d2.name,r.doctor_name),'doctor_changed',m.old_doctor<>m.new_doctor)
  from public.reservations r join denteasy_private.moves m on m.reservation_id=r.id
  left join public.doctors d1 on d1.id=m.old_doctor left join public.doctors d2 on d2.id=m.new_doctor
  where r.id=p_id and (r.user_id=auth.uid() or public.is_clinic_admin())
  order by m.changed_at desc,m.request_id desc limit 1
$$;
revoke all on function public.latest_visit_move(uuid) from public,anon;
grant execute on function public.latest_visit_move(uuid) to authenticated;

create function denteasy_private.wib(t timestamptz) returns text
language sql stable set search_path='' as $$
  select to_char(t at time zone 'Asia/Jakarta','DD/MM/YYYY HH24:MI') || ' WIB'
$$;

create function denteasy_private.booking_notice() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if new.status='confirmed' then
    insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version)
    values ('booking/'||new.id,new.user_id,new.id,'booking',
      'Reservasi '||new.booking_code||' terkonfirmasi untuk '||denteasy_private.wib(new.start_at)||'.',new.schedule_version);
  end if;
  return new;
end $$;
create trigger booking_notice after insert on public.reservations for each row execute function denteasy_private.booking_notice();

create or replace function denteasy_private.cancel_notice() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if new.status='cancelled' and old.status='confirmed' then
    insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version)
    values ('cancel/'||new.id,new.user_id,new.id,'cancel',
      case when new.cancel_reason is not null then 'Klinik membatalkan reservasi '||new.booking_code||'. '||new.cancel_reason
        else 'Reservasi '||new.booking_code||' dibatalkan oleh pasien. Slot dilepas.' end,new.schedule_version);
  end if;
  return new;
end $$;

-- Persetujuan menghasilkan satu perpindahan. Jawaban lain memakai baris keputusan tersendiri.
create function denteasy_private.proposal_result_notice() returns trigger
language plpgsql security definer set search_path='' as $$
declare r public.reservations;
begin
  select * into strict r from public.reservations where id=new.reservation_id;
  insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version)
  values ('decision/'||new.id,r.user_id,r.id,'decision',
    case new.status when 'declined' then 'Usulan ditolak.' else 'Jam usulan sudah terisi.' end
    ||' Jadwal yang berlaku '||denteasy_private.wib(r.start_at)||' · '||r.doctor_name||'.',r.schedule_version);
  return new;
end $$;
create trigger proposal_result_notice after update of status on denteasy_private.visit_proposals
for each row when (old.status='pending' and new.status in ('declined','unavailable'))
execute function denteasy_private.proposal_result_notice();

create function denteasy_private.prepare_inbox_message() returns trigger
language plpgsql security definer set search_path='' as $$
declare m denteasy_private.moves;
begin
  if new.kind='reminder' then new.actor_id:=null; end if;
  if new.user_id=new.actor_id then new.read_at:=new.created_at; end if;
  if new.kind='move' and not new.for_admin then
    select * into strict m from denteasy_private.moves where request_id=split_part(new.event_key,'/',2)::uuid;
    new.message:=case when exists(select from denteasy_private.visit_proposals where id=m.request_id and status='accepted')
      then 'Usulan disetujui. ' else '' end ||
      'Jadwal berubah dari '||denteasy_private.wib(m.old_start)||' ke '||denteasy_private.wib(m.new_start)||'.';
  end if;
  return new;
end $$;
create trigger prepare_inbox_message before insert on public.visit_notifications
for each row execute function denteasy_private.prepare_inbox_message();

-- Satu baris per penerima. Kunci pesan pasien lama tetap berlaku, termasuk untuk reminder.
create function denteasy_private.copy_to_clinic_inbox() returns trigger
language plpgsql security definer set search_path='' as $$
declare admin_message text;
begin
  admin_message:=case new.kind
    when 'booking' then 'Reservasi baru masuk. '||new.message
    when 'proposal' then 'Usulan terkirim. Menunggu jawaban pasien.'
    else new.message end;
  insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version,for_admin,actor_id)
  select new.event_key||'/admin/'||a.user_id,a.user_id,new.reservation_id,new.kind,admin_message,new.schedule_version,true,new.actor_id
  from public.clinic_admins a where a.user_id<>new.user_id
  on conflict(event_key) do nothing;
  return new;
end $$;
create trigger clinic_inbox after insert on public.visit_notifications
for each row when (not new.for_admin and new.kind<>'reminder') execute function denteasy_private.copy_to_clinic_inbox();

-- Pengiriman eksternal pasien tetap mengikuti kanal lama. Salinan admin dan tindakan sendiri cukup di aplikasi.
drop trigger visit_delivery on public.visit_notifications;
create trigger visit_delivery after insert on public.visit_notifications for each row
when (not new.for_admin and new.actor_id is distinct from new.user_id and new.kind in ('reminder','cancel','proposal','move'))
execute function denteasy_private.queue_event();

revoke all on function denteasy_private.booking_notice(),denteasy_private.cancel_notice(),
 denteasy_private.proposal_result_notice(),denteasy_private.prepare_inbox_message(),
 denteasy_private.copy_to_clinic_inbox(),denteasy_private.wib(timestamptz)
 from public,anon,authenticated;

commit;
