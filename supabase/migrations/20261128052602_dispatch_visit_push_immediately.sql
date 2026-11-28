begin;

create or replace function denteasy_private.dispatch_visit_push()
returns trigger language plpgsql security definer set search_path='' as $$
declare
  worker_secret text;
  worker_url text;
begin
  if not exists (
    select 1 from new_deliveries as delivery
    join public.visit_notifications as notice on notice.id=delivery.notice_id
    where delivery.channel='push' and notice.kind<>'reminder'
  ) then
    return null;
  end if;

  select decrypted_secret into worker_secret from vault.decrypted_secrets
    where name='visit_worker_secret';
  select decrypted_secret into worker_url from vault.decrypted_secrets
    where name='visit_worker_url';

  if nullif(worker_secret,'') is null or worker_url is null
     or worker_url !~ '^https://[a-z0-9]{20}[.]supabase[.]co/functions/v1/visit-delivery$' then
    return null;
  end if;

  -- pg_net only sends after commit. If enqueueing fails, Cron retries the jobs.
  perform net.http_post(
    url := worker_url,
    headers := jsonb_build_object('Content-Type','application/json','x-worker-secret',worker_secret),
    body := '{}'::jsonb,
    timeout_milliseconds := 60000
  );
  return null;
exception when others then
  return null;
end $$;

revoke all on function denteasy_private.dispatch_visit_push() from public, anon, authenticated;

create trigger dispatch_visit_push
after insert on denteasy_private.deliveries
referencing new table as new_deliveries
for each statement execute function denteasy_private.dispatch_visit_push();

commit;
