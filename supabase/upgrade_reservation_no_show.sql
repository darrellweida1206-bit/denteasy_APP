-- Jalankan setelah upgrade_admin.sql.
begin;

alter table public.reservations
  drop constraint reservations_status_check,
  add constraint reservations_status_check
    check (status in ('confirmed', 'cancelled', 'completed', 'no_show')),
  add column no_show_at timestamptz,
  add column no_show_by uuid references auth.users,
  add constraint reservations_no_show_check check (
    (status = 'no_show' and no_show_at is not null and no_show_at >= end_at and no_show_by is not null)
    or (status <> 'no_show' and no_show_at is null and no_show_by is null)
  );

create or replace function public.admin_reservation(p_id uuid, p_action text, p_reason text default null)
returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_clinic_admin() then
    raise exception 'Akses administrator diperlukan.';
  end if;

  if p_action = 'cancel' and length(trim(p_reason)) > 0 then
    update public.reservations
      set status = 'cancelled',
          cancelled_at = clock_timestamp(),
          cancelled_by = auth.uid(),
          cancel_reason = trim(p_reason)
      where id = p_id and status = 'confirmed' and start_at > clock_timestamp();
  elsif p_action = 'complete' then
    update public.reservations
      set status = 'completed', completed_at = clock_timestamp(), completed_by = auth.uid()
      where id = p_id and status = 'confirmed' and end_at <= clock_timestamp();
  elsif p_action = 'no_show' then
    update public.reservations
      set status = 'no_show', no_show_at = clock_timestamp(), no_show_by = auth.uid()
      where id = p_id and status = 'confirmed' and end_at <= clock_timestamp();
  else
    raise exception 'Periksa tindakan dan alasan pembatalan.';
  end if;

  if not found then
    raise exception 'Status atau waktu reservasi sudah berubah.';
  end if;
end;
$$;

commit;
