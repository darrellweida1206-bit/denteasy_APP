-- Push Android untuk salinan kotak masuk admin. Antrean, worker dan dispatch langsung dipakai ulang.
-- Pemicu visit_delivery (push dan email pasien) tetap seperti semula.
begin;

create function denteasy_private.queue_admin_push() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  -- Hanya tindakan pemilik reservasi, untuk perangkat penerima yang masih admin. Tanpa email.
  insert into denteasy_private.deliveries(notice_id,channel,destination)
  select new.id,'push',d.token
  from denteasy_private.devices d
  join public.clinic_admins a on a.user_id=d.user_id
  join public.reservations r on r.id=new.reservation_id and r.user_id=new.actor_id
  where d.user_id=new.user_id;
  return new;
end $$;
revoke all on function denteasy_private.queue_admin_push() from public,anon,authenticated;

create trigger admin_visit_delivery after insert on public.visit_notifications for each row
when (new.for_admin and new.actor_id is distinct from new.user_id and new.kind in ('booking','cancel','move','decision'))
execute function denteasy_private.queue_admin_push();

-- Sama dengan versi sebelumnya, ditambah satu syarat: hak admin diperiksa ulang saat akan dikirim.
create or replace function public.claim_visit_delivery(p_push boolean,p_email boolean) returns jsonb language plpgsql security definer set search_path='' as $$
declare j denteasy_private.deliveries; n public.visit_notifications;
begin
 select * into j from denteasy_private.deliveries where state='ready' and run_at<=now()
 and ((p_push and channel='push') or (p_email and channel='email')) order by run_at,id limit 1 for update skip locked;
 if not found then return null; end if;
 select * into strict n from public.visit_notifications where id=j.notice_id;
 if (j.channel='push' and not exists(select from denteasy_private.devices where user_id=n.user_id and token=j.destination))
 or (n.for_admin and not exists(select from public.clinic_admins where user_id=n.user_id))
 or (j.channel='email' and not exists(select from auth.users where id=n.user_id and email=j.destination and email_confirmed_at is not null))
 or (n.kind='reminder' and (not exists(select from denteasy_private.reminder_preferences where user_id=n.user_id)
 or not exists(select from public.reservations where id=n.reservation_id and status='confirmed' and schedule_version=n.schedule_version and start_at>now()))) then
  update denteasy_private.deliveries set state='skipped' where id=j.id; return '{"skip":true}';
 end if;
 update denteasy_private.deliveries set attempts=attempts+1,claim=gen_random_uuid(),run_at=now()+interval '5 minutes' where id=j.id returning * into j;
 return jsonb_build_object('id',j.id,'notice',n.id,'channel',j.channel,'destination',j.destination,'claim',j.claim);
end $$;

commit;
