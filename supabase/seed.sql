-- Data demo UTS. Pengulangan seed melewati baris yang sudah ada.
begin;
insert into public.services (name, description, image_path, price, duration_minutes) values
  ('Scaling & Cleaning', 'Pembersihan karang gigi dan plak agar gigi bersih, napas segar, dan gusi lebih sehat.', 'assets/scalling.png', 350000, 45),
  ('Tambal Gigi', 'Menutup gigi berlubang dengan bahan komposit sewarna gigi supaya tampak alami.', 'assets/tambal.png', 450000, 60),
  ('Pemutihan Gigi', 'Perawatan bleaching untuk mencerahkan warna gigi beberapa tingkat lebih putih.', 'assets/pemutihan.png', 1500000, 90),
  ('Cabut Gigi', 'Pencabutan gigi yang rusak atau gigi bungsu dengan prosedur aman dan minim nyeri.', 'assets/cabut.png', 600000, 45),
  ('Perawatan Gigi Anak', 'Pemeriksaan dan perawatan gigi untuk anak dengan pendekatan yang ramah dan nyaman.', 'assets/perawatan_anak.png', 300000, 40)
on conflict (name) do nothing;
insert into public.addons (name, price) values
  ('Anestesi lokal', 100000), ('Fluoride treatment', 120000), ('Rontgen gigi', 120000)
on conflict (name) do nothing;
insert into public.doctors (name) values
  ('drg. Darrell Weida Wihardi'), ('drg. Ferdinand Justin'), ('drg. Gilbert Valentino Hahijary')
on conflict (name) do nothing;
insert into public.doctor_schedules (doctor_id, day_of_week, start_time, end_time)
select d.id, hari, jam.mulai, jam.selesai from public.doctors d
cross join generate_series(1, 6) as hari
cross join (values (time '09:00', time '12:00'), (time '13:00', time '17:00')) as jam(mulai, selesai)
where d.name in ('drg. Darrell Weida Wihardi', 'drg. Ferdinand Justin', 'drg. Gilbert Valentino Hahijary')
on conflict (doctor_id, day_of_week, start_time) do nothing;
commit;
