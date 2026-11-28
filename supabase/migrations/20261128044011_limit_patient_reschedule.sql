begin;

alter table public.reservations
  add column patient_reschedule_used boolean not null default false;

-- Perpindahan atas usulan klinik memakai ID usulan sebagai request_id.
update public.reservations as reservation
set patient_reschedule_used = true
where exists (
  select 1
  from denteasy_private.moves as move
  where move.reservation_id = reservation.id
    and move.actor = reservation.user_id
    and not exists (
      select 1
      from denteasy_private.visit_proposals as proposal
      where proposal.id = move.request_id
        and proposal.reservation_id = reservation.id
        and proposal.status = 'accepted'
    )
);


create or replace function denteasy_private.move_visit(p_id uuid,p_version integer,p_request uuid,p_doctor bigint,p_start timestamptz,p_reason text,p_proposal uuid)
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
 if p_proposal is null and r.patient_reschedule_used then
   raise exception 'Jatah ubah jadwal mandiri sudah digunakan. Hubungi klinik melalui WhatsApp.';
 end if;
 if (r.doctor_id,r.start_at)=(p_doctor,p_start) then raise exception 'Pilih jadwal yang berbeda.'; end if;
 select * into slot from public.replacement_slots(p_id,(p_start at time zone 'Asia/Jakarta')::date,p_doctor) s where s.start_at=p_start;
 if not found then raise sqlstate 'DE001' using message='Jadwal pengganti tidak tersedia.'; end if;
 if p_proposal is not null then
   update denteasy_private.visit_proposals set status='accepted',decided_at=clock_timestamp() where id=p_proposal;
 end if;
 update public.reservations set doctor_id=p_doctor,doctor_name=slot.doctor_name,start_at=p_start,end_at=slot.end_at,schedule_version=schedule_version+1,
   patient_reschedule_used=r.patient_reschedule_used or p_proposal is null where id=p_id;
 insert into denteasy_private.moves(request_id,reservation_id,actor,old_doctor,new_doctor,old_start,old_end,new_start,new_end,reason)
 values(p_request,p_id,auth.uid(),r.doctor_id,p_doctor,r.start_at,r.end_at,p_start,slot.end_at,trim(p_reason));
 insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version)
 values('move/'||p_request,r.user_id,p_id,'move','Jadwal dipindahkan ke '||to_char(p_start at time zone 'Asia/Jakarta','DD/MM/YYYY HH24:MI')||' WIB · '||slot.doctor_name||coalesce(' · '||nullif(trim(p_reason),''),''),r.schedule_version+1);
 return p_id;
exception when exclusion_violation then raise sqlstate 'DE001' using message='Jadwal pengganti baru terisi.';
end $$;

commit;
