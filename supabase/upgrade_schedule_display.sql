-- Tambahkan daftar jam untuk tampilan setelah upgrade_admin.sql.
begin;

create or replace function public.get_schedule_slots(
  p_doctor_id bigint, p_date date, p_duration_minutes integer
)
returns table (start_at timestamptz, end_at timestamptz, status text)
language sql
security invoker
set search_path = ''
as $$
  with kandidat as (
    select distinct jam.mulai at time zone 'Asia/Jakarta' as mulai
    from public.doctor_schedules ds
    join public.doctors d on d.id = ds.doctor_id and d.is_active
    cross join lateral generate_series(
      p_date + ds.start_time,
      p_date + ds.end_time - make_interval(mins => p_duration_minutes),
      interval '15 minutes'
    ) as jam(mulai)
    where ds.doctor_id = p_doctor_id
      and ds.day_of_week = extract(isodow from p_date)
      and p_date between (statement_timestamp() at time zone 'Asia/Jakarta')::date
        and (statement_timestamp() at time zone 'Asia/Jakarta')::date + 30
      and p_duration_minutes between 1 and 1440
  ), tersedia as materialized (
    select s.start_at
    from public.get_available_slots(p_doctor_id, p_date, p_duration_minutes) s
  )
  select k.mulai, k.mulai + make_interval(mins => p_duration_minutes),
    case
      when k.mulai <= clock_timestamp() then 'past'
      when exists (select 1 from tersedia t where t.start_at = k.mulai) then 'available'
      else 'unavailable'
    end
  from kandidat k
  order by k.mulai;
$$;

revoke all on function public.get_schedule_slots(bigint,date,integer)
  from public, anon, authenticated;
grant execute on function public.get_schedule_slots(bigint,date,integer)
  to authenticated;

commit;
