begin;

alter table denteasy_private.visit_proposals alter column reason drop not null;

create or replace function public.propose_visit_move(p_id uuid,p_version integer,p_request uuid,p_doctor bigint,p_start timestamptz,p_reason text)
returns uuid language plpgsql security definer set search_path='' as $$
declare booking public.reservations; choice record; prior denteasy_private.visit_proposals;
  alasan text := nullif(trim(p_reason),'');
begin
  if not public.is_clinic_admin() then raise exception 'Akses administrator diperlukan.'; end if;
  if p_request is null or p_start is null or length(alasan)>500 then
    raise exception 'Pilih jam yang tersedia. Alasan maksimal 500 karakter.';
  end if;
  perform 1 from public.doctors where id=p_doctor for share;
  select * into booking from public.reservations where id=p_id for update;
  if not found then raise exception 'Reservasi tidak tersedia.'; end if;
  select * into prior from denteasy_private.visit_proposals where id=p_request;
  if found then
    if (prior.reservation_id,prior.proposed_by,prior.doctor_id,prior.start_at,nullif(trim(prior.reason),''))
        is distinct from (p_id,auth.uid(),p_doctor,p_start,alasan) then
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
    alasan,least(p_start,booking.start_at));
  insert into public.visit_notifications(event_key,user_id,reservation_id,kind,message,schedule_version)
  values ('proposal/'||p_request,booking.user_id,p_id,'proposal',
    'Klinik mengusulkan '||to_char(p_start at time zone 'Asia/Jakarta','DD/MM/YYYY HH24:MI')||' WIB. Buka reservasi untuk menanggapi.',p_version);
  return p_request;
end $$;

commit;
